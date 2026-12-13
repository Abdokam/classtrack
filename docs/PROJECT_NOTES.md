# ClassTrack v71 - technical notes (facts about the code)

These notes describe what the code does. They are a reference for the report, **not** the report itself:
the screenshots, the measurements and the analysis must come from your own device and be written in your own words.

## 1. Architecture (MVVM + Repository)

```
View (screens/widgets)  ->  ViewModel (ChangeNotifier)  ->  Repository (interface)  ->  Firebase / GPS / Cloud AI
        ^                         |                                 ^
        +---- ListenableBuilder --+                       fakes in /test replace the repositories
```

| Layer | Folder | Rule |
|---|---|---|
| View | `lib/screens`, `lib/widgets` | no Firestore, no location code (checked with `grep`) |
| ViewModel | `lib/viewmodels` | receives repositories **through the constructor** |
| Repository contracts | `lib/repositories/interfaces.dart` | Auth, Class, Session, Attendance, Location, Ai |
| Repository implementation | `lib/repositories/firebase_repositories.dart` | the only file that imports Firebase / Geolocator |
| Pure logic | `lib/core` | radius, expiry, decision order, score, report - unit-tested |
| Models | `lib/models/models.dart` | plain Dart classes |

Main ViewModels: `AuthViewModel`, `TeacherHomeViewModel`, `ClassViewModel`, `StartSessionViewModel`,
`DashboardViewModel`, `ReportViewModel`, `StudentHomeViewModel`, `PunchInViewModel`, `QuizViewModel`,
`HistoryViewModel`, `ProfileViewModel`.

## 2. Firestore collections
`users`, `classes`, `class_codes` (unique class IDs), `enrollments`, `attendance_sessions` (+ `questions`
subcollection, **without** answers), `session_keys` (answers, server only), `attendance_records`, `ai_usage` (server only).

## 3. Animations (P5)
| Type | Where | Widget / class |
|---|---|---|
| Implicit | PUNCH IN button turns navy -> green (accepted) / red (rejected) | `AnimatedContainer` (`_PunchButton`) |
| Implicit | "Session Active" banner vs "No active sessions" | `AnimatedSwitcher` (`_SessionsState`) |
| Implicit | distance chip fades in | `AnimatedOpacity` (`PunchInScreen`) |
| Implicit | quiz option cards, mode tiles, progress dots | `AnimatedContainer`, `AnimatedScale` |
| Explicit | countdown ring 120 s -> 0 s | `AnimationController` + `Tween<double>` (`CountdownRing`) |
| Explicit | shake when a punch-in is rejected | `AnimationController` + `Tween<double>` (`ShakeWidget`) |

Both controllers use `SingleTickerProviderStateMixin` (vsync) and are disposed in `dispose()`.
The ring is wrapped in a `RepaintBoundary` so only the ring repaints each frame.

## 4. AI feature (P6) - Cloud AI quiz drafts
Teacher types a lecture title -> `generateQuiz` Cloud Function -> language model -> 5 questions -> shown in the
**editable** quiz form. Nothing is saved until the teacher starts the session.
- The API key is a Firebase secret (`GEMINI_API_KEY`), never in the app or the repository.
- The function checks: signed-in, role = teacher, title length, 5-second cooldown per teacher, strict JSON validation.
- The app measures latency for every run (`aiLatenciesMs`; the screen shows last run, number of runs and average).
- Offline: the call fails with "No internet connection"; the teacher can still type the questions or use "Use samples".

## 5. Tests (P7)
Run: `flutter test` and `flutter test --coverage`.
- `test/attendance_rules_test.dart`: radius (incl. boundary), borderline GPS, expiry, one record per student, decision order,
  distance, quiz score, validators, dashboard summary, statistics, class report.
- `test/view_models_test.dart`: ViewModels with **handwritten fake repositories** (`test/fakes.dart`).
- `test/screens_test.dart`: widget tests (PUNCH IN "Outside allowed area", distance before tapping, quiz submit disabled
  until 5 answers, login validation + Forgot password, "Session Active" banner, empty state, profile shows name and ID, result card).

## 6. Security measures in the code (P8)
| Risk | Protection in this project |
|---|---|
| Client-only validation / fake GPS | Cloud Function `submitAttendance` re-checks session, enrolment, duplicate, GPS, radius; the app also sends `isMocked` and the function rejects it |
| Writes to sessions / records from a modified app | `firestore.rules`: clients cannot write `attendance_sessions`, `session_keys`, `attendance_records` |
| Exposed API keys | AI key only in Secret Manager (`defineSecret`); no `.env`; `firebase_options.dart` holds public identifiers only |
| Insecure network traffic | `android:usesCleartextTraffic="false"`; Firebase SDKs use HTTPS only |
| Insecure local storage | no tokens or secrets stored by the app (Firebase Auth keeps its own session); `android:allowBackup="false"` |
| Excess permissions | only INTERNET, ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION (no camera, no storage) |
| Duplicate class IDs / abuse of AI | `class_codes` can be created only once; AI cooldown per teacher |
