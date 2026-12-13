import 'package:classtrack/models/models.dart';
import 'package:classtrack/viewmodels/auth_view_model.dart';
import 'package:classtrack/viewmodels/student_view_models.dart';
import 'package:classtrack/viewmodels/teacher_view_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  group('PunchInViewModel (fake repository)', () {
    test('accepted: status becomes accepted and the distance is kept', () async {
      final att = FakeAttendanceRepository();
      final vm = PunchInViewModel(att, FakeLocationRepository(), sampleSession());
      await vm.punch();
      expect(vm.status, PunchStatus.accepted);
      expect(vm.result!.accepted, isTrue);
      expect(vm.distance, 12);
      expect(att.submitCalls, 1);
    });

    test('rejected: status becomes rejected and the shake counter increases', () async {
      final att = FakeAttendanceRepository()
        ..nextResult = const AttendanceResult(
            accepted: false, reason: 'outside_area', message: 'You are 183 m away', distance: 183);
      final vm = PunchInViewModel(att, FakeLocationRepository(), sampleSession());
      await vm.punch();
      expect(vm.status, PunchStatus.rejected);
      expect(vm.result!.reason, 'outside_area');
      expect(vm.shakeCount, 1);
    });

    test('location failure is shown as a message and nothing is sent to the backend', () async {
      final att = FakeAttendanceRepository();
      final loc = FakeLocationRepository()..error = 'Please turn on the GPS / location service';
      final vm = PunchInViewModel(att, loc, sampleSession());
      await vm.punch();
      expect(vm.error, 'Please turn on the GPS / location service');
      expect(att.submitCalls, 0);
    });

    test('expired session is rejected locally without calling the backend', () async {
      final att = FakeAttendanceRepository();
      final vm = PunchInViewModel(att, FakeLocationRepository(), sampleSession(lasts: const Duration(seconds: -5)));
      await vm.punch();
      expect(vm.result!.reason, 'expired');
      expect(att.submitCalls, 0);
    });

    test('distance to the teacher is computed before punching in', () async {
      final vm = PunchInViewModel(FakeAttendanceRepository(), FakeLocationRepository(), sampleSession());
      await vm.refreshLocation();
      expect(vm.distance, closeTo(0, 0.5)); // same coordinates as the teacher
      expect(vm.insideArea, isTrue);
    });

    test('a fake GPS flag from the device is forwarded to the backend', () async {
      final att = FakeAttendanceRepository();
      final loc = FakeLocationRepository()
        ..fix = const LocationFix(latitude: 30.0444, longitude: 31.2357, accuracy: 5, isMocked: true);
      final vm = PunchInViewModel(att, loc, sampleSession());
      await vm.punch();
      expect(att.lastMocked, isTrue);
    });
  });

  group('QuizViewModel (fake repository)', () {
    QuizViewModel make(FakeAttendanceRepository att) => QuizViewModel(
        att, FakeSessionRepository()..questions = fiveQuestions(), FakeLocationRepository(), sampleSession(mode: 'quiz'));

    test('cannot submit until all 5 questions are answered', () async {
      final att = FakeAttendanceRepository();
      final vm = make(att);
      await vm.load();
      for (var i = 0; i < 4; i++) {
        vm.goTo(i);
        vm.select(0);
      }
      expect(vm.canSubmit, isFalse);
      await vm.submit();
      expect(att.submitCalls, 0);
    });

    test('submits the 5 answers once when complete', () async {
      final att = FakeAttendanceRepository()
        ..nextResult = const AttendanceResult(accepted: true, reason: 'accepted', message: 'ok', score: 4);
      final vm = make(att);
      await vm.load();
      for (var i = 0; i < 5; i++) {
        vm.goTo(i);
        vm.select(i % 4);
      }
      expect(vm.canSubmit, isTrue);
      await vm.submit();
      await vm.submit(); // a second tap must not send again
      expect(att.submitCalls, 1);
      expect(att.lastAnswers, [0, 1, 2, 3, 0]);
      expect(vm.result!.score, 4);
    });
  });

  group('StartSessionViewModel (fake repositories)', () {
    StartSessionViewModel make({FakeSessionRepository? s, FakeAiRepository? ai}) =>
        StartSessionViewModel(s ?? FakeSessionRepository(), FakeLocationRepository(), ai ?? FakeAiRepository());

    List<QuizDraft> five() =>
        List.generate(5, (i) => QuizDraft(text: 'Q$i', options: const ['a', 'b', 'c', 'd'], correctIndex: 0));

    test('AI draft is stored and its latency is measured', () async {
      final vm = make();
      final err = await vm.generate('Design patterns');
      expect(err, isNull);
      expect(vm.generated.length, 5);
      expect(vm.aiLatenciesMs.length, 1);
      expect(vm.lastLatencyMs, greaterThanOrEqualTo(0));
    });

    test('AI failure (offline) returns a readable message and keeps the app usable', () async {
      final ai = FakeAiRepository()..error = 'No internet connection';
      final vm = make(ai: ai);
      expect(await vm.generate('Design patterns'), 'No internet connection');
      expect(vm.generating, isFalse);
    });

    test('a quiz needs 5 complete questions before the session can start', () async {
      final sessions = FakeSessionRepository();
      final vm = make(s: sessions)..setMode('quiz');
      final id = await vm.start('c1', [QuizDraft(text: '', options: const ['a', 'b', 'c', 'd'], correctIndex: 0)]);
      expect(id, isNull);
      expect(sessions.startCalls, 0);
      expect(vm.error, isNotNull);
    });

    test('valid quiz starts a session with the reviewed questions', () async {
      final sessions = FakeSessionRepository();
      final vm = make(s: sessions)..setMode('quiz');
      final id = await vm.start('c1', five());
      expect(id, 'session-1');
      expect(sessions.startedWith!.length, 5);
    });
  });

  group('other ViewModels', () {
    test('TeacherHomeViewModel rejects an invalid class ID without calling the repository', () async {
      final classes = FakeClassRepository();
      final vm = TeacherHomeViewModel(classes, FakeSessionRepository(), FakeAuthRepository());
      expect(await vm.createClass('Mobile', 'Fall', 'ab'), isNotNull);
      expect(classes.createCalls, 0);
      expect(await vm.createClass('Mobile', 'Fall', 'mobile26'), isNull);
      expect(classes.lastCode, 'MOBILE26');
    });

    test('StudentHomeViewModel shows only sessions that are still active', () {
      final vm = StudentHomeViewModel(FakeClassRepository(), FakeSessionRepository(), FakeAttendanceRepository());
      final live = sampleSession();
      final old = sampleSession(lasts: const Duration(seconds: -30));
      expect(vm.activeOnly([live, old], DateTime.now()).length, 1);
    });

    test('joining with a wrong class ID returns an error message', () async {
      final vm = StudentHomeViewModel(FakeClassRepository(), FakeSessionRepository(), FakeAttendanceRepository());
      expect(await vm.join('WRONG'), 'No class found with this code');
      expect(await vm.join('mobile26'), isNull);
      expect(vm.lastJoinedName, 'Mobile Programming');
    });

    test('AuthViewModel: reset link needs a valid email', () async {
      final auth = FakeAuthRepository();
      final vm = AuthViewModel(auth);
      expect(await vm.sendReset('not-an-email'), isNotNull);
      expect(auth.lastResetEmail, isNull);
      expect(await vm.sendReset('student@test.com'), isNull);
      expect(auth.lastResetEmail, 'student@test.com');
    });

    test('AuthViewModel: demo login creates the demo account the first time', () async {
      final auth = FakeAuthRepository();
      final vm = AuthViewModel(auth);
      expect(await vm.demo('teacher'), isNull);
      expect(auth.registerCalls, 1);
      expect(await vm.demo('teacher'), isNull); // second time: plain sign-in
      expect(auth.registerCalls, 1);
    });
  });
}
