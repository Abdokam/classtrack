import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:geolocator/geolocator.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../core/attendance_rules.dart';
import '../models/models.dart';
import 'interfaces.dart';

/// Production wiring: Firebase + device GPS. This is the ONLY place that talks to Firebase.
AppDeps firebaseDeps() => AppDeps(
      auth: FirebaseAuthRepository(),
      classes: FirebaseClassRepository(),
      sessions: FirebaseSessionRepository(),
      attendance: FirebaseAttendanceRepository(),
      location: GeolocatorLocationRepository(),
      ai: CloudAiRepository(),
    );

FirebaseFirestore get _db => FirebaseFirestore.instance;
String get _uid => FirebaseAuth.instance.currentUser!.uid;

Stream<List<T>> _watchWhereInChunks<T>({
  required List<String> ids,
  required String field,
  required CollectionReference<Map<String, dynamic>> collection,
  required T Function(String id, Map<String, dynamic> data) mapper,
  Query<Map<String, dynamic>> Function(Query<Map<String, dynamic>> q)? extra,
}) {
  if (ids.isEmpty) return Stream.value(<T>[]);
  final chunks = <List<String>>[];
  for (var i = 0; i < ids.length; i += 30) {
    chunks.add(ids.sublist(i, (i + 30 > ids.length) ? ids.length : i + 30));
  }
  Stream<List<T>> watchChunk(List<String> chunk) {
    Query<Map<String, dynamic>> q = collection.where(field, whereIn: chunk);
    if (extra != null) q = extra(q);
    return q
        .snapshots()
        .map((s) => s.docs.map((d) => mapper(d.id, d.data())).toList());
  }

  if (chunks.length == 1) return watchChunk(chunks.first);

  late StreamController<List<T>> controller;
  final subs = <StreamSubscription<List<T>>>[];
  final latest = List<List<T>?>.filled(chunks.length, null);
  controller = StreamController<List<T>>(
    onListen: () {
      for (var i = 0; i < chunks.length; i++) {
        final idx = i;
        subs.add(watchChunk(chunks[i]).listen((items) {
          latest[idx] = items;
          if (latest.every((e) => e != null)) {
            controller
                .add(latest.whereType<List<T>>().expand((e) => e).toList());
          }
        }, onError: controller.addError));
      }
    },
    onCancel: () async {
      for (final s in subs) {
        await s.cancel();
      }
    },
  );
  return controller.stream;
}

/// Turns low-level Firebase errors into messages a student or teacher can understand.
String _friendly(Object e) {
  if (e is AppException) return e.message;
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'network-request-failed':
        return 'No internet connection';
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Wrong email or password';
      case 'invalid-email':
        return 'Enter a valid email';
      case 'email-already-in-use':
        return 'This email already has an account';
      case 'weak-password':
        return 'Password is too weak (use at least 6 characters)';
      case 'too-many-requests':
        return 'Too many attempts. Try again later';
      default:
        return e.message ?? e.code;
    }
  }
  if (e is FirebaseException) {
    if (e.code == 'unavailable') return 'No internet connection';
    if (e.code == 'permission-denied')
      return 'You do not have permission to do this';
    return e.message ?? e.code;
  }
  if (e is PlatformException) {
    switch (e.code) {
      case 'network_error':
        return 'No internet connection';
      case 'sign_in_canceled':
        return 'Google sign-in was canceled';
      case 'sign_in_failed':
        return 'Google sign-in failed. Please try again';
      default:
        return e.message ?? e.code;
    }
  }
  if (e is http.ClientException) {
    return 'No internet connection or the backend is not reachable';
  }
  final text = '$e';
  if (text.contains('SocketException') || text.contains('Failed host lookup')) {
    return 'No internet connection';
  }
  return text;
}

Future<T> _guard<T>(Future<T> Function() f) async {
  try {
    return await f();
  } catch (e) {
    throw AppException(_friendly(e));
  }
}

const String _workerBaseUrl = String.fromEnvironment('WORKER_BASE_URL');

