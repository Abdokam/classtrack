import 'package:classtrack/core/attendance_rules.dart';
import 'package:classtrack/core/validators.dart';
import 'package:classtrack/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

Enrollment student(String id, String name) =>
    Enrollment(id: 'c1_$id', classID: 'c1', studentID: id, studentName: name, universityID: '2026$id');

AttendanceRecord record(String sessionID, String studentID, String status, {int? score, DateTime? at}) =>
    AttendanceRecord(
        id: '${sessionID}_$studentID',
        sessionID: sessionID,
        studentID: studentID,
        status: status,
        quizScore: score,
        timestamp: at);

void main() {
  group('radius check', () {
    test('inside the radius is accepted (23 m of 50 m)', () {
      expect(isWithinRadius(23, 50), isTrue);
    });

    test('boundary: distance equal to the radius is inside', () {
      expect(isWithinRadius(50, 50), isTrue);
    });

    test('outside the radius is rejected (183 m of 50 m)', () {
      expect(isWithinRadius(183, 50), isFalse);
    });

    test('borderline positions are flagged when GPS accuracy can change the answer', () {
      expect(isBorderline(47, 50, 30), isTrue); // 47 m with +-30 m accuracy
      expect(isBorderline(10, 50, 5), isFalse);
    });
  });

  group('session expiry', () {
    final start = DateTime(2026, 12, 12, 9, 0, 0);
    final expiry = start.add(const Duration(seconds: sessionSeconds));

    test('a session lasts exactly 2 minutes', () {
      expect(expiry.difference(start).inSeconds, 120);
    });

    test('active one second before expiry', () {
      expect(isSessionActive(now: expiry.subtract(const Duration(seconds: 1)), expiry: expiry), isTrue);
    });

    test('expired exactly at expiry time', () {
      expect(isSessionActive(now: expiry, expiry: expiry), isFalse);
    });

    test('a closed session is never active', () {
      expect(isSessionActive(now: start, expiry: expiry, status: 'closed'), isFalse);
    });
  });

  group('one record per student per session', () {
    test('record id is deterministic, so a second attempt overwrites the same document', () {
      expect(recordId('s1', 'u9'), recordId('s1', 'u9'));
      expect(recordId('s1', 'u9'), isNot(recordId('s2', 'u9')));
    });

    test('a student who is already present is not recorded twice', () {
      final d = decideAttendance(
        sessionActive: true,
        enrolled: true,
        alreadyPresent: true,
        hasLocation: true,
        mocked: false,
        distance: 5,
        radius: 50,
      );
      expect(d, AttendanceDecision.alreadyRecorded);
    });
  });

  group('attendance decision (same order as the backend)', () {
    AttendanceDecision decide({
      bool active = true,
      bool enrolled = true,
      bool already = false,
      bool gps = true,
      bool mocked = false,
      double distance = 20,
    }) =>
        decideAttendance(
          sessionActive: active,
          enrolled: enrolled,
          alreadyPresent: already,
          hasLocation: gps,
          mocked: mocked,
          distance: distance,
          radius: 50,
        );

    test('accepted when everything is fine', () => expect(decide(), AttendanceDecision.accepted));
    test('expired session wins over everything else',
        () => expect(decide(active: false, enrolled: false), AttendanceDecision.expired));
    test('not enrolled', () => expect(decide(enrolled: false), AttendanceDecision.notEnrolled));
    test('no GPS', () => expect(decide(gps: false), AttendanceDecision.noLocation));
    test('fake GPS is rejected even inside the radius',
        () => expect(decide(mocked: true), AttendanceDecision.mockLocation));
    test('outside the area', () => expect(decide(distance: 183), AttendanceDecision.outsideArea));
  });

  group('distance', () {
    test('same point is 0 m', () {
      expect(haversineMeters(30.0444, 31.2357, 30.0444, 31.2357), closeTo(0, 0.001));
    });

    test('0.001 degree of latitude is about 111 m', () {
      expect(haversineMeters(30.0, 31.0, 30.001, 31.0), closeTo(111.2, 1.0));
    });
  });

  group('quiz', () {
    test('score counts the correct answers (4 of 5)', () {
      expect(quizScore([0, 1, 2, 3, 0], [0, 1, 2, 3, 1]), 4);
    });

    test('score is 0 when every answer is wrong', () {
      expect(quizScore([1, 1, 1, 1, 1], [0, 0, 0, 0, 0]), 0);
    });

    test('quiz is complete only when all 5 questions are answered', () {
      expect(allAnswered([0, 1, null, 3, 2]), isFalse);
      expect(allAnswered([0, 1, 2, 3, 2]), isTrue);
    });
  });

  group('messages and validators', () {
    test('every backend reason has a clear title', () {
      expect(reasonTitle('outside_area'), 'Outside allowed area');
      expect(reasonTitle('expired'), 'Session expired');
      expect(reasonTitle('already_recorded'), 'Already recorded');
      expect(reasonTitle('accepted'), 'You are present');
    });

    test('class ID must be 4 to 12 letters or numbers', () {
      expect(validateClassId('MOB26'), isNull);
      expect(validateClassId('ab'), isNotNull);
      expect(validateClassId('with space'), isNotNull);
    });

    test('email and password validation', () {
      expect(validateEmail('a@b.com'), isNull);
      expect(validateEmail('nope'), isNotNull);
      expect(validatePassword('12345'), isNotNull);
      expect(validatePassword('123456'), isNull);
    });
  });

  group('dashboard and reports', () {
    final students = [student('1', 'Ahmed'), student('2', 'Sara'), student('3', 'Mohamed'), student('4', 'Ali')];

    test('live session: students without a record are waiting', () {
      final s = summarizeSession(students, [record('s1', '1', 'present')], expired: false);
      expect(s.present, 1);
      expect(s.waiting, 3);
      expect(s.absent, 0);
    });

    test('closed session: students without a record are absent', () {
      final s = summarizeSession(
        students,
        [record('s1', '1', 'present'), record('s1', '2', 'present'), record('s1', '3', 'rejected')],
        expired: true,
      );
      expect(s.present, 2);
      expect(s.rejected, 1);
      expect(s.absent, 1); // Ali never submitted
      expect(s.rate, closeTo(0.5, 0.0001));
    });

    test('attendance statistics and streak (newest first)', () {
      final stats = attendanceStats([
        record('s3', 'u', 'present'),
        record('s2', 'u', 'present'),
        record('s1', 'u', 'absent'),
      ]);
      expect(stats.present, 2);
      expect(stats.total, 3);
      expect(stats.streak, 2);
    });

    test('class report percentage only counts finished sessions', () {
      final now = DateTime(2026, 12, 12, 10);
      SessionInfo ses(String id, DateTime expiry) => SessionInfo(
            id: id,
            classID: 'c1',
            mode: 'punch_in',
            latitude: 0,
            longitude: 0,
            radius: 50,
            startTime: expiry.subtract(const Duration(minutes: 2)),
            expiryTime: expiry,
          );
      final rows = buildReport(
        [student('1', 'Ahmed')],
        [
          ses('a', now.subtract(const Duration(hours: 1))),
          ses('b', now.subtract(const Duration(hours: 2))),
          ses('live', now.add(const Duration(minutes: 1))),
        ],
        [record('a', '1', 'present'), record('b', '1', 'rejected')],
        now,
      );
      expect(rows.single.present, 1);
      expect(rows.single.rejected, 1);
      expect(rows.single.percent, 50);
    });
  });
}
