import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:geolocator/geolocator.dart';
import 'package:google_sign_in/google_sign_in.dart';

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
    if (e.code == 'permission-denied') return 'You do not have permission to do this';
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
  return '$e';
}

Future<T> _guard<T>(Future<T> Function() f) async {
  try {
    return await f();
  } catch (e) {
    throw AppException(_friendly(e));
  }
}

Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
  try {
    final res = await FirebaseFunctions.instance.httpsCallable(name).call(data);
    return Map<String, dynamic>.from(res.data as Map);
  } on FirebaseFunctionsException catch (e) {
    if (e.code == 'not-found') {
      throw const AppException('Backend not deployed yet (firebase deploy --only functions)');
    }
    if (e.code == 'unavailable') {
      throw const AppException('No internet connection or the backend is not reachable');
    }
    throw AppException(e.message ?? e.code);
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
      FirebaseAuth.instance.currentUser?.providerData.any((p) => p.providerId == 'password') ?? false;

  @override
  String get currentEmail => FirebaseAuth.instance.currentUser?.email ?? '';

  @override
  String get currentDisplayName => FirebaseAuth.instance.currentUser?.displayName ?? '';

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
              final google = u.providerData.any((p) => p.providerId == 'google.com');
              // Email users get their profile right after sign-up; only Google users must pick a role.
              if (google) c.add(AuthStatus.needsProfile(email: u.email ?? '', displayName: u.displayName ?? ''));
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
        () => FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password),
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
        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: password);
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
  Future<void> createProfile({required String name, required String role, String studentID = ''}) =>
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
      .map((s) => s.docs.map((d) => ClassInfo.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Enrollment>> watchClassStudents(String classID) => _db
      .collection('enrollments')
      .where('classID', isEqualTo: classID)
      .snapshots()
      .map((s) => s.docs.map((d) => Enrollment.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Enrollment>> watchMyEnrollments() => _db
      .collection('enrollments')
      .where('studentID', isEqualTo: _uid)
      .snapshots()
      .map((s) => s.docs.map((d) => Enrollment.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Enrollment>> watchEnrollmentsForClasses(List<String> classIDs) {
    if (classIDs.isEmpty) return Stream.value(const <Enrollment>[]);
    return _db
        .collection('enrollments')
        .where('classID', whereIn: classIDs)
        .snapshots()
        .map((s) => s.docs.map((d) => Enrollment.fromMap(d.id, d.data())).toList());
  }

  @override
  Future<void> createClass(String name, String semester, String code) => _guard(() async {
        final c = code.trim().toUpperCase();
        if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(c)) {
          throw const AppException('Class ID must be 4 to 12 letters or numbers');
        }
        final used = await _db.collection('classes').where('joinCode', isEqualTo: c).limit(1).get();
        if (used.docs.isNotEmpty) {
          throw const AppException('This class ID is already used. Choose another one');
        }
        final classRef = _db.collection('classes').doc();
        final batch = _db.batch();
        // class_codes/<CODE> can be created only once (Security Rules): two classes can never share an ID.
        batch.set(_db.collection('class_codes').doc(c), {'classID': classRef.id, 'teacherID': _uid});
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
            throw const AppException('This class ID is already used. Choose another one');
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
        if (q.docs.isEmpty) throw const AppException('No class found with this code');
        final cls = q.docs.first;
        final ref = _db.collection('enrollments').doc('${cls.id}_$_uid');
        if ((await ref.get()).exists) throw const AppException('You are already enrolled in this class');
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
  Future<void> updateProfile({required String name, String? studentID}) => _guard(() async {
        await _db.collection('users').doc(_uid).update({
          'name': name,
          if (studentID != null) 'studentID': studentID,
        });
        if (studentID != null) {
          // keep the copy stored in the enrollments (shown to teachers) in sync
          final q = await _db.collection('enrollments').where('studentID', isEqualTo: _uid).get();
          final batch = _db.batch();
          for (final d in q.docs) {
            batch.update(d.reference, {'studentName': name, 'universityID': studentID});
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
      .snapshots()
      .map((s) => _list(s)..sort((a, b) => b.startTime.compareTo(a.startTime)));

  @override
  Stream<List<SessionInfo>> watchTeacherSessions() =>
      _db.collection('attendance_sessions').where('teacherID', isEqualTo: _uid).snapshots().map(_list);

  @override
  Stream<List<SessionInfo>> watchSessionsForClasses(List<String> classIDs) {
    if (classIDs.isEmpty) return Stream.value(const <SessionInfo>[]);
    return _db.collection('attendance_sessions').where('classID', whereIn: classIDs).snapshots().map(_list);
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
      if (questions != null) 'questions': questions.map((q) => q.toMap()).toList(),
    });
    return res['sessionID'] as String;
  }

  @override
  Future<void> closeSession(String sessionID) async {
    await _call('closeSession', {'sessionID': sessionID});
  }

  @override
  Future<List<QuizQuestion>> loadQuestions(String sessionID) => _guard(() async {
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
                  options: List<String>.from((d.data()['options'] as List).map((o) => '$o')),
                ))
            .toList();
      });
}

// ------------------------------------------------------------------ attendance
class FirebaseAttendanceRepository implements AttendanceRepository {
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
    required bool mocked,
    List<int>? answers,
  }) async {
    final res = await _call('submitAttendance', {
      'sessionID': sessionID,
      'latitude': latitude,
      'longitude': longitude,
      'mocked': mocked,
      if (answers != null) 'answers': answers,
    });
    return AttendanceResult.fromMap(res);
  }
}

// -------------------------------------------------------------------- location
class GeolocatorLocationRepository implements LocationRepository {
  @override
  Future<LocationFix> current() async {
    // 1) is the location service (GPS) on?
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const AppException('Please turn on the GPS / location service');
    }
    // 2) permission
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever) {
      throw const AppException('Location permission is blocked. Open the app settings and allow location while in use');
    }
    if (perm == LocationPermission.denied) {
      throw const AppException('Location permission is required to take attendance');
    }
    // 3) position
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
      return LocationFix(
        latitude: p.latitude,
        longitude: p.longitude,
        accuracy: p.accuracy,
        isMocked: p.isMocked,
      );
    } on TimeoutException {
      throw const AppException('Could not get your location in time. Move near a window and try again');
    }
  }
}

// ------------------------------------------------------------------- cloud AI
class CloudAiRepository implements AiRepository {
  @override
  Future<List<QuizDraft>> generateQuiz(String lectureTitle) async {
    final res = await _call('generateQuiz', {'title': lectureTitle});
    final list = res['questions'] as List;
    return list.map((q) => QuizDraft.fromMap(Map<String, dynamic>.from(q as Map))).toList();
  }
}
