import 'dart:async';

import 'package:classtrack/models/models.dart';
import 'package:classtrack/repositories/interfaces.dart';

/// Handwritten fake repositories: no Firebase, no device, fully controlled by the test.

class FakeAuthRepository implements AuthRepository {
  final Map<String, String> accounts = {}; // email -> password
  bool signedIn = false;
  String? lastResetEmail;
  int registerCalls = 0;

  @override
  String get uid => 'u1';
  @override
  bool get hasPasswordProvider => true;
  @override
  String get currentEmail => 'student@test.com';
  @override
  String get currentDisplayName => 'Test';

  @override
  Stream<AuthStatus> watch() => Stream.value(const AuthStatus.loggedOut());

  @override
  Future<void> signIn(String email, String password) async {
    if (accounts[email] != password) throw const AppException('Wrong email or password');
    signedIn = true;
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String role,
    String studentID = '',
  }) async {
    registerCalls++;
    if (accounts.containsKey(email)) throw const AppException('This email already has an account');
    accounts[email] = password;
    signedIn = true;
  }

  @override
  Future<void> signInWithGoogle() async => signedIn = true;

  @override
  Future<void> createProfile({required String name, required String role, String studentID = ''}) async {}

  @override
  Future<void> sendPasswordReset(String email) async => lastResetEmail = email;

  @override
  Future<void> signOut() async => signedIn = false;
}

class FakeClassRepository implements ClassRepository {
  AppUser? user;
  List<Enrollment> enrollments = [];
  List<ClassInfo> classes = [];
  int createCalls = 0;
  String? lastCode;

  @override
  Stream<AppUser?> watchUser() => Stream.value(user);
  @override
  Stream<List<ClassInfo>> watchTeacherClasses() => Stream.value(classes);
  @override
  Stream<List<Enrollment>> watchClassStudents(String classID) => Stream.value(enrollments);
  @override
  Stream<List<Enrollment>> watchMyEnrollments() => Stream.value(enrollments);
  @override
  Stream<List<Enrollment>> watchEnrollmentsForClasses(List<String> classIDs) => Stream.value(enrollments);

  @override
  Future<void> createClass(String name, String semester, String code) async {
    createCalls++;
    lastCode = code;
  }

  @override
  Future<String> joinClass(String code) async {
    if (code.trim().toUpperCase() != 'MOBILE26') throw const AppException('No class found with this code');
    return 'Mobile Programming';
  }

  @override
  Future<void> updateProfile({required String name, String? studentID}) async {}
}

class FakeSessionRepository implements SessionRepository {
  List<SessionInfo> sessions = [];
  List<QuizQuestion> questions = [];
  List<QuizDraft>? startedWith;
  int startCalls = 0;

  @override
  Stream<SessionInfo?> watchSession(String sessionID) => Stream.value(sessions.isEmpty ? null : sessions.first);
  @override
  Stream<List<SessionInfo>> watchClassSessions(String classID) => Stream.value(sessions);
  @override
  Stream<List<SessionInfo>> watchTeacherSessions() => Stream.value(sessions);
  @override
  Stream<List<SessionInfo>> watchSessionsForClasses(List<String> classIDs) => Stream.value(sessions);

  @override
  Future<String> startSession({
    required String classID,
    required String mode,
    required double latitude,
    required double longitude,
    required double radius,
    List<QuizDraft>? questions,
  }) async {
    startCalls++;
    startedWith = questions;
    return 'session-1';
  }

  @override
  Future<void> closeSession(String sessionID) async {}

  @override
  Future<List<QuizQuestion>> loadQuestions(String sessionID) async => questions;
}

class FakeAttendanceRepository implements AttendanceRepository {
  AttendanceResult nextResult = const AttendanceResult(
    accepted: true,
    reason: 'accepted',
    message: 'Attendance recorded successfully',
    distance: 12,
  );
  Object? submitError;
  int submitCalls = 0;
  List<int>? lastAnswers;
  bool? lastMocked;
  List<AttendanceRecord> records = [];

  @override
  Stream<AttendanceRecord?> watchMyRecord(String sessionID) => Stream.value(null);
  @override
  Stream<List<AttendanceRecord>> watchMyRecords() => Stream.value(records);
  @override
  Stream<List<AttendanceRecord>> watchSessionRecords(String sessionID) => Stream.value(records);
  @override
  Stream<List<AttendanceRecord>> watchClassRecords(String classID) => Stream.value(records);

  @override
  Future<AttendanceResult> submit({
    required String sessionID,
    required double latitude,
    required double longitude,
    required bool mocked,
    List<int>? answers,
  }) async {
    submitCalls++;
    lastAnswers = answers;
    lastMocked = mocked;
    if (submitError != null) throw submitError!;
    return nextResult;
  }
}

class FakeLocationRepository implements LocationRepository {
  LocationFix fix = const LocationFix(latitude: 30.0444, longitude: 31.2357, accuracy: 10);
  String? error;
  int calls = 0;

  @override
  Future<LocationFix> current() async {
    calls++;
    if (error != null) throw AppException(error!);
    return fix;
  }
}

class FakeAiRepository implements AiRepository {
  String? error;
  int calls = 0;
  Duration delay = const Duration(milliseconds: 20);

  @override
  Future<List<QuizDraft>> generateQuiz(String lectureTitle) async {
    calls++;
    await Future<void>.delayed(delay);
    if (error != null) throw AppException(error!);
    return List.generate(
      5,
      (i) => QuizDraft(
        text: '$lectureTitle question ${i + 1}',
        options: const ['A', 'B', 'C', 'D'],
        correctIndex: i % 4,
      ),
    );
  }
}

// ----------------------------------------------------------------- sample data
SessionInfo sampleSession({String mode = 'punch_in', Duration lasts = const Duration(minutes: 2), double radius = 50}) {
  final now = DateTime.now();
  return SessionInfo(
    id: 's1',
    classID: 'c1',
    className: 'Mobile Programming',
    teacherID: 't1',
    mode: mode,
    latitude: 30.0444,
    longitude: 31.2357,
    radius: radius,
    startTime: now,
    expiryTime: now.add(lasts),
  );
}

List<QuizQuestion> fiveQuestions() => List.generate(
      5,
      (i) => QuizQuestion(index: i, text: 'Question ${i + 1}?', options: ['Q${i}A', 'Q${i}B', 'Q${i}C', 'Q${i}D']),
    );
