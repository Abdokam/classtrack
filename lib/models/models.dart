/// Plain data classes (no Firebase types) so ViewModels and tests never depend on Firebase.

DateTime? toDt(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  return (v as dynamic).toDate() as DateTime; // Firestore Timestamp
}

double? toD(dynamic v) => v == null ? null : (v as num).toDouble();

/// A readable error that can be shown to the user as it is.
class AppException implements Exception {
  final String message;
  const AppException(this.message);
  @override
  String toString() => message;
}

class AppUser {
  final String uid;
  final String name;
  final String email;
  final String role;
  final String studentID;
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.studentID = '',
  });

  bool get isTeacher => role == 'teacher';
  bool get isStudent => role == 'student';

  factory AppUser.fromMap(String uid, Map<String, dynamic> m) => AppUser(
        uid: uid,
        name: '${m['name'] ?? ''}',
        email: '${m['email'] ?? ''}',
        role: '${m['role'] ?? 'student'}',
        studentID: '${m['studentID'] ?? ''}',
      );
}

enum AuthKind { loggedOut, needsProfile, ready }

class AuthStatus {
  final AuthKind kind;
  final AppUser? user;
  final String email;
  final String displayName;
  const AuthStatus._(this.kind, this.user, this.email, this.displayName);

  const AuthStatus.loggedOut() : this._(AuthKind.loggedOut, null, '', '');
  const AuthStatus.needsProfile({String email = '', String displayName = ''})
      : this._(AuthKind.needsProfile, null, email, displayName);
  AuthStatus.ready(AppUser user)
      : this._(AuthKind.ready, user, user.email, user.name);
}

class ClassInfo {
  final String id;
  final String name;
  final String semester;
  final String teacherID;
  final String joinCode;
  const ClassInfo({
    required this.id,
    required this.name,
    this.semester = '',
    this.teacherID = '',
    this.joinCode = '',
  });

  factory ClassInfo.fromMap(String id, Map<String, dynamic> m) => ClassInfo(
        id: id,
        name: '${m['name'] ?? ''}',
        semester: '${m['semester'] ?? ''}',
        teacherID: '${m['teacherID'] ?? ''}',
        joinCode: '${m['joinCode'] ?? ''}',
      );
}

class Enrollment {
  final String id;
  final String classID;
  final String className;
  final String studentID;
  final String studentName;
  final String universityID;
  const Enrollment({
    required this.id,
    required this.classID,
    this.className = '',
    required this.studentID,
    this.studentName = '',
    this.universityID = '',
  });

  factory Enrollment.fromMap(String id, Map<String, dynamic> m) => Enrollment(
        id: id,
        classID: '${m['classID'] ?? ''}',
        className: '${m['className'] ?? ''}',
        studentID: '${m['studentID'] ?? ''}',
        studentName: '${m['studentName'] ?? ''}',
        universityID: '${m['universityID'] ?? ''}',
      );
}

class SessionInfo {
  final String id;
  final String classID;
  final String className;
  final String teacherID;
  final String mode; // punch_in | quiz
  final double latitude;
  final double longitude;
  final double radius;
  final DateTime startTime;
  final DateTime expiryTime;
  final String status; // active | closed
  const SessionInfo({
    required this.id,
    required this.classID,
    this.className = '',
    this.teacherID = '',
    required this.mode,
    required this.latitude,
    required this.longitude,
    required this.radius,
    required this.startTime,
    required this.expiryTime,
    this.status = 'active',
  });

  bool get isQuiz => mode == 'quiz';
  bool isActiveAt(DateTime now) =>
      status == 'active' && now.isBefore(expiryTime);
  bool isExpiredAt(DateTime now) => !now.isBefore(expiryTime);

