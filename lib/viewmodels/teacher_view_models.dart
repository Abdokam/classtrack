import 'dart:async';

import '../core/attendance_rules.dart';
import '../core/validators.dart';
import '../models/models.dart';
import '../repositories/interfaces.dart';
import 'base_view_model.dart';

class TeacherHomeViewModel extends BaseViewModel {
  TeacherHomeViewModel(this._classes, this._sessions, this._auth);
  final ClassRepository _classes;
  final SessionRepository _sessions;
  final AuthRepository _auth;

  late final Stream<List<ClassInfo>> classes = _classes.watchTeacherClasses().asBroadcastStream();
  late final Stream<AppUser?> user = _classes.watchUser().asBroadcastStream();
  late final Stream<List<SessionInfo>> sessions = _sessions.watchTeacherSessions().asBroadcastStream();

  final _students = <String, Stream<List<Enrollment>>>{};

  /// Students of all classes (cached per list so the widget can rebuild safely).
  Stream<List<Enrollment>> studentsOf(List<String> classIDs) => _students.putIfAbsent(
      classIDs.join(','), () => _classes.watchEnrollmentsForClasses(classIDs).asBroadcastStream());

  bool creating = false;

  /// Returns null on success or the error text.
  Future<String?> createClass(String name, String semester, String code) async {
    final bad = validateRequired(name, 'Enter the class name') ?? validateClassId(code);
    if (bad != null) return bad;
    creating = true;
    update();
    try {
      await _classes.createClass(name.trim(), semester.trim(), code.trim().toUpperCase());
      return null;
    } catch (e) {
      return errorText(e);
    } finally {
      creating = false;
      update();
    }
  }

  Future<void> signOut() => _auth.signOut();
}

class ClassViewModel extends BaseViewModel {
  ClassViewModel(this.classID, this._classes, this._sessions);
  final String classID;
  final ClassRepository _classes;
  final SessionRepository _sessions;

  late final Stream<List<Enrollment>> students = _classes.watchClassStudents(classID).asBroadcastStream();
  late final Stream<List<SessionInfo>> sessions = _sessions.watchClassSessions(classID).asBroadcastStream();

  final _closing = <String>{};

  /// Expired sessions that are still "active" are closed by the backend (it marks the absent students).
  void autoClose(List<SessionInfo> list, DateTime now) {
    for (final s in list) {
      if (s.status == 'active' && s.isExpiredAt(now) && _closing.add(s.id)) {
        _sessions.closeSession(s.id).catchError((Object _) {
          _closing.remove(s.id);
        });
      }
    }
  }
}

class StartSessionViewModel extends BaseViewModel {
  StartSessionViewModel(this._sessions, this._location, this._ai);
  final SessionRepository _sessions;
  final LocationRepository _location;
  final AiRepository _ai;

  String mode = 'punch_in';
  double radius = 50;
  bool starting = false;
  bool generating = false;
  String? error;

  /// Last AI draft (the teacher reviews and edits it before the session starts).
  List<QuizDraft> generated = [];
  final List<int> aiLatenciesMs = [];

  void setMode(String m) {
    mode = m;
    update();
  }

  void setRadius(double r) {
    radius = r;
    update();
  }

  int? get lastLatencyMs => aiLatenciesMs.isEmpty ? null : aiLatenciesMs.last;
  int? get avgLatencyMs =>
      aiLatenciesMs.isEmpty ? null : (aiLatenciesMs.reduce((a, b) => a + b) / aiLatenciesMs.length).round();
  int? get minLatencyMs => aiLatenciesMs.isEmpty ? null : aiLatenciesMs.reduce((a, b) => a < b ? a : b);
  int? get maxLatencyMs => aiLatenciesMs.isEmpty ? null : aiLatenciesMs.reduce((a, b) => a > b ? a : b);

  /// Asks the cloud AI for 5 draft questions. Returns null on success or the error text.
  Future<String?> generate(String lectureTitle) async {
    final title = lectureTitle.trim();
    if (title.length < 3) return 'Type the lecture title first (at least 3 letters)';
    generating = true;
    update();
    final watch = Stopwatch()..start();
    try {
      generated = await _ai.generateQuiz(title);
      watch.stop();
      aiLatenciesMs.add(watch.elapsedMilliseconds);
      return null;
    } catch (e) {
      return errorText(e);
    } finally {
      generating = false;
      update();
    }
  }

