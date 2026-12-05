// ClassTrack backend: ALL validation happens here (session time, enrollment, GPS, radius, duplicates).
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();
const { Timestamp, FieldValue } = admin.firestore;

const SESSION_MS = 2 * 60 * 1000; // exactly 2 minutes

function requireAuth(req) {
  if (!req.auth) throw new HttpsError("unauthenticated", "Please log in first");
  return req.auth.uid;
}

// Haversine distance in meters
function distanceMeters(lat1, lon1, lat2, lon2) {
  const R = 6371000;
  const rad = (d) => (d * Math.PI) / 180;
  const dLat = rad(lat2 - lat1);
  const dLon = rad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(a));
}

const reject = (message) => ({ accepted: false, status: "rejected", message });

// ---------------------------------------------------------------- startSession
exports.startSession = onCall(async (req) => {
  const uid = requireAuth(req);
  const { classID, mode, latitude, longitude, radius, questions } = req.data || {};

  if (!["punch_in", "quiz"].includes(mode)) throw new HttpsError("invalid-argument", "Invalid mode");
  if (typeof latitude !== "number" || typeof longitude !== "number")
    throw new HttpsError("invalid-argument", "Teacher location is required");
  if (typeof radius !== "number" || radius <= 0)
    throw new HttpsError("invalid-argument", "Radius must be greater than 0");

  const cls = await db.collection("classes").doc(String(classID)).get();
  if (!cls.exists || cls.data().teacherID !== uid)
    throw new HttpsError("permission-denied", "This is not your class");

  const now = Date.now();
  const ref = db.collection("attendance_sessions").doc();
  const batch = db.batch();
  batch.set(ref, {
    classID,
    className: cls.data().name,
    teacherID: uid,
    mode,
    latitude,
    longitude,
    radius,
    startTime: Timestamp.fromMillis(now),
    expiryTime: Timestamp.fromMillis(now + SESSION_MS),
    status: "active",
  });

  if (mode === "quiz") {
    const ok =
      Array.isArray(questions) &&
      questions.length === 5 &&
      questions.every(
        (q) =>
          q.text &&
          Array.isArray(q.options) &&
          q.options.length === 4 &&
          Number.isInteger(q.correctIndex) &&
          q.correctIndex >= 0 &&
          q.correctIndex < 4
      );
    if (!ok) throw new HttpsError("invalid-argument", "A quiz needs exactly 5 valid questions");
    questions.forEach((q, i) =>
      batch.set(ref.collection("questions").doc(String(i)), { index: i, text: q.text, options: q.options })
    );
    batch.set(db.collection("session_keys").doc(ref.id), { answers: questions.map((q) => q.correctIndex) });
  }

  await batch.commit();
  return { sessionID: ref.id };
});

// ------------------------------------------------------------ submitAttendance
exports.submitAttendance = onCall(async (req) => {
  const uid = requireAuth(req);
  const { sessionID, latitude, longitude, answers, mocked } = req.data || {};
  if (!sessionID) throw new HttpsError("invalid-argument", "sessionID is required");

  const sRef = db.collection("attendance_sessions").doc(String(sessionID));
  const sSnap = await sRef.get();
  if (!sSnap.exists) throw new HttpsError("not-found", "Session not found");
  const s = sSnap.data();

  // 1) Is the session active?
  if (s.status !== "active" || Date.now() >= s.expiryTime.toMillis())
    return reject("The session has expired");

  // 2) Is the student enrolled?
  const enr = await db.collection("enrollments").doc(`${s.classID}_${uid}`).get();
  if (!enr.exists) return reject("You are not enrolled in this class");

  // 3) Is GPS available?
  if (typeof latitude !== "number" || typeof longitude !== "number")
    return reject("GPS location is not available");

  // Quiz grading (answers key is only readable by the server)
  let score = null;
  if (s.mode === "quiz") {
    if (!Array.isArray(answers) || answers.length !== 5 || answers.some((a) => !Number.isInteger(a)))
      return reject("Answer all 5 questions before submitting");
    const key = (await db.collection("session_keys").doc(sessionID).get()).data().answers;
    score = answers.reduce((n, a, i) => n + (a === key[i] ? 1 : 0), 0);
  }

  // 4) Within radius?
  const distance = distanceMeters(latitude, longitude, s.latitude, s.longitude);
  const isMocked = mocked === true; // basic mock-location (fake GPS) detection
  const inRange = !isMocked && distance <= s.radius;
  const status = inRange ? "present" : "rejected";

  // 5) One record per student per session (doc id is deterministic)
  const rRef = db.collection("attendance_records").doc(`${sessionID}_${uid}`);
  const alreadyPresent = await db.runTransaction(async (tx) => {
    const cur = await tx.get(rRef);
    if (cur.exists && cur.data().status === "present") return true;
    tx.set(rRef, {
      sessionID,
      classID: s.classID,
      className: s.className || "",
      teacherID: s.teacherID,
      studentID: uid,
      studentName: enr.data().studentName || "",
      mode: s.mode,
      timestamp: FieldValue.serverTimestamp(),
      latitude,
      longitude,
      distance: Math.round(distance),
      locationVerified: inRange,
      mocked: isMocked,
      quizSubmitted: s.mode === "quiz",
      ...(s.mode === "quiz" ? { quizScore: score } : {}),
      status,
    });
    return false;
  });
  if (alreadyPresent) return reject("You have already attended this session");

  return {
    accepted: inRange,
    status,
    distance: Math.round(distance),
    score,
    message: isMocked
      ? "Mock location detected. Turn off fake GPS apps and try again"
      : inRange
      ? "Attendance recorded successfully"
      : `You are ${Math.round(distance)} m away. Allowed radius is ${s.radius} m`,
  };
});

// ---------------------------------------------------------------- closeSession
// Called after expiry: marks every enrolled student without a record as "absent".
exports.closeSession = onCall(async (req) => {
  const uid = requireAuth(req);
  const { sessionID } = req.data || {};
  const sRef = db.collection("attendance_sessions").doc(String(sessionID));
  const sSnap = await sRef.get();
  if (!sSnap.exists || sSnap.data().teacherID !== uid)
    throw new HttpsError("permission-denied", "Not your session");
  const s = sSnap.data();
  if (s.status === "closed") return { closed: true };
  if (Date.now() < s.expiryTime.toMillis())
    throw new HttpsError("failed-precondition", "Session is still running");

  const enrolls = await db.collection("enrollments").where("classID", "==", s.classID).get();
  const records = await db.collection("attendance_records").where("sessionID", "==", sessionID).get();
  const have = new Set(records.docs.map((d) => d.data().studentID));

  const batch = db.batch();
  enrolls.docs.forEach((e) => {
    const st = e.data();
    if (have.has(st.studentID)) return;
    batch.set(db.collection("attendance_records").doc(`${sessionID}_${st.studentID}`), {
      sessionID,
      classID: s.classID,
      className: s.className || "",
      teacherID: uid,
      studentID: st.studentID,
      studentName: st.studentName || "",
      mode: s.mode,
      timestamp: FieldValue.serverTimestamp(),
      distance: null,
      locationVerified: false,
      quizSubmitted: false,
      status: "absent",
    });
  });
  batch.update(sRef, { status: "closed" });
  await batch.commit();
  return { closed: true };
});
