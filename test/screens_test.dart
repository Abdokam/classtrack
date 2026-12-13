import 'package:classtrack/models/models.dart';
import 'package:classtrack/screens/auth_screen.dart';
import 'package:classtrack/screens/profile_screen.dart';
import 'package:classtrack/screens/student/punch_in_screen.dart';
import 'package:classtrack/screens/student/quiz_screen.dart';
import 'package:classtrack/screens/student/student_home.dart';
import 'package:classtrack/screens/student/student_result.dart';
import 'package:classtrack/viewmodels/auth_view_model.dart';
import 'package:classtrack/viewmodels/student_view_models.dart';
import 'package:classtrack/widgets/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Widget wrap(Widget child) => MaterialApp(theme: buildTheme(Brightness.light), home: child);

void main() {
  testWidgets('PUNCH IN screen shows "Outside allowed area" when the backend rejects the attempt', (tester) async {
    final att = FakeAttendanceRepository()
      ..nextResult = const AttendanceResult(
          accepted: false, reason: 'outside_area', message: 'You are 183 m away. Allowed radius is 50 m', distance: 183);
    final session = sampleSession();
    final vm = PunchInViewModel(att, FakeLocationRepository(), session);

    await tester.pumpWidget(wrap(PunchInScreen(session: session, vm: vm)));
    await tester.pump(); // the first position arrives
    await tester.tap(find.text('PUNCH IN'));
    await tester.pump(); // submit starts
    await tester.pump(const Duration(milliseconds: 100)); // answer arrives

    expect(find.text('Outside allowed area'), findsOneWidget);
    expect(att.submitCalls, 1);
  });

  testWidgets('PUNCH IN screen shows the distance to the teacher before tapping', (tester) async {
    final session = sampleSession();
    final vm = PunchInViewModel(FakeAttendanceRepository(), FakeLocationRepository(), session);

    await tester.pumpWidget(wrap(PunchInScreen(session: session, vm: vm)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Distance to teacher:'), findsOneWidget);
  });

  testWidgets('quiz cannot be submitted until all 5 questions are answered', (tester) async {
    final session = sampleSession(mode: 'quiz');
    final vm = QuizViewModel(FakeAttendanceRepository(), FakeSessionRepository()..questions = fiveQuestions(),
        FakeLocationRepository(), session);

    await tester.pumpWidget(wrap(QuizScreen(session: session, vm: vm)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100)); // questions loaded

    vm.goTo(4); // jump to the last question without answering anything
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Answer all questions'), findsOneWidget);
    expect(tester.widget<GradientButton>(find.byType(GradientButton)).onPressed, isNull);

    for (var i = 0; i < 5; i++) {
      vm.goTo(i);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Q${i}A'));
      await tester.pump(const Duration(milliseconds: 300));
    }
    vm.goTo(4);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('SUBMIT'), findsOneWidget);
    expect(tester.widget<GradientButton>(find.byType(GradientButton)).onPressed, isNotNull);
  });

  testWidgets('login screen validates the form and offers "Forgot password?"', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(wrap(AuthScreen(vm: AuthViewModel(FakeAuthRepository()))));
    await tester.pump(const Duration(milliseconds: 900)); // entrance animations

    expect(find.text('Forgot password?'), findsOneWidget);
    await tester.tap(find.text('LOGIN'));
    await tester.pump();
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('At least 6 characters'), findsOneWidget);
  });

  testWidgets('student home shows the "Session Active" banner when a session is running', (tester) async {
    final classes = FakeClassRepository()
      ..user = const AppUser(uid: 'u1', name: 'Ahmed Ali', email: 'a@b.com', role: 'student', studentID: '20260042')
      ..enrollments = [
        const Enrollment(id: 'c1_u1', classID: 'c1', className: 'Mobile Programming', studentID: 'u1', studentName: 'Ahmed Ali'),
      ];
    final sessions = FakeSessionRepository()..sessions = [sampleSession()];
    final vm = StudentHomeViewModel(classes, sessions, FakeAttendanceRepository());

    await tester.pumpWidget(wrap(StudentHome(vm: vm)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Session Active'), findsOneWidget);
    expect(find.text('Tap to punch in'), findsOneWidget);
  });

  testWidgets('student home shows the empty state when no session is active', (tester) async {
    final classes = FakeClassRepository()
      ..user = const AppUser(uid: 'u1', name: 'Ahmed Ali', email: 'a@b.com', role: 'student')
      ..enrollments = [
        const Enrollment(id: 'c1_u1', classID: 'c1', className: 'Mobile Programming', studentID: 'u1', studentName: 'Ahmed Ali'),
      ];
    final vm = StudentHomeViewModel(classes, FakeSessionRepository(), FakeAttendanceRepository());

    await tester.pumpWidget(wrap(StudentHome(vm: vm)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('No active sessions'), findsOneWidget);
  });

  testWidgets('profile screen shows the user name and student ID', (tester) async {
    final classes = FakeClassRepository()
      ..user = const AppUser(uid: 'u1', name: 'Ahmed Ali', email: 'ahmed@nct.edu', role: 'student', studentID: '20260042');
    final vm = ProfileViewModel(classes, FakeSessionRepository(), FakeAttendanceRepository(), FakeAuthRepository());

    await tester.pumpWidget(wrap(ProfileScreen(vm: vm)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Ahmed Ali'), findsWidgets);
    expect(find.text('20260042'), findsOneWidget);
    expect(find.text('Student'), findsOneWidget);
  });

  testWidgets('result card shows the right title for an accepted attempt', (tester) async {
    await tester.pumpWidget(wrap(const Scaffold(
      body: ResultCard(
        result: AttendanceResult(accepted: true, reason: 'accepted', message: 'Attendance recorded successfully', distance: 23),
      ),
    )));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('You are present'), findsOneWidget);
    expect(find.text('23 m away'), findsOneWidget);
  });
}
