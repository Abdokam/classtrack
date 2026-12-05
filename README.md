# ClassTrack — Smart Mobile Attendance and Quiz System
Mobile Programming – Level 2 | Instructor: Dr. Amany | Flutter + Firebase (Auth, Firestore, Cloud Functions)

## Group members
| Name | Student ID | Contribution |
|------|-----------|--------------|
|      |           |              |
|      |           |              |
|      |           |              |
|      |           |              |

## Features
**Required by the assignment**
- Teacher + student login/registration (role chosen at registration, one app).
- Classes with join code; Mode 1 (Punch-In) and Mode 2 (5-question quiz); exactly 2 minutes (server time).
- GPS radius check, one record per student per session, all validation on the backend (Cloud Functions + Firestore rules).
- Live teacher dashboard, session history, quiz scores, per-class report.

**Extra features (beyond the assignment)**
- University branding (NCT logo on login, teacher and student screens; navy + amber palette), light/dark mode, icons, smooth animations (staggered lists, count-up numbers, pulsing live dots, animated countdown ring, elastic result icon).
- One-tap demo login (teacher / student) for presentations.
- Profile page for teacher and student (edit name / student ID, stats, password reset email, logout).
- The teacher chooses the Class ID (join code) himself; uniqueness is enforced by Firestore rules (`class_codes`).
- Student home: attendance rate ring, "in a row" streak, personal attendance history.
- Teacher home: live counters (classes, students, sessions); copy join code in one tap.
- Start screen: radius slider + presets, and "Use samples" to fill a 5-question quiz instantly.
- Live dashboard: attendance-rate bar, filter chips (All / Present / Rejected / Absent / Waiting), quiz leaderboard (top 3), copy results as CSV.
- Class report with averages and per-student percentage bars + CSV export.
- Quiz one question at a time with progress dots and animated answer cards.
- Basic mock-location (fake GPS) detection (bonus item in the brief).
- Sessions that expire are closed automatically and non-participants are marked absent.

## Setup (Windows / Mac)
1. `flutter create . --platforms=android,web` then `flutter pub get`
   (keep this repo's `lib/`, `pubspec.yaml`, `functions/`, `firestore.rules`, `firebase.json`; delete `test/widget_test.dart`).
2. Firebase Console: create a project, enable **Authentication → Email/Password** and **Firestore** (production mode).
3. `npm i -g firebase-tools`, `firebase login`, then
   `dart pub global run flutterfire_cli:flutterfire configure --project=<PROJECT_ID> --platforms=android,web --yes`
   (generates `lib/firebase_options.dart`).
4. Deploy the rules (works on the free Spark plan; needed again whenever `firestore.rules` changes): `firebase use <PROJECT_ID>` then `firebase deploy --only firestore:rules`.
5. Deploy the backend (needs the **Blaze** plan; usage here stays in the free tier. Add a budget alert):
   `cd functions && npm install && cd .. && firebase deploy --only functions`
6. Android: add inside `<manifest>` of `android/app/src/main/AndroidManifest.xml`, before `<application`:
   `<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>` and `ACCESS_COARSE_LOCATION`.
   iOS: add `NSLocationWhenInUseUsageDescription` to `Info.plist`.
7. `flutter run` (real phone for GPS; `flutter run -d chrome` also works with browser location).
   To test teacher + student together use a normal window + an Incognito window, or two devices.

## Architecture
Flutter client → Firebase Auth / Firestore / Cloud Functions. The client never decides attendance.
- `startSession`: checks the teacher owns the class, sets start/expiry with **server time (2 minutes)**, stores quiz questions and the hidden answer key.
- `submitAttendance`: session active → student enrolled → GPS present → distance ≤ radius (Haversine) → one record per student per session. Quiz graded here.
- `closeSession`: after expiry marks every enrolled student without a record as `absent` (triggered automatically when the teacher opens the dashboard or class history).
- Firestore rules block client writes to sessions, session keys and attendance records.
- Section 4 rule: all enrolled students SEE an active session; only in-radius students are recorded.

## Firestore schema
- `users`: name, email, role, studentID
- `classes`: name, teacherID, semester, joinCode (chosen by the teacher)
- `class_codes` (`CODE`): classID, teacherID (guarantees a unique class ID)
- `enrollments` (`classID_studentID`): classID, studentID, studentName, universityID
- `attendance_sessions`: classID, className, teacherID, mode, latitude, longitude, radius, startTime, expiryTime, status (+ `questions` subcollection, without answers)
- `session_keys` (server only): answers
- `attendance_records` (`sessionID_studentID`): sessionID, classID, className, teacherID, studentID, timestamp, latitude, longitude, distance, locationVerified, quizSubmitted, quizScore, status (`present` / `rejected` / `absent`)

## Test checklist (demo)
- Register 1 teacher + 2 students, create class, join with code.
- Mode 1: start session, student near → Present; far location → Rejected; second tap after Present → blocked.
- Mode 2: 5 questions, submit in range → Present with score; out of range → Rejected with score; no submit → Absent.
- After 2 minutes: punch in is refused (expired). Open the dashboard: non-participants become Absent.
- Check the class report and the student history screen.

## Future work (out of scope)
Push notifications, QR attendance, PDF export, mock-location detection, scheduled auto-close.
