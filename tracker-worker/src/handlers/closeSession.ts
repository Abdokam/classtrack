import type { Env } from '../types';
import { HttpError, readJson, json } from '../lib/http';
import { requireAuthRole } from '../lib/authz';
import { commitWrites, getDocument, runQuery } from '../lib/firestore';
import { asObject, asString } from '../lib/utils';

export async function handleCloseSession(request: Request, env: Env): Promise<Response> {
  const user = await requireAuthRole(request, env, 'teacher');
  const body = asObject(await readJson<unknown>(request));
  const sessionID = asString(body.sessionID);
  if (!sessionID) throw new HttpError(400, 'invalid-argument', 'sessionID is required');

  const sessionPath = `attendance_sessions/${sessionID}`;
  console.log('closeSession.begin', {
    projectId: env.FIREBASE_PROJECT_ID,
    sessionID,
    sessionPath,
  });
  const session = await getDocument(env, sessionPath);
  if (!session || session.teacherID !== user.uid) {
    throw new HttpError(403, 'permission-denied', 'Not your session');
  }

  const expiryTime = asString(session.expiryTime);
  const classID = asString(session.classID);
  const className = asString(session.className) ?? '';
  const mode = asString(session.mode);
  const teacherID = asString(session.teacherID);
  if (!expiryTime || !classID || !mode || !teacherID) {
    throw new HttpError(500, 'internal', 'Session data is invalid.');
  }

  const expiryMs = Date.parse(expiryTime);
  if (!Number.isFinite(expiryMs)) {
    throw new HttpError(500, 'internal', 'Session data is invalid.');
  }
  // Manual close by the owning teacher is allowed (auto-close also works after expiry).

  // Idempotent + repair-safe: ensure session is closed and all missing absences exist.
  for (let attempt = 0; attempt < 3; attempt++) {
    const [freshSession, enrollments, records] = await Promise.all([
      getDocument(env, sessionPath),
      runQuery(env, 'enrollments', [{ field: 'classID', op: 'EQUAL', value: classID }]),
      runQuery(env, 'attendance_records', [{ field: 'sessionID', op: 'EQUAL', value: sessionID }]),
    ]);

    if (!freshSession || freshSession.teacherID !== user.uid) {
      throw new HttpError(403, 'permission-denied', 'Not your session');
    }
    const freshExpiry = asString(freshSession.expiryTime);
    const freshExpiryMs = freshExpiry ? Date.parse(freshExpiry) : NaN;
    if (!Number.isFinite(freshExpiryMs)) {
      throw new HttpError(500, 'internal', 'Session data is invalid.');
    }

    const have = new Set(records.map((r) => asString(r.studentID)).filter(Boolean) as string[]);
    const writes: any[] = [];

    for (const e of enrollments) {
      const studentID = asString(e.studentID);
      if (!studentID || have.has(studentID)) continue;
      const studentName = asString(e.studentName) ?? '';
      const recordPath = `attendance_records/${sessionID}_${studentID}`;
      writes.push({
        update: {
          name: recordPath,
          fields: {
            sessionID: { stringValue: sessionID },
            classID: { stringValue: classID },
            className: { stringValue: className },
            teacherID: { stringValue: teacherID },
            studentID: { stringValue: studentID },
            studentName: { stringValue: studentName },
            mode: { stringValue: mode },
            distance: { nullValue: null },
            locationVerified: { booleanValue: false },
            quizSubmitted: { booleanValue: false },
            status: { stringValue: 'absent' },
          },
        },
        currentDocument: { exists: false },
        updateTransforms: [{ fieldPath: 'timestamp', setToServerValue: 'REQUEST_TIME' }],
      });
    }

    if (freshSession.status !== 'closed') {
      writes.push({
        update: {
          name: sessionPath,
          fields: { status: { stringValue: 'closed' } },
        },
        updateMask: { fieldPaths: ['status'] },
        currentDocument: { exists: true },
      });
    }

    if (writes.length === 0) {
      return json({ closed: true });
    }

    try {
      await commitWrites(env, writes);
      console.log('closeSession.commit.ok', {
        projectId: env.FIREBASE_PROJECT_ID,
        sessionID,
        sessionPath,
        writes: writes.length,
      });
      return json({ closed: true });
    } catch (err) {
      if (err instanceof HttpError && err.code === 'aborted') {
        // Conflict (e.g. a student submitted at the same time). Retry with fresh reads.
        continue;
      }
      throw err;
    }
  }

  // Final best-effort check.
  const finalSession = await getDocument(env, sessionPath);
  if (finalSession?.status === 'closed') return json({ closed: true });
  throw new HttpError(409, 'aborted', 'Could not close session due to concurrent updates. Please try again.');
}