  factory SessionInfo.fromMap(String id, Map<String, dynamic> m) => SessionInfo(
        id: id,
        classID: '${m['classID'] ?? ''}',
        className: '${m['className'] ?? ''}',
        teacherID: '${m['teacherID'] ?? ''}',
        mode: '${m['mode'] ?? 'punch_in'}',
        latitude: toD(m['latitude']) ?? 0,
        longitude: toD(m['longitude']) ?? 0,
        radius: toD(m['radius']) ?? 0,
        startTime: toDt(m['startTime']) ?? DateTime.now(),
        expiryTime: toDt(m['expiryTime']) ?? DateTime.now(),
        status: '${m['status'] ?? 'active'}',
      );
}

class AttendanceRecord {
  final String id;
  final String sessionID;
  final String classID;
  final String className;
  final String teacherID;
  final String studentID;
  final String studentName;
  final String mode;
  final DateTime? timestamp;
  final double? distance;
  final String status; // present | rejected | absent
  final int? quizScore;
  final bool mocked;
  const AttendanceRecord({
    required this.id,
    required this.sessionID,
    this.classID = '',
    this.className = '',
    this.teacherID = '',
    required this.studentID,
    this.studentName = '',
    this.mode = 'punch_in',
    this.timestamp,
    this.distance,
    required this.status,
    this.quizScore,
    this.mocked = false,
  });

  factory AttendanceRecord.fromMap(String id, Map<String, dynamic> m) =>
      AttendanceRecord(
        id: id,
        sessionID: '${m['sessionID'] ?? ''}',
        classID: '${m['classID'] ?? ''}',
        className: '${m['className'] ?? ''}',
        teacherID: '${m['teacherID'] ?? ''}',
        studentID: '${m['studentID'] ?? ''}',
        studentName: '${m['studentName'] ?? ''}',
        mode: '${m['mode'] ?? 'punch_in'}',
        timestamp: toDt(m['timestamp']),
        distance: toD(m['distance']),
        status: '${m['status'] ?? 'rejected'}',
        quizScore:
            m['quizScore'] == null ? null : (m['quizScore'] as num).toInt(),
        mocked: m['mocked'] == true,
      );
}

class QuizQuestion {
  final int index;
  final String text;
  final List<String> options;
  const QuizQuestion(
      {required this.index, required this.text, required this.options});
}

/// A question written (or AI-drafted) by the teacher, before the session starts.
class QuizDraft {
  final String text;
  final List<String> options;
  final int correctIndex;
  const QuizDraft(
      {required this.text, required this.options, required this.correctIndex});

  Map<String, dynamic> toMap() =>
      {'text': text, 'options': options, 'correctIndex': correctIndex};

  factory QuizDraft.fromMap(Map<String, dynamic> m) => QuizDraft(
        text: '${m['text'] ?? ''}',
        options: List<String>.from((m['options'] as List).map((o) => '$o')),
        correctIndex: (m['correctIndex'] as num).toInt(),
      );
}

/// What the backend answered for one attendance attempt.
class AttendanceResult {
  final bool accepted;
  final String
      reason; // accepted | expired | not_enrolled | already_recorded | no_location | mock_location | outside_area | incomplete
  final String message;
  final double? distance;
  final int? score;
  const AttendanceResult({
    required this.accepted,
    required this.reason,
    required this.message,
    this.distance,
    this.score,
  });

  factory AttendanceResult.fromMap(Map<String, dynamic> m) => AttendanceResult(
        accepted: m['accepted'] == true,
        reason:
            '${m['reason'] ?? (m['accepted'] == true ? 'accepted' : 'rejected')}',
        message: '${m['message'] ?? ''}',
        distance: toD(m['distance']),
        score: m['score'] == null ? null : (m['score'] as num).toInt(),
      );
}

class LocationFix {
  final double latitude;
  final double longitude;
  final double accuracy; // meters
  final bool isMocked;
  final DateTime? timestamp;
  const LocationFix({
    required this.latitude,
    required this.longitude,
    this.accuracy = 0,
    this.isMocked = false,
    this.timestamp,
  });
}