  /// Quiz mode needs 5 complete questions.
  String? validateDrafts(List<QuizDraft> drafts) {
    if (drafts.length != 5) return 'A quiz needs exactly 5 questions';
    for (final d in drafts) {
      if (d.text.trim().isEmpty || d.options.length != 4 || d.options.any((o) => o.trim().isEmpty)) {
        return 'Fill all 5 questions and their 4 options';
      }
    }
    return null;
  }

  /// Starts the session at the teacher's current location. Returns the session id, or null (see [error]).
  Future<String?> start(String classID, List<QuizDraft> drafts) async {
    error = null;
    if (mode == 'quiz') {
      error = validateDrafts(drafts);
      if (error != null) {
        update();
        return null;
      }
    }
    starting = true;
    update();
    try {
      final fix = await _location.current();
      return await _sessions.startSession(
        classID: classID,
        mode: mode,
        latitude: fix.latitude,
        longitude: fix.longitude,
        radius: radius.roundToDouble(),
        questions: mode == 'quiz' ? drafts : null,
      );
    } catch (e) {
      error = errorText(e);
      return null;
    } finally {
      starting = false;
      update();
    }
  }
}

class DashboardViewModel extends BaseViewModel {
  DashboardViewModel(this.sessionID, this._sessions, this._classes, this._attendance);
  final String sessionID;
  final SessionRepository _sessions;
  final ClassRepository _classes;
  final AttendanceRepository _attendance;

  late final Stream<SessionInfo?> session = _sessions.watchSession(sessionID).asBroadcastStream();
  late final Stream<List<AttendanceRecord>> records = _attendance.watchSessionRecords(sessionID).asBroadcastStream();
  final _students = <String, Stream<List<Enrollment>>>{};

  Stream<List<Enrollment>> studentsOf(String classID) =>
      _students.putIfAbsent(classID, () => _classes.watchClassStudents(classID).asBroadcastStream());

  String filter = 'all';
  void setFilter(String f) {
    filter = f;
    update();
  }

  bool closing = false;
  String? closeError;

  /// After expiry the backend marks every enrolled student without a record as absent.
  Future<void> closeIfNeeded(SessionInfo s, DateTime now, {bool force = false}) async {
    if (closing || s.status == 'closed') return;
    if (!force && !s.isExpiredAt(now)) return;
    closing = true;
    closeError = null;
    update();
    try {
      await _sessions.closeSession(sessionID);
    } catch (e) {
      closeError = errorText(e);
      update();
    } finally {
      closing = false;
      update();
    }
  }

  List<StudentRow> visible(SessionSummary summary) =>
      summary.rows.where((r) => filter == 'all' || r.status == filter).toList();

  /// Top 3 quiz results: best score first, then the fastest submission.
  List<StudentRow> leaderboard(SessionSummary summary) {
    final list = summary.rows.where((r) => r.status == 'present' && r.record?.quizScore != null).toList();
    list.sort((a, b) {
      final byScore = b.record!.quizScore!.compareTo(a.record!.quizScore!);
      if (byScore != 0) return byScore;
      final ta = a.record!.timestamp;
      final tb = b.record!.timestamp;
      if (ta == null || tb == null) return 0;
      return ta.compareTo(tb);
    });
    return list.take(3).toList();
  }
}

class ReportViewModel extends BaseViewModel {
  ReportViewModel(this.classID, this._classes, this._sessions, this._attendance);
  final String classID;
  final ClassRepository _classes;
  final SessionRepository _sessions;
  final AttendanceRepository _attendance;

  late final Stream<List<Enrollment>> students = _classes.watchClassStudents(classID).asBroadcastStream();
  late final Stream<List<SessionInfo>> sessions = _sessions.watchClassSessions(classID).asBroadcastStream();
  late final Stream<List<AttendanceRecord>> records = _attendance.watchClassRecords(classID).asBroadcastStream();

  List<ReportRow> rows(List<Enrollment> st, List<SessionInfo> se, List<AttendanceRecord> re) =>
      buildReport(st, se, re, DateTime.now());
}
