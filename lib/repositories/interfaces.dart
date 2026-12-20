import '../models/models.dart';

/// Repository contracts. ViewModels depend on these, never on Firebase,
/// so tests can plug in handwritten fakes.

abstract class AuthRepository {
  String get uid;
  Stream<AuthStatus> watch();
  bool get hasPasswordProvider;
  String get currentEmail;
  String get currentDisplayName;
  Future<void> signIn(String email, String password);
  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String role,
    String studentID = '',
  });
  Future<void> signInWithGoogle();
  Future<void> createProfile(
      {required String name, required String role, String studentID = ''});
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
}

abstract class ClassRepository {
  Stream<AppUser?> watchUser();
  Stream<List<ClassInfo>> watchTeacherClasses();
  Stream<List<Enrollment>> watchClassStudents(String classID);
  Stream<List<Enrollment>> watchMyEnrollments();
  Stream<List<Enrollment>> watchEnrollmentsForClasses(List<String> classIDs);
  Future<void> createClass(String name, String semester, String code);
  Future<String> joinClass(String code);
  Future<void> updateProfile({required String name, String? studentID});
}

abstract class SessionRepository {
  Stream<SessionInfo?> watchSession(String sessionID);
  Stream<List<SessionInfo>> watchClassSessions(String classID);
  Stream<List<SessionInfo>> watchTeacherSessions();
  Stream<List<SessionInfo>> watchSessionsForClasses(List<String> classIDs);
  Future<String> startSession({
    required String classID,
    required String mode,
    required double latitude,
    required double longitude,
    required double radius,
    List<QuizDraft>? questions,
  });
  Future<void> closeSession(String sessionID);
  Future<List<QuizQuestion>> loadQuestions(String sessionID);
}

abstract class AttendanceRepository {
  Stream<AttendanceRecord?> watchMyRecord(String sessionID);
  Stream<List<AttendanceRecord>> watchMyRecords();
  Stream<List<AttendanceRecord>> watchSessionRecords(String sessionID);
  Stream<List<AttendanceRecord>> watchClassRecords(String classID);
  Future<AttendanceResult> submit({
    required String sessionID,
    required double latitude,
    required double longitude,
    required double accuracy,
    required bool mocked,
    DateTime? fixTimestamp,
    List<int>? answers,
  });
}

abstract class FreshLocationAttendanceRepository {
  Future<AttendanceResult> submitWithLocation({
    required String sessionID,
    required LocationFix fix,
    List<int>? answers,
  });
}

extension AttendanceLocationSubmit on AttendanceRepository {
  Future<AttendanceResult> submitFix({
    required String sessionID,
    required LocationFix fix,
    List<int>? answers,
  }) {
    final repository = this;
    if (repository is FreshLocationAttendanceRepository &&
        fix.timestamp != null) {
      return (repository as FreshLocationAttendanceRepository)
          .submitWithLocation(
        sessionID: sessionID,
        fix: fix,
        answers: answers,
      );
    }
    // Preserve compatibility with existing fake repositories and older data sources.
    return submit(
      sessionID: sessionID,
      latitude: fix.latitude,
      longitude: fix.longitude,
      accuracy: fix.accuracy,
      mocked: fix.isMocked,
      fixTimestamp: fix.timestamp,
      answers: answers,
    );
  }
}

abstract class LocationRepository {
  /// Throws [AppException] with a readable message (GPS off, permission denied...).
  Future<LocationFix> current();
}

abstract class AiRepository {
  /// Cloud AI: five draft questions for a lecture title (the key stays on the backend).
  Future<List<QuizDraft>> generateQuiz(String lectureTitle);
}

/// Everything a screen may need. Production code uses Firebase implementations,
/// tests replace them with fakes.
class AppDeps {
  final AuthRepository auth;
  final ClassRepository classes;
  final SessionRepository sessions;
  final AttendanceRepository attendance;
  final LocationRepository location;
  final AiRepository ai;
  const AppDeps({
    required this.auth,
    required this.classes,
    required this.sessions,
    required this.attendance,
    required this.location,
    required this.ai,
  });

  static AppDeps? _current;
  static AppDeps get current {
    final d = _current;
    if (d == null) throw StateError('AppDeps.use(...) was not called');
    return d;
  }

  static void use(AppDeps deps) => _current = deps;
}
