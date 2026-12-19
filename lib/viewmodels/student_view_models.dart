import '../core/attendance_rules.dart';
import '../models/models.dart';
import '../repositories/interfaces.dart';
import 'base_view_model.dart';

class StudentHomeViewModel extends BaseViewModel {
  StudentHomeViewModel(this._classes, this._sessions, this._attendance);
  final ClassRepository _classes;
  final SessionRepository _sessions;
  final AttendanceRepository _attendance;

  late final Stream<List<Enrollment>> enrollments =
      _classes.watchMyEnrollments().asBroadcastStream();
  late final Stream<AppUser?> user = _classes.watchUser().asBroadcastStream();
  late final Stream<List<AttendanceRecord>> records =
      _attendance.watchMyRecords().asBroadcastStream();
  final _sessionStreams = <String, Stream<List<SessionInfo>>>{};

  /// Sessions of my classes. Every enrolled student SEES a session, wherever he is.
  Stream<List<SessionInfo>> sessionsFor(List<String> classIDs) =>
      _sessionStreams.putIfAbsent(
          classIDs.join(','),
          () =>
              _sessions.watchSessionsForClasses(classIDs).asBroadcastStream());

  /// Only the sessions that can still accept attendance.
  List<SessionInfo> activeOnly(List<SessionInfo> all, DateTime now) =>
      all.where((s) => s.isActiveAt(now)).toList();

  String? lastJoinedName;

  /// Returns null on success (see [lastJoinedName]) or the error text.
  Future<String?> join(String code) async {
    if (code.trim().isEmpty) return 'Enter the class ID';
    try {
      lastJoinedName = await _classes.joinClass(code);
      return null;
    } catch (e) {
      return errorText(e);
    }
  }
}

enum PunchStatus { idle, locating, submitting, accepted, rejected }

/// MVVM for the student PUNCH IN screen.
class PunchInViewModel extends BaseViewModel {
  PunchInViewModel(this._attendance, this._location, this.session);
  final AttendanceRepository _attendance;
  final LocationRepository _location;
  final SessionInfo session;

  PunchStatus status = PunchStatus.idle;
  LocationFix? fix;
  double? distance; // meters to the teacher
  AttendanceResult? result;
  String? error;
  bool expired = false;
  int shakeCount =
      0; // increases on every rejection (drives the shake animation)

  late final Stream<AttendanceRecord?> myRecord =
      _attendance.watchMyRecord(session.id).asBroadcastStream();

  bool get busy =>
      status == PunchStatus.locating || status == PunchStatus.submitting;
  bool get insideArea =>
      distance != null && isWithinRadius(distance!, session.radius);
  bool get borderline =>
      distance != null &&
      fix != null &&
      isBorderline(distance!, session.radius, fix!.accuracy);

  void markExpired() {
    expired = true;
    update();
  }

  void _measure(LocationFix f) {
    fix = f;
    distance = haversineMeters(
        f.latitude, f.longitude, session.latitude, session.longitude);
  }

  /// Shows the distance to the teacher before the student taps PUNCH IN.
  Future<void> refreshLocation() async {
    if (busy) return;
    status = PunchStatus.locating;
    error = null;
    update();
    try {
      _measure(await _location.current());
    } catch (e) {
      // Clear stale distance/accuracy so an old reading is never shown as current.
      fix = null;
      distance = null;
      error = errorText(e);
    }
    status = PunchStatus.idle;
    update();
  }

  /// Sends the position to the backend. The backend takes the real decision.
  Future<void> punch() async {
    if (busy || status == PunchStatus.accepted) return;
    error = null;
    if (expired || !session.isActiveAt(DateTime.now())) {
      expired = true;
      result = const AttendanceResult(
          accepted: false,
          reason: 'expired',
          message: 'The session has expired');
      status = PunchStatus.rejected;
      shakeCount++;
      update();
      return;
    }
    status = PunchStatus.locating;
    update();
    try {
      final LocationFix f;
      try {
        f = await _location.current();
        _measure(f);
      } catch (e) {
        // Clear stale distance/accuracy so an old reading is never shown as current.
        fix = null;
        distance = null;
        rethrow;
      }
      status = PunchStatus.submitting;
      update();
      final res = await _attendance.submitFix(
        sessionID: session.id,
        fix: f,
      );
      result = res;
      if (res.distance != null) distance = res.distance;
      if (res.accepted) {
        status = PunchStatus.accepted;
      } else {
        status = PunchStatus.rejected;
        shakeCount++;
      }
    } catch (e) {
      error = errorText(e);
      status = PunchStatus.idle;
    }
    update();
  }
}

