import 'dart:math' as math;

import '../models/models.dart';

/// Pure business rules. No Flutter, no Firebase: they run in plain unit tests.
/// The backend (Cloud Function) repeats the same checks, the client only uses them for previews.

const int sessionSeconds = 120; // a session lasts exactly 2 minutes
const double earthRadiusMeters = 6371000.0;

// GPS quality rules (client collects; server still makes the final attendance decision).
// 150m works on phones/laptops in real indoor conditions and still rejects clearly broken fixes (km off).
// A browser has no GPS at all: Chrome derives the position from Wi-Fi/IP, which is
// routinely 50-200m off, so there the limit is effectively disabled.
const double maxGpsAccuracyMeters = 150;
const double maxGpsAccuracyMetersWeb = 2000;
const int minStableGpsSamples = 2;
const int maxGpsSamples = 6;
const double gpsStableMaxDeltaMeters = 15;
const Duration gpsTotalTimeout = Duration(seconds: 45);
const Duration gpsFixMaxAge = Duration(seconds: 15);
const Duration gpsMaxFutureSkew = Duration(seconds: 2);
const Duration gpsMinIndependentSampleInterval = Duration(milliseconds: 500);

/// Distance in meters between two GPS points (Haversine formula).
double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadiusMeters * math.asin(math.min(1.0, math.sqrt(a)));
}

/// Inside the allowed area. The boundary counts as inside (distance == radius).
bool isWithinRadius(double distance, double radius) => distance <= radius;

/// True when the position is close enough to the border that GPS error could change the answer.
bool isBorderline(double distance, double radius, double accuracy) =>
    (distance - radius).abs() <= accuracy;

bool isSessionActive(
        {required DateTime now,
        required DateTime expiry,
        String status = 'active'}) =>
    status == 'active' && now.isBefore(expiry);

/// Deterministic record id: it makes "one record per student per session" impossible to break.
String recordId(String sessionID, String studentID) =>
    '${sessionID}_$studentID';

enum AttendanceDecision {
  accepted,
  expired,
  notEnrolled,
  alreadyRecorded,
  noLocation,
  mockLocation,
  outsideArea,
}

/// Same order as the backend: session -> enrollment -> duplicate -> GPS -> fake GPS -> radius.
AttendanceDecision decideAttendance({
  required bool sessionActive,
  required bool enrolled,
  required bool alreadyPresent,
  required bool hasLocation,
  required bool mocked,
  required double distance,
  required double radius,
}) {
  if (!sessionActive) return AttendanceDecision.expired;
  if (!enrolled) return AttendanceDecision.notEnrolled;
  if (alreadyPresent) return AttendanceDecision.alreadyRecorded;
  if (!hasLocation) return AttendanceDecision.noLocation;
  if (mocked) return AttendanceDecision.mockLocation;
  if (!isWithinRadius(distance, radius)) return AttendanceDecision.outsideArea;
  return AttendanceDecision.accepted;
}

/// Score out of the number of questions.
int quizScore(List<int> answers, List<int> correct) {
  var score = 0;
  for (var i = 0; i < correct.length && i < answers.length; i++) {
    if (answers[i] == correct[i]) score++;
  }
  return score;
}

bool allAnswered(List<int?> answers) =>
    answers.isNotEmpty && answers.every((a) => a != null);

/// Title shown to the student for a backend reason code.
String reasonTitle(String reason) {
  switch (reason) {
    case 'accepted':
      return 'You are present';
    case 'outside_area':
      return 'Outside allowed area';
    case 'expired':
      return 'Session expired';
    case 'already_recorded':
      return 'Already recorded';
    case 'not_enrolled':
      return 'Not enrolled';
    case 'no_location':
      return 'Location unavailable';
    case 'stale_location':
      return 'GPS reading is too old';
    case 'poor_location':
      return 'GPS accuracy is too low';
    case 'mock_location':
      return 'Fake location detected';
    case 'incomplete':
      return 'Quiz not complete';
    default:
      return 'Not recorded';
  }
}

// ------------------------------------------------------------ dashboard / report
class StudentRow {
  final Enrollment student;
  final String status; // present | rejected | absent | waiting
  final AttendanceRecord? record;
  const StudentRow(this.student, this.status, this.record);
}

class SessionSummary {
  final List<StudentRow> rows;
  final int present;
  final int rejected;
  final int absent;
  final int waiting;
  const SessionSummary(
      this.rows, this.present, this.rejected, this.absent, this.waiting);
  int get total => rows.length;
  double get rate => total == 0 ? 0 : present / total;
}

/// Combines the class list with the records of one session.
SessionSummary summarizeSession(
    List<Enrollment> students, List<AttendanceRecord> records,
    {required bool expired}) {
  final byStudent = {for (final r in records) r.studentID: r};
  final rows = students.map((s) {
    final rec = byStudent[s.studentID];
    return StudentRow(s, rec?.status ?? (expired ? 'absent' : 'waiting'), rec);
  }).toList();
  int count(String k) => rows.where((r) => r.status == k).length;
  return SessionSummary(rows, count('present'), count('rejected'),
      count('absent'), count('waiting'));
}

class AttendanceStats {
  final int present;
  final int total;
  final int streak; // most recent sessions in a row with status "present"
  const AttendanceStats(this.present, this.total, this.streak);
  double get rate => total == 0 ? 0 : present / total;
}

/// [records] must be sorted newest first.
AttendanceStats attendanceStats(List<AttendanceRecord> records) {
  final present = records.where((r) => r.status == 'present').length;
  var streak = 0;
  for (final r in records) {
    if (r.status != 'present') break;
    streak++;
  }
  return AttendanceStats(present, records.length, streak);
}

class ReportRow {
  final String name;
  final String universityID;
  final int present;
  final int rejected;
  final int absent;
  final int percent;
  const ReportRow(this.name, this.universityID, this.present, this.rejected,
      this.absent, this.percent);
}

/// Per-student totals over the sessions that already finished.
List<ReportRow> buildReport(
  List<Enrollment> students,
  List<SessionInfo> sessions,
  List<AttendanceRecord> records,
  DateTime now,
) {
  final finished =
      sessions.where((s) => s.isExpiredAt(now)).map((s) => s.id).toSet();
  final total = finished.length;
  final recs = records.where((r) => finished.contains(r.sessionID)).toList();
  final rows = students.map((st) {
    final mine = recs.where((r) => r.studentID == st.studentID);
    final present = mine.where((r) => r.status == 'present').length;
    final rejected = mine.where((r) => r.status == 'rejected').length;
    final absent = math.max(0, total - present - rejected);
    final pct = total == 0 ? 0 : (present * 100 / total).round();
    return ReportRow(
        st.studentName, st.universityID, present, rejected, absent, pct);
  }).toList();
  rows.sort((a, b) => b.percent.compareTo(a.percent));
  return rows;
}

// ------------------------------------------------------------------------ CSV
String sessionCsv(SessionSummary s) {
  final b = StringBuffer('Name,University ID,Status,Distance (m),Quiz score\n');
  for (final r in s.rows) {
    b.writeln(
        '"${r.student.studentName}",${r.student.universityID},${r.status},'
        '${r.record?.distance ?? ''},${r.record?.quizScore ?? ''}');
  }
  return b.toString();
}

String reportCsv(List<ReportRow> rows) {
  final b =
      StringBuffer('Name,University ID,Present,Rejected,Absent,Attendance %\n');
  for (final r in rows) {
    b.writeln(
        '"${r.name}",${r.universityID},${r.present},${r.rejected},${r.absent},${r.percent}');
  }
  return b.toString();
}