Future<Map<String, dynamic>> _call(
    String name, Map<String, dynamic> data) async {
  if (_workerBaseUrl.trim().isEmpty) {
    throw const AppException(
      'Backend URL is not configured. Run/build with --dart-define=WORKER_BASE_URL=<your-worker-url>',
    );
  }

  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AppException('Please log in first');
    }
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const AppException('Please log in first');
    }

    final base = _workerBaseUrl.endsWith('/')
        ? _workerBaseUrl.substring(0, _workerBaseUrl.length - 1)
        : _workerBaseUrl;
    final uri = Uri.parse('$base/$name');

    final res = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode(data),
        )
        .timeout(const Duration(seconds: 30));

    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(res.body);
      body = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{'value': decoded};
    } catch (_) {
      body = <String, dynamic>{};
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return body;
    }

    final err = body['error'];
    final code = err is Map ? '${err['code'] ?? ''}' : '';
    final message = err is Map ? (err['message'] as String?) : null;

    if (code == 'unauthenticated' || res.statusCode == 401) {
      throw AppException(message ?? 'Please log in first');
    }
    if (code == 'permission-denied' || res.statusCode == 403) {
      throw AppException(message ?? 'You do not have permission to do this');
    }
    if (res.statusCode == 404 || code == 'not-found') {
      throw AppException(
          message ?? 'Backend endpoint not found. Check WORKER_BASE_URL.');
    }
    if (code == 'unavailable' || code == 'deadline-exceeded') {
      throw AppException(
          message ?? 'No internet connection or the backend is not reachable');
    }
    if (code == 'failed-precondition' ||
        code == 'invalid-argument' ||
        code == 'resource-exhausted' ||
        code == 'internal' ||
        code == 'aborted') {
      throw AppException(message ?? code);
    }
    throw AppException(message ?? 'Request failed (${res.statusCode})');
  } on AppException {
    rethrow;
  } on TimeoutException {
    throw const AppException(
        'The server took too long to respond. Please try again');
  } catch (e) {
    throw AppException(_friendly(e));
  }
}

// ------------------------------------------------------------------------ auth
class FirebaseAuthRepository implements AuthRepository {
  @override
  String get uid => _uid;

  @override
  bool get hasPasswordProvider =>
      FirebaseAuth.instance.currentUser?.providerData
          .any((p) => p.providerId == 'password') ??
      false;

  @override
  String get currentEmail => FirebaseAuth.instance.currentUser?.email ?? '';

  @override
  String get currentDisplayName =>
      FirebaseAuth.instance.currentUser?.displayName ?? '';

  @override
  Stream<AuthStatus> watch() {
    late StreamController<AuthStatus> c;
    StreamSubscription<User?>? authSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? docSub;
    c = StreamController<AuthStatus>(
      onListen: () {
        authSub = FirebaseAuth.instance.authStateChanges().listen((u) {
          docSub?.cancel();
          if (u == null) {
            c.add(const AuthStatus.loggedOut());
            return;
          }
          docSub = _db.collection('users').doc(u.uid).snapshots().listen((d) {
            final data = d.data();
            if (d.exists && data != null) {
              c.add(AuthStatus.ready(AppUser.fromMap(u.uid, data)));
            } else {
              final google =
                  u.providerData.any((p) => p.providerId == 'google.com');
              // Email users get their profile right after sign-up; only Google users must pick a role.
              if (google)
                c.add(AuthStatus.needsProfile(
                    email: u.email ?? '', displayName: u.displayName ?? ''));
            }
          }, onError: (Object e) => c.addError(e));
        }, onError: (Object e) => c.addError(e));
      },
      onCancel: () async {
        await authSub?.cancel();
        await docSub?.cancel();
      },
    );
    return c.stream;
  }

