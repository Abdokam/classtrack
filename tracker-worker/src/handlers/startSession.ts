import type { Env } from '../types';
import { readJson, json } from '../lib/http';
import { requireAuthRole } from '../lib/authz';
import { commitWrites, getDocument } from '../lib/firestore';
import { asObject, asString, asNumber, assert } from '../lib/utils';

const SESSION_MS = 2 * 60 * 1000;

function randomId(len = 20): string {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  const bytes = crypto.getRandomValues(new Uint8Array(len));
  let out = '';
  for (let i = 0; i < len; i++) out += chars[bytes[i] % chars.length];
  return out;
}

export async function handleStartSession(request: Request, env: Env): Promise<Response> {
  const user = await requireAuthRole(request, env, 'teacher');
  const body = asObject(await readJson<unknown>(request));

  const classID = asString(body.classID);
  const mode = asString(body.mode);
  const latitude = asNumber(body.latitude);
  const longitude = asNumber(body.longitude);
  const radius = asNumber(body.radius);
  const questions = body.questions;

  assert(classID, 400, 'invalid-argument', 'classID is required');
  assert(mode === 'punch_in' || mode === 'quiz', 400, 'invalid-argument', 'Invalid mode');
  assert(
    latitude !== null && longitude !== null && latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180,
    400,
    'invalid-argument',
    'Teacher location is invalid',
  );
  // Must match the Flutter start-session UI range (slider min 10, max 300).
  assert(
    radius !== null && Number.isFinite(radius) && radius >= 10 && radius <= 300,
    400,
    'invalid-argument',
    'Radius must be between 10 and 300 meters',
  );

  const cls = await getDocument(env, `classes/${classID}`);
  assert(cls, 404, 'not-found', 'Class not found');
  assert(cls.teacherID === user.uid, 403, 'permission-denied', 'This is not your class');

  const now = Date.now();
  const sessionID = randomId();
  const sessionPath = `attendance_sessions/${sessionID}`;

  const writes: any[] = [];

  // Session doc. Store start/expiry as timestampValue by using ISO strings through our encoder?
  // Our encoder maps Date to timestampValue; strings to stringValue. We want timestampValue.
  writes.push({
    update: {
      name: sessionPath,
      fields: {
        classID: { stringValue: classID },
        className: { stringValue: typeof cls.name === 'string' ? cls.name : '' },
        teacherID: { stringValue: user.uid },
        mode: { stringValue: mode },
        latitude: { doubleValue: latitude },
        longitude: { doubleValue: longitude },
        radius: Number.isInteger(radius) ? { integerValue: String(radius) } : { doubleValue: radius },
        startTime: { timestampValue: new Date(now).toISOString() },
        expiryTime: { timestampValue: new Date(now + SESSION_MS).toISOString() },
        status: { stringValue: 'active' },
      },
    },
    currentDocument: { exists: false },
  });

  if (mode === 'quiz') {
    const ok = Array.isArray(questions) &&
      questions.length === 5 &&
      questions.every((q: any) =>
        q &&
        typeof q.text === 'string' &&
        q.text.trim().length > 0 &&
        Array.isArray(q.options) &&
        q.options.length === 4 &&
        q.options.every((o: any) => typeof o === 'string') &&
        Number.isInteger(q.correctIndex) &&
        q.correctIndex >= 0 &&
        q.correctIndex < 4
      );
    assert(ok, 400, 'invalid-argument', 'A quiz needs exactly 5 valid questions');

    const qs = questions as Array<{ text: string; options: string[]; correctIndex: number }>;
    qs.forEach((q, i) => {
      writes.push({
        update: {
          name: `${sessionPath}/questions/${i}`,
          fields: {
            index: { integerValue: String(i) },
            text: { stringValue: q.text },
            options: { arrayValue: { values: q.options.map((o) => ({ stringValue: o })) } },
          },
        },
        currentDocument: { exists: false },
      });
    });

    writes.push({
      update: {
        name: `session_keys/${sessionID}`,
        fields: {
          answers: { arrayValue: { values: qs.map((q) => ({ integerValue: String(q.correctIndex) })) } },
        },
      },
      currentDocument: { exists: false },
    });
  }

  // No transaction needed; doc IDs are random and we have precondition exists:false.
  console.log('startSession.commit.begin', {
    projectId: env.FIREBASE_PROJECT_ID,
    classID,
    sessionID,
    sessionPath,
    mode,
  });
  await commitWrites(env, writes);
  console.log('startSession.commit.ok', {
    projectId: env.FIREBASE_PROJECT_ID,
    sessionID,
    sessionPath,
  });
  return json({ sessionID });
}