/// MVVM for the student quiz screen (Mode 2).
class QuizViewModel extends BaseViewModel {
  QuizViewModel(this._attendance, this._sessions, this._location, this.session);
  final AttendanceRepository _attendance;
  final SessionRepository _sessions;
  final LocationRepository _location;
  final SessionInfo session;

  static const questionCount = 5;

  List<QuizQuestion> questions = [];
  final List<int?> answers = List<int?>.filled(questionCount, null);
  int index = 0;
  bool loading = true;
  bool submitting = false;
  bool expired = false;
  String? error;
  AttendanceResult? result;

  int get answeredCount => answers.where((a) => a != null).length;
  bool get canSubmit => !submitting && result == null && allAnswered(answers);
  bool get isLast => index == questionCount - 1;

  Future<void> load() async {
    loading = true;
    update();
    try {
      questions = await _sessions.loadQuestions(session.id);
    } catch (e) {
      error = errorText(e);
    }
    loading = false;
    update();
  }

  void select(int option) {
    answers[index] = option;
    update();
  }

  void goTo(int i) {
    if (i < 0 || i >= questionCount) return;
    index = i;
    update();
  }

  void next() => goTo(index + 1);
  void back() => goTo(index - 1);

  void markExpired() {
    expired = true;
    update();
  }

  Future<void> submit() async {
    if (!canSubmit) return;
    submitting = true;
    error = null;
    update();
    try {
      final f = await _location.current();
      result = await _attendance.submitFix(
        sessionID: session.id,
        fix: f,
        answers: answers.map((a) => a!).toList(),
      );
    } catch (e) {
      error = errorText(e);
    }
    submitting = false;
    update();
  }
}

class HistoryViewModel extends BaseViewModel {
  HistoryViewModel(this._attendance);
  final AttendanceRepository _attendance;
  late final Stream<List<AttendanceRecord>> records =
      _attendance.watchMyRecords().asBroadcastStream();
}

class ProfileViewModel extends BaseViewModel {
  ProfileViewModel(this._classes, this._sessions, this._attendance, this._auth);
  final ClassRepository _classes;
  final SessionRepository _sessions;
  final AttendanceRepository _attendance;
  final AuthRepository _auth;

  late final Stream<AppUser?> user = _classes.watchUser().asBroadcastStream();
  late final Stream<List<ClassInfo>> teacherClasses =
      _classes.watchTeacherClasses().asBroadcastStream();
  late final Stream<List<SessionInfo>> teacherSessions =
      _sessions.watchTeacherSessions().asBroadcastStream();
  late final Stream<List<Enrollment>> enrollments =
      _classes.watchMyEnrollments().asBroadcastStream();
  late final Stream<List<AttendanceRecord>> records =
      _attendance.watchMyRecords().asBroadcastStream();

  bool busy = false;
  bool get canChangePassword => _auth.hasPasswordProvider;
  String get email => _auth.currentEmail;

  /// Returns null on success or the error text.
  Future<String?> save(String name, String? studentID) async {
    if (name.trim().isEmpty) return 'Name cannot be empty';
    if (studentID != null && studentID.trim().isEmpty)
      return 'Student ID cannot be empty';
    busy = true;
    update();
    try {
      await _classes.updateProfile(
          name: name.trim(), studentID: studentID?.trim());
      return null;
    } catch (e) {
      return errorText(e);
    } finally {
      busy = false;
      update();
    }
  }

  Future<String?> resetPassword() async {
    try {
      await _auth.sendPasswordReset(_auth.currentEmail);
      return null;
    } catch (e) {
      return errorText(e);
    }
  }

  Future<void> signOut() => _auth.signOut();
}
