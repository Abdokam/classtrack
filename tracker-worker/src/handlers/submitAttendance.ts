import type { Env } from '../types';
import { HttpError, readJson, json } from '../lib/http';
import { requireAuthRole } from '../lib/authz';
import { batchGet, beginTransaction, commitWrites, getDocument, rollback } from '../lib/firestore';
import { asObject, asString, asNumber, distanceMeters } from '../lib/utils';

// 2000m allows browser/Wi-Fi positioning (laptops/phones on web can be 50-300m+) while still rejecting clearly broken fixes.
// The client enforces a tighter limit on native mobile (150m).
const MAX_GPS_ACCURACY_METERS = 2000;
const MAX_GPS_FIX_AGE_MS = 15_000;
const MAX_GPS_FUTURE_SKEW_MS = 2_000;

const reject = (message: string, reason: string, extra: Record<string, unknown> = {}) => ({
  accepted: false,
  status: 'rejected',
  reason,
  message,
  ...extra,
});

export async function handleSubmitAttendance(request: Request, env: Env): Promise<Response> {
  const user = await requireAuthRole(request, env, 'student');
  const body = asObject(await readJson<unknown>(request));

  const sessionID = asString(body.sessionID);
  const latitude = asNumber(body.latitude);
  const longitude = asNumber(body.longitude);
  const accuracy = asNumber(body.accuracy);
  const fixTimestamp = asString(body.fixTimestamp);
  const answers = body.answers;
  const mocked = body.mocked === true;

  if (!sessionID) throw new HttpError(400, 'invalid-argument', 'sessionID is required');

  // Transaction prevents TOCTOU: session/enrollment/record (and quiz key) are read inside tx.
  const tx = await beginTransaction(env);
  let txClosed = false;
  const safeRollback = async () => {
    if (txClosed) return;
    txClosed = true;
    try {
      await rollback(env, tx);
    } catch {
      /* ignore */
    }
  };

  try {
    const sessionPath = `attendance_sessions/${sessionID}`;
    const recordPath = `attendance_records/${sessionID}_${user.uid}`;

    // Read session + attendance record inside the same transaction.
    const firstRead = await batchGet(env, [sessionPath, recordPath], tx);
    const session = firstRead.get(sessionPath) ?? null;
    if (!session) {
      await safeRollback();
      throw new HttpError(404, 'not-found', 'Session not found');
    }

    const status = asString(session.status);
    const expiryTime = asString(session.expiryTime);
    const classID = asString(session.classID);
    const className = asString(session.className) ?? '';
    const teacherID = asString(session.teacherID);
    const mode = asString(session.mode);
    const sessionLat = asNumber(session.latitude);
    const sessionLng = asNumber(session.longitude);
    const sessionRadius = asNumber(session.radius);

    // Validate session data before calculating distance or accepting attendance.
    const modeValid = mode === 'punch_in' || mode === 'quiz';
    const coordsValid =
      sessionLat !== null &&
      sessionLng !== null &&
      sessionLat >= -90 &&
      sessionLat <= 90 &&
      sessionLng >= -180 &&
      sessionLng <= 180;
    // Must match startSession.ts / Flutter start-session UI range (10..300m).
    const radiusValid =
      sessionRadius !== null &&
      Number.isFinite(sessionRadius) &&
      sessionRadius >= 10 &&
      sessionRadius <= 300;

    if (
      !classID ||
      !teacherID ||
      !modeValid ||
      !coordsValid ||
      !radiusValid ||
      !expiryTime ||
      sessionLat === null ||
      sessionLng === null ||
      sessionRadius === null ||
      mode === null
    ) {
      await safeRollback();
      throw new HttpError(500, 'internal', 'Session data is invalid.');
    }

    // 1) Is the session active? (decision based on tx-read session)
    const expiryMs = Date.parse(expiryTime);
    if (status !== 'active' || !Number.isFinite(expiryMs) || Date.now() >= expiryMs) {
      await safeRollback();
      return json(reject('The session has expired', 'expired'));
    }

    // 2) Is the student enrolled? (read inside same transaction)
    const enrollmentPath = `enrollments/${classID}_${user.uid}`;
    const secondRead = await batchGet(env, [enrollmentPath], tx);
    const enrollment = secondRead.get(enrollmentPath) ?? null;
    if (!enrollment) {
      await safeRollback();
      return json(reject('You are not enrolled in this class', 'not_enrolled'));
    }
    const studentName = asString(enrollment.studentName) ?? '';

    // 3) Is GPS available and valid?
    // GPS accuracy is client-reported; the worker validates it but cannot independently prove it.
    if (
      latitude === null ||
      longitude === null ||
      latitude < -90 ||
      latitude > 90 ||
      longitude < -180 ||
      longitude > 180
    ) {
      await safeRollback();
      return json(reject('GPS location is not available', 'no_location'));
    }
    if (accuracy === null || !Number.isFinite(accuracy) || accuracy <= 0) {
      await safeRollback();
      return json(reject('GPS accuracy is missing or invalid. Please refresh your location and try again', 'poor_location'));
    }
    if (accuracy > MAX_GPS_ACCURACY_METERS) {
      await safeRollback();
      return json(reject(`GPS accuracy is too low (±${Math.round(accuracy)} m). Move to an open area and try again`, 'poor_location'));
    }

    // Enforce GPS fix freshness on the trusted endpoint as well as in the client.
    if (mode === 'punch_in') {
      const fixTimeMs = fixTimestamp ? Date.parse(fixTimestamp) : Number.NaN;
      const fixAgeMs = Date.now() - fixTimeMs;
      if (
        !Number.isFinite(fixTimeMs) ||
        fixAgeMs > MAX_GPS_FIX_AGE_MS ||
        fixAgeMs < -MAX_GPS_FUTURE_SKEW_MS
      ) {
        await safeRollback();
        return json(reject(
          'GPS reading is old or its timestamp is invalid. Refresh your location and try again',
          'stale_location',
        ));
      }
    }

    // Quiz grading (answers key is only readable by the server; read inside same transaction)
    let score: number | null = null;
    if (mode === 'quiz') {
      if (!Array.isArray(answers) || answers.length !== 5 || answers.some((a) => !Number.isInteger(a))) {
        await safeRollback();
        return json(reject('Answer all 5 questions before submitting', 'incomplete'));
      }
      const keyPath = `session_keys/${sessionID}`;
      const keyRead = await batchGet(env, [keyPath], tx);
      const keyDoc = keyRead.get(keyPath) ?? null;
      const keyAnswers = keyDoc?.answers;
      if (!Array.isArray(keyAnswers) || keyAnswers.length !== 5) {
        await safeRollback();
        throw new HttpError(500, 'internal', 'Quiz answer key is invalid.');
      }
      score = (answers as number[]).reduce((n, a, i) => n + (a === keyAnswers[i] ? 1 : 0), 0);
    }

    // 4) Within radius? (session data already validated above)
    const distance = distanceMeters(latitude, longitude, sessionLat as number, sessionLng as number);
    const inRange = !mocked && distance <= (sessionRadius as number);
    const recordStatus = inRange ? 'present' : 'rejected';

    // 5) One record per student per session (doc id is deterministic; record read is tx-based)
    const existing = firstRead.get(recordPath) ?? null;
    if (existing && existing.status === 'present') {
      await safeRollback();
      return json(reject('You have already attended this session', 'already_recorded'));
    }

    const fields: Record<string, any> = {
      sessionID: { stringValue: sessionID },
      classID: { stringValue: classID },
      className: { stringValue: className },
      teacherID: { stringValue: teacherID as string },
      studentID: { stringValue: user.uid },
      studentName: { stringValue: studentName },
      mode: { stringValue: mode as string },
      // timestamp set via server transform in same commit
      latitude: { doubleValue: latitude as number },
      longitude: { doubleValue: longitude as number },
      distance: { integerValue: String(Math.round(distance)) },
      locationVerified: { booleanValue: inRange },
      mocked: { booleanValue: mocked },
      quizSubmitted: { booleanValue: mode === 'quiz' },
      status: { stringValue: recordStatus },
    };
    if (mode === 'quiz' && score !== null) {
      fields.quizScore = { integerValue: String(score) };
    }

    // All reads/checks completed; commit atomically in the same transaction.
    await commitWrites(
      env,
      [
        {
          update: { name: recordPath, fields },
          updateTransforms: [{ fieldPath: 'timestamp', setToServerValue: 'REQUEST_TIME' }],
        },
      ],
      tx,
    );
    txClosed = true; // transaction consumed by commit

    return json({
      accepted: inRange,
      status: recordStatus,
      reason: mocked ? 'mock_location' : inRange ? 'accepted' : 'outside_area',
      distance: Math.round(distance),
      score,
      message: mocked
        ? 'Mock location detected. Turn off fake GPS apps and try again'
        : inRange
          ? 'Attendance recorded successfully'
          : `You are ${Math.round(distance)} m away. Allowed radius is ${sessionRadius} m`,
    });
  } catch (err) {
    if (!txClosed) {
      try {
        await rollback(env, tx);
      } catch {
        /* ignore */
      }
      txClosed = true;
    }
    if (err instanceof HttpError && err.code === 'aborted') {
      // Race: check if a present record was written.
      const after = await getDocument(env, `attendance_records/${sessionID}_${user.uid}`);
      if (after && after.status === 'present') {
        return json(reject('You have already attended this session', 'already_recorded'));
      }
      // Otherwise allow client to retry.
      throw new HttpError(409, 'aborted', 'Attendance submission conflicted. Please try again.');
    }
    throw err;
  }
}