  @override
  Future<void> signIn(String email, String password) => _guard(
        () => FirebaseAuth.instance
            .signInWithEmailAndPassword(email: email, password: password),
      );

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String role,
    String studentID = '',
  }) =>
      _guard(() async {
        final cred = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: password);
        await _db.collection('users').doc(cred.user!.uid).set({
          'name': name,
          'email': email,
          'role': role,
          if (role == 'student') 'studentID': studentID,
        });
      });

  @override
  Future<void> signInWithGoogle() => _guard(() async {
        if (kIsWeb) {
          final provider = GoogleAuthProvider();
          await FirebaseAuth.instance.signInWithPopup(provider);
          return;
        }

        final googleUser = await GoogleSignIn().signIn();
        if (googleUser == null) {
          throw const AppException('Google sign-in was canceled');
        }

        final googleAuth = await googleUser.authentication;
        final idToken = googleAuth.idToken;
        if (idToken == null) {
          throw const AppException(
            'Google sign-in did not return an ID token. Check the Firebase/Google Sign-In configuration.',
          );
        }

        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: idToken,
        );
        await FirebaseAuth.instance.signInWithCredential(credential);
      });

  @override
  Future<void> createProfile(
          {required String name,
          required String role,
          String studentID = ''}) =>
      _guard(() async {
        final u = FirebaseAuth.instance.currentUser!;
        await _db.collection('users').doc(u.uid).set({
          'name': name,
          'email': u.email ?? '',
          'role': role,
          if (role == 'student') 'studentID': studentID,
        });
      });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => FirebaseAuth.instance.sendPasswordResetEmail(email: email));

  @override
  Future<void> signOut() => FirebaseAuth.instance.signOut();
}

// --------------------------------------------------------------------- classes
class FirebaseClassRepository implements ClassRepository {
  @override
  Stream<AppUser?> watchUser() => _db
      .collection('users')
      .doc(_uid)
      .snapshots()
      .map((d) => d.exists ? AppUser.fromMap(d.id, d.data()!) : null);

