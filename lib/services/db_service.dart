import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// All Firestore / Cloud Functions calls in one place.
class Db {
  static final _db = FirebaseFirestore.instance;
  static String get uid => FirebaseAuth.instance.currentUser!.uid;

  // ---------------------------------------------------------------- auth/users
  static Future<void> register({
    required String name,
    required String email,
    required String password,
    required String role,
    String studentID = '',
  }) async {
    final cred = await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: password);
    await _db.collection('users').doc(cred.user!.uid).set({
      'name': name,
      'email': email,
      'role': role,
      if (role == 'student') 'studentID': studentID,
    });
  }

  /// Google sign-in (popup on web, provider flow on Android/iOS).
  static Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider();
    if (kIsWeb) {
      await FirebaseAuth.instance.signInWithPopup(provider);
    } else {
      await FirebaseAuth.instance.signInWithProvider(provider);
    }
  }

  /// Creates the profile document (role etc.) for a user who signed in with Google.
  static Future<void> createProfile({
    required String name,
    required String role,
    String studentID = '',
  }) async {
    final u = FirebaseAuth.instance.currentUser!;
    await _db.collection('users').doc(u.uid).set({
      'name': name,
      'email': u.email ?? '',
      'role': role,
      if (role == 'student') 'studentID': studentID,
    });
  }

  // ------------------------------------------------------------------- classes
  /// The teacher chooses the class ID (join code). It must be unique.
  static Future<void> createClass(String name, String semester, String code) async {
    final c = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(c)) {
      throw 'Class ID must be 4 to 12 letters or numbers';
    }
    final used = await _db.collection('classes').where('joinCode', isEqualTo: c).limit(1).get();
    if (used.docs.isNotEmpty) throw 'This class ID is already used. Choose another one';

    final classRef = _db.collection('classes').doc();
    final batch = _db.batch();
    // class_codes/<CODE> can only be created once (rules), so two classes can never share an ID.
    batch.set(_db.collection('class_codes').doc(c), {'classID': classRef.id, 'teacherID': uid});
    batch.set(classRef, {
      'name': name,
      'semester': semester,
      'teacherID': uid,
      'joinCode': c,
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      await batch.commit();
    } catch (e) {
      if ('$e'.contains('permission-denied')) throw 'This class ID is already used. Choose another one';
      rethrow;
    }
  }

  /// Updates the profile. Students also keep the copy stored in their enrollments in sync.
  static Future<void> updateProfile({required String name, String? studentID}) async {
    await _db.collection('users').doc(uid).update({
      'name': name,
      if (studentID != null) 'studentID': studentID,
    });
    if (studentID != null) {
      final q = await _db.collection('enrollments').where('studentID', isEqualTo: uid).get();
      final batch = _db.batch();
      for (final d in q.docs) {
        batch.update(d.reference, {'studentName': name, 'universityID': studentID});
      }
      await batch.commit();
    }
  }

  /// Student joins a class with its join code. Returns the class name.
  static Future<String> joinClass(String code) async {
    final q = await _db
        .collection('classes')
        .where('joinCode', isEqualTo: code.trim().toUpperCase())
        .limit(1)
        .get();
    if (q.docs.isEmpty) throw 'No class found with this code';
    final cls = q.docs.first;

    final ref = _db.collection('enrollments').doc('${cls.id}_$uid');
    if ((await ref.get()).exists) throw 'You are already enrolled in this class';

    final me = await _db.collection('users').doc(uid).get();
    await ref.set({
      'classID': cls.id,
      'className': cls.data()['name'],
      'studentID': uid,
      'studentName': me.data()!['name'],
      'universityID': me.data()!['studentID'] ?? '',
      'joinedAt': FieldValue.serverTimestamp(),
    });
    return cls.data()['name'] as String;
  }

  // ----------------------------------------------------- Cloud Function calls
  static Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      final res = await FirebaseFunctions.instance.httpsCallable(name).call(data);
      return Map<String, dynamic>.from(res.data as Map);
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'not-found' || e.code == 'unavailable') {
        throw 'Backend is not reachable. Deploy the Cloud Functions first (firebase deploy --only functions)';
      }
      throw e.message ?? e.code;
    }
  }

  static Future<Map<String, dynamic>> startSession(Map<String, dynamic> data) =>
      _call('startSession', data);

  static Future<Map<String, dynamic>> submitAttendance(
    String sessionID,
    double lat,
    double lng, {
    List<int>? answers,
    bool mocked = false,
  }) =>
      _call('submitAttendance', {
        'sessionID': sessionID,
        'latitude': lat,
        'longitude': lng,
        'mocked': mocked,
        if (answers != null) 'answers': answers,
      });

  static Future<void> closeSession(String sessionID) async {
    await _call('closeSession', {'sessionID': sessionID});
  }
}