  @override
  Stream<List<ClassInfo>> watchTeacherClasses() => _db
      .collection('classes')
      .where('teacherID', isEqualTo: _uid)
      .snapshots()
      .map(
          (s) => s.docs.map((d) => ClassInfo.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Enrollment>> watchClassStudents(String classID) => _db
      .collection('enrollments')
      .where('classID', isEqualTo: classID)
      .snapshots()
      .map((s) =>
          s.docs.map((d) => Enrollment.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Enrollment>> watchMyEnrollments() => _db
      .collection('enrollments')
      .where('studentID', isEqualTo: _uid)
      .snapshots()
      .map((s) =>
          s.docs.map((d) => Enrollment.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Enrollment>> watchEnrollmentsForClasses(List<String> classIDs) {
    return _watchWhereInChunks<Enrollment>(
      ids: classIDs,
      field: 'classID',
      collection: _db.collection('enrollments'),
      mapper: (id, data) => Enrollment.fromMap(id, data),
    );
  }

  @override
  Future<void> createClass(String name, String semester, String code) =>
      _guard(() async {
        final c = code.trim().toUpperCase();
        if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(c)) {
          throw const AppException(
              'Class ID must be 4 to 12 letters or numbers');
        }
        final used = await _db
            .collection('classes')
            .where('joinCode', isEqualTo: c)
            .limit(1)
            .get();
        if (used.docs.isNotEmpty) {
          throw const AppException(
              'This class ID is already used. Choose another one');
        }
        final classRef = _db.collection('classes').doc();
        final batch = _db.batch();
        // class_codes/<CODE> can be created only once (Security Rules): two classes can never share an ID.
        batch.set(_db.collection('class_codes').doc(c),
            {'classID': classRef.id, 'teacherID': _uid});
        batch.set(classRef, {
          'name': name,
          'semester': semester,
          'teacherID': _uid,
          'joinCode': c,
          'createdAt': FieldValue.serverTimestamp(),
        });
        try {
          await batch.commit();
        } catch (e) {
          if ('$e'.contains('permission-denied')) {
            throw const AppException(
                'This class ID is already used. Choose another one');
          }
          rethrow;
        }
      });

  @override
  Future<String> joinClass(String code) => _guard(() async {
        final q = await _db
            .collection('classes')
            .where('joinCode', isEqualTo: code.trim().toUpperCase())
            .limit(1)
            .get();
        if (q.docs.isEmpty)
          throw const AppException('No class found with this code');
        final cls = q.docs.first;
        final ref = _db.collection('enrollments').doc('${cls.id}_$_uid');
        if ((await ref.get()).exists)
          throw const AppException('You are already enrolled in this class');
        final me = await _db.collection('users').doc(_uid).get();
        await ref.set({
          'classID': cls.id,
          'className': cls.data()['name'],
          'studentID': _uid,
          'studentName': me.data()!['name'],
          'universityID': me.data()!['studentID'] ?? '',
          'joinedAt': FieldValue.serverTimestamp(),
        });
        return cls.data()['name'] as String;
      });

  @override
  Future<void> updateProfile({required String name, String? studentID}) =>
      _guard(() async {
        await _db.collection('users').doc(_uid).update({
          'name': name,
          if (studentID != null) 'studentID': studentID,
        });
        if (studentID != null) {
          // keep the copy stored in the enrollments (shown to teachers) in sync
          final q = await _db
              .collection('enrollments')
              .where('studentID', isEqualTo: _uid)
              .get();
          final batch = _db.batch();
          for (final d in q.docs) {
            batch.update(
                d.reference, {'studentName': name, 'universityID': studentID});
          }
          await batch.commit();
        }
      });
}

// -------------------------------------------------------------------- sessions
class FirebaseSessionRepository implements SessionRepository {
  List<SessionInfo> _list(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map((d) => SessionInfo.fromMap(d.id, d.data())).toList();

  @override
  Stream<SessionInfo?> watchSession(String sessionID) => _db
      .collection('attendance_sessions')
      .doc(sessionID)
      .snapshots()
      .map((d) => d.exists ? SessionInfo.fromMap(d.id, d.data()!) : null);

  @override
  Stream<List<SessionInfo>> watchClassSessions(String classID) => _db
      .collection('attendance_sessions')
      .where('classID', isEqualTo: classID)
      .where('teacherID', isEqualTo: _uid)
      .snapshots()
      .map((s) => _list(s)..sort((a, b) => b.startTime.compareTo(a.startTime)));

  @override
  Stream<List<SessionInfo>> watchTeacherSessions() => _db
      .collection('attendance_sessions')
      .where('teacherID', isEqualTo: _uid)
      .snapshots()
      .map(_list);

  @override
  Stream<List<SessionInfo>> watchSessionsForClasses(List<String> classIDs) {
    return _watchWhereInChunks<SessionInfo>(
      ids: classIDs,
      field: 'classID',
      collection: _db.collection('attendance_sessions'),
      mapper: (id, data) => SessionInfo.fromMap(id, data),
    );
  }

  @override
  Future<String> startSession({
    required String classID,
    required String mode,
    required double latitude,
    required double longitude,
    required double radius,
    List<QuizDraft>? questions,
  }) async {
    final res = await _call('startSession', {
      'classID': classID,
      'mode': mode,
      'latitude': latitude,
      'longitude': longitude,
      'radius': radius,
      if (questions != null)
        'questions': questions.map((q) => q.toMap()).toList(),
    });
    return res['sessionID'] as String;
  }

  @override
  Future<void> closeSession(String sessionID) async {
    await _call('closeSession', {'sessionID': sessionID});
  }

  @override
  Future<List<QuizQuestion>> loadQuestions(String sessionID) =>
      _guard(() async {
        final snap = await _db
            .collection('attendance_sessions')
            .doc(sessionID)
            .collection('questions')
            .orderBy('index')
            .get();
        return snap.docs
            .map((d) => QuizQuestion(
                  index: (d.data()['index'] as num).toInt(),
                  text: '${d.data()['text']}',
                  options: List<String>.from(
                      (d.data()['options'] as List).map((o) => '$o')),
                ))
            .toList();
      });
}

// ------------------------------------------------------------------ attendance
class FirebaseAttendanceRepository
    implements AttendanceRepository, FreshLocationAttendanceRepository {
  List<AttendanceRecord> _list(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map((d) => AttendanceRecord.fromMap(d.id, d.data())).toList();

  @override
  Stream<AttendanceRecord?> watchMyRecord(String sessionID) => _db
      .collection('attendance_records')
      .doc('${sessionID}_$_uid')
      .snapshots()
      .map((d) => d.exists ? AttendanceRecord.fromMap(d.id, d.data()!) : null);

  @override
  Stream<List<AttendanceRecord>> watchMyRecords() => _db
      .collection('attendance_records')
      .where('studentID', isEqualTo: _uid)
      .snapshots()
      .map((s) => _list(s)..sort(_newestFirst));

  @override
  Stream<List<AttendanceRecord>> watchSessionRecords(String sessionID) => _db
      .collection('attendance_records')
      .where('sessionID', isEqualTo: sessionID)
      .where('teacherID', isEqualTo: _uid)
      .snapshots()
      .map(_list);

  @override
  Stream<List<AttendanceRecord>> watchClassRecords(String classID) => _db
      .collection('attendance_records')
      .where('classID', isEqualTo: classID)
      .where('teacherID', isEqualTo: _uid)
      .snapshots()
      .map(_list);

  int _newestFirst(AttendanceRecord a, AttendanceRecord b) {
    final ta = a.timestamp;
    final tb = b.timestamp;
    if (ta == null || tb == null) return 0;
    return tb.compareTo(ta);
  }

  @override
  Future<AttendanceResult> submit({
    required String sessionID,
    required double latitude,
    required double longitude,
    required double accuracy,
    required bool mocked,
    DateTime? fixTimestamp,
    List<int>? answers,
  }) async {
    return _submitAttendance(
      sessionID: sessionID,
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      mocked: mocked,
      fixTimestamp: fixTimestamp,
      answers: answers,
    );
  }

  @override
  Future<AttendanceResult> submitWithLocation({
    required String sessionID,
    required LocationFix fix,
    List<int>? answers,
  }) =>
      _submitAttendance(
        sessionID: sessionID,
        latitude: fix.latitude,
        longitude: fix.longitude,
        accuracy: fix.accuracy,
        mocked: fix.isMocked,
        fixTimestamp: fix.timestamp,
        answers: answers,
      );

  Future<AttendanceResult> _submitAttendance({
    required String sessionID,
    required double latitude,
    required double longitude,
    required double accuracy,
    required bool mocked,
    DateTime? fixTimestamp,
    List<int>? answers,
  }) async {
    return _submitAttendance(
      sessionID: sessionID,
      latitude: latitude,
      longitude: longitude,
      accuracy: 0,
      mocked: mocked,
      answers: answers,
    );
  }

  @override
  Future<AttendanceResult> submitWithLocation({
    required String sessionID,
    required LocationFix fix,
    List<int>? answers,
  }) =>
      _submitAttendance(
        sessionID: sessionID,
        latitude: fix.latitude,
        longitude: fix.longitude,
        accuracy: fix.accuracy,
        mocked: fix.isMocked,
        fixTimestamp: fix.timestamp,
        answers: answers,
      );

  Future<AttendanceResult> _submitAttendance({
    required String sessionID,
    required double latitude,
    required double longitude,
    required double accuracy,
    required bool mocked,
    DateTime? fixTimestamp,
    List<int>? answers,
  }) async {
    final res = await _call('submitAttendance', {
      'sessionID': sessionID,
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'mocked': mocked,
      if (fixTimestamp != null)
        'fixTimestamp': fixTimestamp.toUtc().toIso8601String(),
      if (answers != null) 'answers': answers,
    });
    return AttendanceResult.fromMap(res);
  }
}

// -------------------------------------------------------------------- location
class _GpsSample {
  final LocationFix fix;
  final DateTime timestamp;
  const _GpsSample({required this.fix, required this.timestamp});
}

class GeolocatorLocationRepository implements LocationRepository {
  @override
  Future<LocationFix> current() async {
    bool enabled;
    try {
      enabled = await Geolocator.isLocationServiceEnabled();
    } catch (e) {
      throw AppException(
          'Could not check location service status: ' + _friendly(e));
    }
    if (!enabled) {
      throw const AppException(
          'Location is off. Turn on GPS/location services and retry.');
    }

    LocationPermission permission;
    try {
      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
    } catch (e) {
      throw AppException(
          'Could not request location permission: ' + _friendly(e));
    }
    if (permission == LocationPermission.deniedForever) {
      throw const AppException(
        'Location permission is blocked. Open app settings, allow location while using the app, then retry.',
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      throw const AppException(
        'Location permission was not granted. Allow location access and retry.',
      );
    }

    // Android can grant approximate location while reporting permission as granted.
    // That permission cannot meet the attendance radius reliably, so explain how
    // to correct it instead of waiting for GPS fixes that will never be precise.
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final accuracyStatus = await Geolocator.getLocationAccuracy();
        if (accuracyStatus == LocationAccuracyStatus.reduced) {
          throw const AppException(
            'Android is only allowing approximate location. Open app location permissions, enable Precise location, then retry.',
          );
        }
      } on AppException {
        rethrow;
      } catch (_) {
        // Some platform providers do not implement this optional capability.
        // Continue and use the measured GPS accuracy below.
      }

      // Android devices can keep a stream open without delivering its first
      // event (notably while the fused provider is warming up). A bounded
      // one-shot request actively asks Android for a fresh fix; repeat it until
      // two timestamp-independent fixes prove stability or the deadline ends.
      return _currentAndroidFix();
    }

    final good = <_GpsSample>[];
    final seen = <String>{};
    var received = 0;
    var staleCount = 0;
    var weakCount = 0;
    var bestReportedAccuracy = double.infinity;
    DateTime? lastAcceptedTimestamp;
    StreamSubscription<Position>? subscription;
    // A browser has no GPS: Chrome derives the position from Wi-Fi/IP and is
    // routinely 50-200m off, so the phone limits would reject every reading.
    final maxAccuracy = kIsWeb ? maxGpsAccuracyMetersWeb : maxGpsAccuracyMeters;
    final requiredSamples = kIsWeb ? 1 : minStableGpsSamples;
    final completer = Completer<LocationFix>();

    void finish({LocationFix? fix, AppException? error}) {
      if (completer.isCompleted) return;
      if (fix != null) {
        completer.complete(fix);
      } else {
        completer.completeError(error ??
            const AppException(
              'Could not get a reliable GPS location. Move to an open area and retry.',
            ));
      }
    }

    try {
      subscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).listen(
        (position) {
          received++;
          final lat = position.latitude;
          final lng = position.longitude;
          final accuracy = position.accuracy;
          if (!lat.isFinite ||
              !lng.isFinite ||
              lat < -90 ||
              lat > 90 ||
              lng < -180 ||
              lng > 180) {
            return;
          }

          final timestamp = position.timestamp.toUtc();
          final now = DateTime.now().toUtc();
          if (timestamp.isBefore(now.subtract(gpsFixMaxAge)) ||
              timestamp.isAfter(now.add(gpsMaxFutureSkew))) {
            staleCount++;
            return;
          }
          if (!accuracy.isFinite || accuracy <= 0 || accuracy > maxAccuracy) {
            if (accuracy.isFinite && accuracy > 0) {
              if (accuracy < bestReportedAccuracy) {
                bestReportedAccuracy = accuracy;
              }
            }
            weakCount++;
            return;
          }

          final fingerprint = timestamp.microsecondsSinceEpoch.toString() +
              '|' +
              lat.toString() +
              '|' +
              lng.toString() +
              '|' +
              accuracy.toString() +
              '|' +
              position.isMocked.toString();
          if (!seen.add(fingerprint)) return;

          // Repeated or out-of-order callbacks do not count as independent samples.
          if (lastAcceptedTimestamp != null) {
            final gap = timestamp.difference(lastAcceptedTimestamp!);
            if (gap <= Duration.zero || gap < gpsMinIndependentSampleInterval)
              return;
          }
          lastAcceptedTimestamp = timestamp;

          final fix = LocationFix(
            latitude: lat,
            longitude: lng,
            accuracy: accuracy,
            isMocked: position.isMocked,
            timestamp: timestamp,
          );
          good.add(_GpsSample(fix: fix, timestamp: timestamp));

          if (requiredSamples <= 1) {
            finish(fix: fix);
            return;
          }

          if (good.length >= requiredSamples) {
            final current = good.last;
            for (var i = 0; i < good.length - 1; i++) {
              final previous = good[i];
              final delta = haversineMeters(
                previous.fix.latitude,
                previous.fix.longitude,
                current.fix.latitude,
                current.fix.longitude,
              );
              if (delta <= gpsStableMaxDeltaMeters) {
                final best = previous.fix.accuracy <= current.fix.accuracy
                    ? previous.fix
                    : current.fix;
                finish(fix: best);
                return;
              }
            }
          }

          if (good.length >= maxGpsSamples) {
            finish(
                error: const AppException(
              'GPS readings are changing too much to verify location. Stay still in an open area and retry.',
            ));
          }
        },
        onError: (Object error) {
          finish(
              error:
                  AppException('Location updates failed: ' + _friendly(error)));
        },
        onDone: () {
          if (!completer.isCompleted) {
            finish(
                error: const AppException(
              'Location updates stopped before a reliable reading was available. Retry.',
            ));
          }
        },
      );

      return await completer.future.timeout(
        gpsTotalTimeout,
        onTimeout: () {
          if (received == 0) {
            throw AppException(
              'No GPS reading arrived within ${gpsTotalTimeout.inSeconds} seconds. Check location services, move near an open area, and retry.',
            );
          }
          if (staleCount > 0 && good.isEmpty && weakCount == 0) {
            throw const AppException(
              'The device only returned old GPS readings. Move to an open area and retry.',
            );
          }
          if (weakCount > 0 && good.isEmpty) {
            final bestFixText = bestReportedAccuracy.isFinite
                ? ' Best reading was ±${bestReportedAccuracy.round()} m.'
                : '';
            throw AppException(
              'GPS accuracy stayed above ${maxAccuracy.round()} m.$bestFixText Move to an open area and retry.',
            );
          }
          if (good.isNotEmpty) {
            throw const AppException(
              'GPS readings did not become stable in time. Stay still briefly and retry.',
            );
          }
          throw const AppException(
            'Could not get a fresh, accurate GPS location. Check location settings and retry.',
          );
        },
      );
    } on LocationServiceDisabledException {
      throw const AppException(
          'Location is off. Turn on GPS/location services and retry.');
    } on PermissionDeniedException {
      throw const AppException(
          'Location permission was denied. Allow location access and retry.');
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException('Could not get location: ' + _friendly(e));
    } finally {
      final activeSubscription = subscription;
      if (activeSubscription != null) {
        unawaited(activeSubscription.cancel());
      }
    }
  }

  Future<LocationFix> _currentAndroidFix() async {
    final stopwatch = Stopwatch()..start();
    final good = <_GpsSample>[];
    final seen = <String>{};
    var received = 0;
    var staleCount = 0;
    var weakCount = 0;
    var timeouts = 0;
    var bestReportedAccuracy = double.infinity;
    DateTime? lastAcceptedTimestamp;

    while (stopwatch.elapsed < gpsTotalTimeout && good.length < maxGpsSamples) {
      final remaining = gpsTotalTimeout - stopwatch.elapsed;
      final requestLimit = remaining < const Duration(seconds: 8)
          ? remaining
          : const Duration(seconds: 8);
      Position position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            // Bypass the Google Play Services fused client and use Android's
            // native location manager for a fresh high-accuracy request.
            forceLocationManager: true,
            accuracy: LocationAccuracy.bestForNavigation,
            intervalDuration: const Duration(seconds: 1),
            timeLimit: requestLimit,
          ),
        );
      } on TimeoutException {
        timeouts++;
        continue;
      } on LocationServiceDisabledException {
        throw const AppException(
          'Location is off. Turn on GPS/location services and retry.',
        );
      } on PermissionDeniedException {
        throw const AppException(
          'Location permission was denied. Allow location access and retry.',
        );
      } catch (e) {
        throw AppException('Android location request failed: ' + _friendly(e));
      }

      received++;
      final lat = position.latitude;
      final lng = position.longitude;
      final accuracy = position.accuracy;
      if (!lat.isFinite ||
          !lng.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lng < -180 ||
          lng > 180) {
        continue;
      }

      final timestamp = position.timestamp.toUtc();
      final now = DateTime.now().toUtc();
      if (timestamp.isBefore(now.subtract(gpsFixMaxAge)) ||
          timestamp.isAfter(now.add(gpsMaxFutureSkew))) {
        staleCount++;
        continue;
      }
      if (!accuracy.isFinite ||
          accuracy <= 0 ||
          accuracy > maxGpsAccuracyMeters) {
        if (accuracy.isFinite && accuracy > 0) {
          if (accuracy < bestReportedAccuracy) {
            bestReportedAccuracy = accuracy;
          }
        }
        weakCount++;
        await Future<void>.delayed(gpsMinIndependentSampleInterval);
        continue;
      }

      final fingerprint =
          '${timestamp.microsecondsSinceEpoch}|$lat|$lng|$accuracy|${position.isMocked}';
      if (!seen.add(fingerprint)) {
        await Future<void>.delayed(gpsMinIndependentSampleInterval);
        continue;
      }
      if (lastAcceptedTimestamp != null) {
        final gap = timestamp.difference(lastAcceptedTimestamp!);
        if (gap <= Duration.zero || gap < gpsMinIndependentSampleInterval) {
          await Future<void>.delayed(gpsMinIndependentSampleInterval);
          continue;
        }
      }
      lastAcceptedTimestamp = timestamp;

      final fix = LocationFix(
        latitude: lat,
        longitude: lng,
        accuracy: accuracy,
        isMocked: position.isMocked,
        timestamp: timestamp,
      );
      good.add(_GpsSample(fix: fix, timestamp: timestamp));

      if (good.length >= minStableGpsSamples) {
        final current = good.last;
        for (var i = 0; i < good.length - 1; i++) {
          final previous = good[i];
          if (current.timestamp.isAtSameMomentAs(previous.timestamp)) continue;
          final distance = haversineMeters(
            previous.fix.latitude,
            previous.fix.longitude,
            current.fix.latitude,
            current.fix.longitude,
          );
          if (distance <= gpsStableMaxDeltaMeters) {
            return previous.fix.accuracy <= current.fix.accuracy
                ? previous.fix
                : current.fix;
          }
        }
      }

      if (good.length >= maxGpsSamples) {
        throw const AppException(
          'GPS readings are changing too much to verify location. Stay still in an open area and retry.',
        );
      }
      await Future<void>.delayed(gpsMinIndependentSampleInterval);
    }

    if (received == 0 && timeouts > 0) {
      throw AppException(
        'Android did not return a GPS fix within ${gpsTotalTimeout.inSeconds} seconds. Keep Location on, enable Wi-Fi/Google Location Accuracy, and retry outdoors.',
      );
    }
    if (staleCount > 0 && good.isEmpty && weakCount == 0) {
      throw const AppException(
        'Android returned only old GPS readings. Move to an open area and retry.',
      );
    }
    if (weakCount > 0 && good.isEmpty) {
      final bestFixText = bestReportedAccuracy.isFinite
          ? ' Best reading was ±${bestReportedAccuracy.round()} m.'
          : '';
      throw AppException(
        'GPS accuracy stayed above ${maxGpsAccuracyMeters.round()} m.$bestFixText Move to an open area and retry.',
      );
    }
    if (good.isNotEmpty) {
      throw const AppException(
        'Android did not provide two independent stable GPS readings in time. Stay still briefly and retry.',
      );
    }
    throw const AppException(
      'Could not get a fresh, accurate GPS location. Check location settings and retry.',
    );
  }
}

// ------------------------------------------------------------------- cloud AI
class CloudAiRepository implements AiRepository {
  @override
  Future<List<QuizDraft>> generateQuiz(String lectureTitle) async {
    final res = await _call('generateQuiz', {'title': lectureTitle});
    final list = res['questions'] as List;
    return list
        .map((q) => QuizDraft.fromMap(Map<String, dynamic>.from(q as Map)))
        .toList();
  }
}
