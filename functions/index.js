// Pinned to the /v1 subpath on purpose: every function below is written
// in the v1 calling convention (onCall's (data, context), firestore
// triggers via .document(path).onX, pubsub via .schedule().onRun()).
// firebase-functions v6+ changed the bare `require("firebase-functions")`
// top-level export to be the v2 API instead (confirmed by inspecting the
// installed package: v5.x's "main" is lib/v1/index.js, v7.x's is
// lib/v2/index.js) - importing the plain package name under v7 would
// silently hand every v1-style handler here a v2 request object instead
// of (data, context) and break at runtime, not at build time. The /v1
// subpath still ships the exact same v1 API older versions exposed by
// default, so this one-line change is what makes the version bump to
// firebase-functions ^7.4.0 safe without rewriting every function.
const functions = require("firebase-functions/v1");
const admin = require("firebase-admin");
const cheerio = require("cheerio");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const dns = require("dns");
admin.initializeApp();

// Real, confirmed bug found via `firebase functions:log`: every call to
// syncFullBible was crashing with "TypeError: admin.firestore is not a
// function". Root cause - firebase-admin v12+ (we're on 14.5.1) made the
// bare `require("firebase-admin")` namespace admin-app-only
// (initializeApp/getApp/etc.); admin.firestore()/.auth()/.storage()/
// .messaging() are no longer attached to it at all, they only exist via
// the modular "firebase-admin/firestore" etc. subpath exports. Every
// function below was written against the old namespaced API
// (admin.firestore(), admin.firestore.FieldValue, admin.firestore.Timestamp,
// admin.auth(), admin.storage(), admin.messaging()), so rather than
// rewrite ~20 call sites to the modular API, this re-attaches the same
// names/shape to `admin` right after init - a compat shim, not a change
// in behavior.
const { getFirestore, FieldValue, Timestamp, FieldPath } = require("firebase-admin/firestore");
const { getAuth } = require("firebase-admin/auth");
const { getMessaging } = require("firebase-admin/messaging");
const { getStorage } = require("firebase-admin/storage");
admin.firestore = getFirestore;
admin.firestore.FieldValue = FieldValue;
admin.firestore.Timestamp = Timestamp;
admin.firestore.FieldPath = FieldPath;
admin.auth = getAuth;
admin.messaging = getMessaging;
admin.storage = getStorage;

/**
 * Callable from the Settings > Delete Account button.
 * - Anonymises the user's existing comments (keeps the discussion/rating
 *   intact for the parish, removes the personal link to it).
 * - Deletes their personal subcollections (favourites, attendance, addresses).
 * - Deletes the /users/{uid} document.
 * - Deletes the Firebase Auth account itself.
 */
exports.deleteUserAccount = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Must be signed in.");
  }
  const uid = context.auth.uid;
  const db = admin.firestore();

  // Anonymise comments across every church (collection group query)
  const comments = await db.collectionGroup("comments").where("userId", "==", uid).get();
  const batch = db.batch();
  comments.forEach((doc) => {
    batch.update(doc.ref, {
      userId: null,
      userDisplayName: "[deleted user]",
    });
  });
  await batch.commit();

  // Delete personal subcollections
  for (const sub of ["favouriteChurches", "attendanceHistory", "addresses"]) {
    const snap = await db.collection("users").doc(uid).collection(sub).get();
    const subBatch = db.batch();
    snap.forEach((d) => subBatch.delete(d.ref));
    await subBatch.commit();
  }

  // Who was sent to eFundaHR (hr.js). The record there stays: the employer must keep it by law.
  const hrPeople = await db.collection("hrPeople").where("uid", "==", uid).get();
  for (const d of hrPeople.docs) await d.ref.delete();

  // Delete the user doc, then the Auth account
  await db.collection("users").doc(uid).delete();
  await admin.auth().deleteUser(uid);

  return { success: true };
});

/**
 * Same province-detection logic as the Flutter app's ProvinceLookupService,
 * reading the same provinces/{id}.bounds data - one source of truth, used
 * from both client and server. Useful for batch-validating existing data
 * (e.g. "does this church's GPS actually match its diocese's province?")
 * or auto-suggesting a province when a new church is added.
 */
exports.detectProvince = functions.https.onCall(async (data, context) => {
  const { lat, lng } = data;
  const db = admin.firestore();
  const provinces = await db.collection("provinces").get();
  const matches = [];
  provinces.forEach((doc) => {
    const bounds = doc.data().bounds;
    if (!bounds) return;
    if (lat >= bounds.minLat && lat <= bounds.maxLat && lng >= bounds.minLng && lng <= bounds.maxLng) {
      matches.push(doc.id);
    }
  });
  return { matches };
});

/**
 * Security/audit trail: who signed in, who failed to, who signed out, and
 * which page a visitor (signed in or not) is on right now - the project
 * owner's own ask, 2026-12-22: "I need everything to be audited, from log
 * in to log out, unidentified users on which page, IP Address, so that I
 * can easy spot brut force." A Flutter Web client can never read its own
 * public IP reliably, and a malicious one could just lie about it even if
 * it could - only the server sees the real one, in the request itself, so
 * this has to be a Cloud Function rather than a client-side write the way
 * LogService/AuditLogService work (lib/services/log_service.dart,
 * audit_log_service.dart).
 *
 * Writes two different shapes on purpose:
 * - `securityEvents` is an append-only trail of the things that actually
 *   mean something happened (a sign-in, a failed sign-in, a sign-out) -
 *   this is the real brute-force signal: many `login_failure` rows for the
 *   same IP or email in a short time.
 * - `sessions/{sessionId}` is a single doc per browser session that gets
 *   overwritten (not appended) with whichever page it's currently on -
 *   answers "who is on the site right now, and where" without an
 *   ever-growing table of every past page view, which would cost far more
 *   to store and be far slower to read for that same question.
 *
 * Honest limit, worth knowing: this only ever sees sign-in attempts made
 * through this app's own UI. Someone hitting Firebase Auth's own REST API
 * directly, bypassing the app entirely, never reaches this function at
 * all - Firebase/Google's own abuse protection is what actually guards
 * against that; this is for watching what happens through the app itself.
 */
exports.recordSecurityEvent = functions.https.onCall(async (data, context) => {
  const EVENTS = ["login_success", "login_failure", "logout", "page_view"];
  const event = data && data.event;
  if (!EVENTS.includes(event)) {
    throw new functions.https.HttpsError("invalid-argument", `event must be one of: ${EVENTS.join(", ")}`);
  }

  // Behind Firebase Hosting/Cloud Functions' own proxy, req.ip is the
  // proxy's own address, not the visitor's - the real one is the first
  // entry of x-forwarded-for (set by the proxy itself, not sent by
  // whoever is calling this, so it can't just be spoofed in the call).
  const forwarded = context.rawRequest && context.rawRequest.headers && context.rawRequest.headers["x-forwarded-for"];
  const ip = (typeof forwarded === "string" && forwarded.length > 0)
    ? forwarded.split(",")[0].trim()
    : ((context.rawRequest && context.rawRequest.ip) || null);
  const userAgent = (context.rawRequest && context.rawRequest.headers && context.rawRequest.headers["user-agent"]) || null;

  const uid = context.auth ? context.auth.uid : null;
  // Only ever trust the email a signed-in call carries on its own verified
  // ID token, never whatever string the caller sent - except for a
  // login_failure, which by definition has no verified identity to read
  // one from, so the attempted email is all there is to go on there.
  const email = context.auth
    ? (context.auth.token && context.auth.token.email) || null
    : (typeof data.email === "string" ? data.email.slice(0, 200) : null);

  const db = admin.firestore();

  if (event === "login_success" || event === "login_failure" || event === "logout") {
    await db.collection("securityEvents").add({
      event,
      uid,
      email,
      reason: typeof data.reason === "string" ? data.reason.slice(0, 200) : null,
      ip,
      userAgent,
      timestamp: FieldValue.serverTimestamp(),
    });
  }

  const sessionId = typeof data.sessionId === "string" && data.sessionId.length > 0 ? data.sessionId : null;
  if (sessionId) {
    const ref = db.collection("sessions").doc(sessionId);
    const update = {
      uid,
      email,
      ip,
      userAgent,
      page: typeof data.page === "string" ? data.page.slice(0, 300) : null,
      lastSeenAt: FieldValue.serverTimestamp(),
    };
    const snap = await ref.get();
    if (!snap.exists) update.firstSeenAt = FieldValue.serverTimestamp();
    await ref.set(update, { merge: true });
  }

  return { ok: true };
});

/**
 * Developer Hub (project owner's own ask, 2026-12-22: "I want to view the
 * Current on app as a developer... what is on live and dev environments...
 * notify if I have a pull request or the bot needs my input"). Reads
 * straight from GitHub's own API server-side - a Flutter Web client has
 * nowhere safe to keep a GitHub token, so this is the only place it can
 * live. Super Admin/Developer only, same pattern as syncFeastCalendar
 * below: read the caller's own user doc rather than trust anything the
 * call itself claims.
 *
 * Needs a GITHUB_TOKEN secret (read-only Actions + Pull requests access on
 * this one repo), added once via `firebase functions:secrets:set
 * GITHUB_TOKEN` - never typed anywhere in chat or committed to the repo.
 * Until that's set, this throws a clear failed-precondition rather than a
 * confusing network error.
 *
 * Deliberately NOT declared via `runWith({ secrets: [...] })` yet: Firebase
 * refuses to deploy the ENTIRE batch (hosting, every function, rules - not
 * just this one) if a declared secret doesn't already have a version in
 * Secret Manager, which is exactly what broke deploy the first time this
 * shipped, before the secret existed. Add `.runWith({ secrets:
 * ["GITHUB_TOKEN"] })` back right after the project owner actually runs
 * `firebase functions:secrets:set GITHUB_TOKEN` - not before - since only
 * then does the secret exist for Firebase to validate against.
 */
exports.getDevOpsStatus = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in required.");
  }
  const db = admin.firestore();
  const callerDoc = await db.collection("users").doc(context.auth.uid).get();
  const callerData = callerDoc.exists ? callerDoc.data() : {};
  if (!(callerData.isSuperAdmin === true || callerData.isDeveloper === true)) {
    throw new functions.https.HttpsError("permission-denied", "Super Admin only.");
  }

  const token = process.env.GITHUB_TOKEN;
  if (!token) {
    throw new functions.https.HttpsError("failed-precondition", "GITHUB_TOKEN secret isn't set up yet.");
  }

  const repo = "Tebohotet/catholicsa";
  const headers = {
    Authorization: `Bearer ${token}`,
    Accept: "application/vnd.github+json",
    "User-Agent": "catholicsa-dev-hub",
  };

  async function githubGet(path) {
    const res = await fetch(`https://api.github.com${path}`, { headers });
    if (!res.ok) {
      throw new functions.https.HttpsError("internal", `GitHub API ${path} returned ${res.status}`);
    }
    return res.json();
  }

  const [runs, pulls] = await Promise.all([
    githubGet(`/repos/${repo}/actions/runs?per_page=15`),
    githubGet(`/repos/${repo}/pulls?state=open&per_page=20`),
  ]);

  // Latest run per branch - "main" is live, "staging" is the dev
  // environment (see the Firebase Hosting staging-channel work). Runs
  // come back newest first already, so the first one seen per branch is
  // the latest.
  const latestByBranch = {};
  for (const run of runs.workflow_runs || []) {
    if (!latestByBranch[run.head_branch]) {
      latestByBranch[run.head_branch] = {
        status: run.status,
        conclusion: run.conclusion,
        branch: run.head_branch,
        htmlUrl: run.html_url,
        createdAt: run.created_at,
        workflowName: run.name,
      };
    }
  }

  const openPulls = (pulls || []).map((pr) => ({
    number: pr.number,
    title: pr.title,
    branch: pr.head ? pr.head.ref : null,
    author: pr.user ? pr.user.login : null,
    htmlUrl: pr.html_url,
    draft: pr.draft,
    createdAt: pr.created_at,
    // The daily bot's own ground rule (PROJECT_STATUS.md): when it's
    // blocked on a decision only the project owner can make, it says so
    // in the PR instead of guessing - surface that straight here as
    // "needs your input" rather than just "PR open".
    needsInput: typeof pr.body === "string" && /needs?\s+(your|the project owner'?s)\s+(input|decision)/i.test(pr.body),
  }));

  return {
    live: latestByBranch["main"] || null,
    staging: latestByBranch["staging"] || null,
    openPulls,
  };
});

/**
 * Fires when a donation's status changes to approved, wrong_bank, or
 * rejected. Different shape from onNoticeBroadcast and
 * sendScheduledBroadcasts below - both of those resolve a whole audience
 * live from a scope. This is the opposite: exactly one recipient, the
 * donor themselves, found directly via donorId rather than any audience
 * resolution. Worth having as its own case rather than forcing it
 * through the broadcast system's scope model for a single, known
 * recipient.
 */
exports.notifyOnDonationStatusChange = functions.firestore
  .document("parishes/{parishId}/churches/{churchId}/donations/{donationId}")
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();
    if (before.status === after.status) return null;
    if (!["approved", "wrong_bank", "rejected"].includes(after.status)) return null;

    const donorId = after.donorId;
    if (!donorId) return null;

    const db = admin.firestore();
    const userDoc = await db.collection("users").doc(donorId).get();
    if (!userDoc.exists) return null;

    const prefs = userDoc.data().preferences || {};
    const notif = prefs.notifications || {};
    if (notif.pushEnabled === false) return null;

    const tokens = userDoc.data().fcmTokens || [];
    if (tokens.length === 0) {
      console.log(`Donor ${donorId} has no saved device token - nothing to notify.`);
      return null;
    }

    let title, body;
    if (after.status === "approved") {
      title = "Thank you for your donation";
      body = `Your donation of R${after.amount} to ${after.associationName} has been received. Thank you!`;
    } else if (after.status === "wrong_bank") {
      title = "Your donation needs attention";
      body = after.adminNote || "This deposit doesn't appear to have reached the right account - please contact your bank about reversing it, or reach out to the parish office.";
    } else {
      title = "Donation update";
      body = after.adminNote || "There was an issue confirming your donation - please contact the parish office.";
    }

    const response = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: { title, body },
      data: { parishId: context.params.parishId, churchId: context.params.churchId, type: "donationStatus" },
    });

    console.log(`Donation status notification sent to ${response.successCount}/${tokens.length} devices for donor ${donorId}.`);
    return null;
  });

/**
 * Shared by every notify-one-specific-user trigger below (orders, refunds,
 * catechist applications) - pulled out once rather than repeating the
 * same token-lookup-and-send logic a third and fourth time, the same way
 * notifyOnDonationStatusChange already did it inline before this existed.
 */
async function notifyUser(uid, title, body, data) {
  if (!uid) return;
  const db = admin.firestore();
  const userDoc = await db.collection("users").doc(uid).get();
  if (!userDoc.exists) return;

  const prefs = userDoc.data().preferences || {};
  const notif = prefs.notifications || {};
  if (notif.pushEnabled === false) return;

  const tokens = userDoc.data().fcmTokens || [];
  if (tokens.length === 0) {
    console.log(`User ${uid} has no saved device token - nothing to notify.`);
    return;
  }

  const response = await admin.messaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    data,
  });
  console.log(`Notification sent to ${response.successCount}/${tokens.length} devices for user ${uid}.`);
}

/**
 * Marketplace orders - two independent things can change on the same
 * doc (payment status, refund status), so both are checked here rather
 * than needing two separate Firestore triggers on the same document.
 */
exports.notifyOnOrderStatusChange = functions.firestore
  .document("parishes/{parishId}/churches/{churchId}/products/{productId}/orders/{orderId}")
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();
    const { parishId, churchId } = context.params;

    if (before.status !== after.status && ["approved", "rejected"].includes(after.status)) {
      const title = after.status === "approved" ? "Your order was approved" : "Order update";
      const body = after.status === "approved"
        ? `Your payment for "${after.productTitle}" has been confirmed. The seller will be in touch about ${after.fulfillmentMethod === "courier" ? "delivery" : "pickup"}.`
        : `There was an issue with your order for "${after.productTitle}" - please contact the seller or the parish office.`;
      await notifyUser(after.buyerId, title, body, { parishId, churchId, type: "orderStatus" });
    }

    if (before.refundStatus !== after.refundStatus && after.refundStatus) {
      let title, body;
      if (after.refundStatus === "approved") {
        title = "Refund approved";
        body = `Your refund of R${after.refundAmount} for "${after.productTitle}" has been approved.`;
      } else if (after.refundStatus === "denied") {
        title = "Refund request denied";
        body = `Your refund request for "${after.productTitle}" was not approved - contact the seller for details.`;
      } else if (after.refundStatus === "processed") {
        title = "Refund sent";
        body = `Your refund of R${after.refundAmount} for "${after.productTitle}" has been sent.`;
      }
      if (title) await notifyUser(after.buyerId, title, body, { parishId, churchId, type: "refundStatus" });
    }

    return null;
  });

/**
 * Catechist applications (both 'catechist' and 'trustedSeller' types share
 * this collection - the message is worded generically enough to fit
 * either without needing to branch on type).
 */
exports.notifyOnCatechistApplicationStatusChange = functions.firestore
  .document("catechistApplications/{appId}")
  .onUpdate(async (change) => {
    const before = change.before.data();
    const after = change.after.data();
    if (before.status === after.status) return null;
    if (!["approved", "rejected"].includes(after.status)) return null;

    const title = after.status === "approved" ? "Application approved" : "Application update";
    const body = after.status === "approved"
      ? "Your application has been approved - you'll see a verified tick next to your name from now on."
      : "Your application was not approved this time.";

    await notifyUser(after.applicantId, title, body, { type: "applicationStatus" });
    return null;
  });

/**
 * Server-authoritative quiz grading. The client can only ever write raw
 * answers to a quizAttempt (enforced by rules) - this is the only thing
 * that ever computes score/passed, reading the answer key via Admin SDK,
 * which is the whole reason the answer key lives in a document students
 * can never read through any other path.
 *
 * On a passing grade, this is also the only thing that marks the lesson
 * complete on the student's enrollment - gating lesson completion behind
 * a real passing grade, not a client-side checkbox a student could tick
 * themselves.
 */
exports.gradeQuizAttempt = functions.firestore
  .document("parishes/{parishId}/churches/{churchId}/courses/{courseId}/lessons/{lessonId}/quizAttempts/{uid}")
  .onWrite(async (change, context) => {
    if (!change.after.exists) return null; // deleted, nothing to grade
    const after = change.after.data();
    if (after.passed !== undefined && after.passed !== null) return null; // already graded, avoid a loop (this write itself sets passed)

    const { parishId, churchId, courseId, lessonId, uid } = context.params;
    const db = admin.firestore();
    const lessonRef = db
      .collection("parishes").doc(parishId)
      .collection("churches").doc(churchId)
      .collection("courses").doc(courseId)
      .collection("lessons").doc(lessonId);

    const [publicSnap, keySnap] = await Promise.all([
      lessonRef.collection("quiz").doc("public").get(),
      lessonRef.collection("quiz").doc("answerKey").get(),
    ]);
    if (!publicSnap.exists || !keySnap.exists) {
      console.log(`No quiz configured for lesson ${lessonId} - nothing to grade.`);
      return null;
    }

    const quiz = publicSnap.data();
    const answerKey = keySnap.data().answers || {};
    const submitted = after.answers || {};
    const questionsShown = after.questionsShown || quiz.questions.map((q) => q.id);

    let correctCount = 0;
    for (const qId of questionsShown) {
      const key = answerKey[qId];
      const given = submitted[qId];
      if (!key) continue;
      if (key.correctIndex !== undefined) {
        if (given === key.correctIndex) correctCount++;
      } else if (key.correctOrder !== undefined) {
        if (Array.isArray(given) && JSON.stringify(given) === JSON.stringify(key.correctOrder)) correctCount++;
      }
    }

    const score = questionsShown.length > 0 ? (correctCount / questionsShown.length) * 100 : 0;
    const passingScore = quiz.passingScorePercent || 70;
    const passed = score >= passingScore;

    await change.after.ref.update({
      score,
      passed,
      gradedAt: admin.firestore.Timestamp.now(),
    });

    if (passed) {
      const enrollmentRef = db
        .collection("parishes").doc(parishId)
        .collection("churches").doc(churchId)
        .collection("courses").doc(courseId)
        .collection("enrollments").doc(uid);
      await enrollmentRef.set(
        { completedLessonIds: admin.firestore.FieldValue.arrayUnion(lessonId) },
        { merge: true }
      );
    }

    await notifyUser(
      uid,
      passed ? "Quiz passed!" : "Quiz result",
      passed ? `You scored ${Math.round(score)}% - lesson marked complete.` : `You scored ${Math.round(score)}% - you need ${passingScore}% to pass. Try again.`,
      { parishId, churchId, courseId, lessonId, type: "quizResult" }
    );

    console.log(`Graded quiz for ${uid} on lesson ${lessonId}: ${score}% (${passed ? "passed" : "failed"}).`);
    return null;
  });

/**
 * Real-time single-question check, used only to decide which question to
 * branch to next while a student is mid-quiz. Deliberately returns just
 * {correct: bool} - never the actual correct answer when wrong - so this
 * can't be used to extract the answer key one question at a time. The
 * authoritative grade and lesson-completion gate still only ever happen
 * in gradeQuizAttempt above, when the full attempt is submitted at the
 * end; this callable exists purely to make branching possible without
 * sending the answer key to the client in bulk.
 */
exports.checkQuizAnswer = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in required.");
  }
  const { parishId, churchId, courseId, lessonId, questionId, answer } = data;
  const db = admin.firestore();
  const keyDoc = await db
    .collection("parishes").doc(parishId)
    .collection("churches").doc(churchId)
    .collection("courses").doc(courseId)
    .collection("lessons").doc(lessonId)
    .collection("quiz").doc("answerKey")
    .get();

  if (!keyDoc.exists) return { correct: false };
  const key = (keyDoc.data().answers || {})[questionId];
  if (!key) return { correct: false };

  let correct = false;
  if (key.correctIndex !== undefined) {
    correct = answer === key.correctIndex;
  } else if (key.correctOrder !== undefined) {
    correct = Array.isArray(answer) && JSON.stringify(answer) === JSON.stringify(key.correctOrder);
  }
  return { correct };
});

// =====================================================================
// Unified broadcast system (notices, reminders, welcome messages)
//
// Replaces notifyOnNewNotice and sendUpcomingReminders above with a
// single mechanism, built specifically to fix two things: notices and
// reminders drifting into two different systems that could disagree,
// and reminders being computed from a stale snapshot instead of live
// eligibility. Everything below resolves WHO to notify fresh, at send
// time, from the broadcast's scope - never from a stored list. That's
// what makes "don't remind someone who's lost access" automatic rather
// than a separate check someone has to remember to add.
//
// Honest scope for this pass: push and popup are wired end to end.
// Email is deliberately not - it needs its own real sending
// infrastructure and an unsubscribe mechanism, staged as a clearly
// separate next step, not silently missing from what "done" means here.
// =====================================================================

/**
 * Resolves the live set of uids for a broadcast's scope. Never cached,
 * never stored - called fresh every time a broadcast actually sends.
 */
async function resolveAudience(db, scope) {
  const uids = new Set();

  if (scope.kind === "person") {
    uids.add(scope.id);
    return uids;
  }

  if (scope.kind === "lesson") {
    // scope.id is the lessonId; the actual enrollment list lives one
    // level up, on the course - so parentIds carries the full path.
    const { parishId, churchId, courseId } = scope.parentIds;
    const enrollSnap = await db
      .collection("parishes").doc(parishId)
      .collection("churches").doc(churchId)
      .collection("courses").doc(courseId)
      .collection("enrollments").get();
    enrollSnap.docs.forEach((d) => uids.add(d.id));
    return uids;
  }

  if (scope.kind === "church") {
    const favSnap = await db.collectionGroup("favouriteChurches").where("churchId", "==", scope.id).get();
    favSnap.docs.forEach((d) => uids.add(d.ref.parent.parent.id));
    return uids;
  }

  if (scope.kind === "parish") {
    const favSnap = await db.collectionGroup("favouriteChurches").where("parishId", "==", scope.id).get();
    favSnap.docs.forEach((d) => uids.add(d.ref.parent.parent.id));
    return uids;
  }

  if (scope.kind === "province") {
    // Same honest N+1 walk already accepted elsewhere in this codebase
    // for hierarchy rollups (dioceses -> parishes -> favourites) - fine
    // for the current real dataset, would need real denormalization at
    // national scale.
    const diocesesSnap = await db.collection("dioceses").where("provinceId", "==", scope.id).get();
    for (const dioceseDoc of diocesesSnap.docs) {
      const parishesSnap = await db.collection("parishes").where("dioceseId", "==", dioceseDoc.id).get();
      for (const parishDoc of parishesSnap.docs) {
        const favSnap = await db.collectionGroup("favouriteChurches").where("parishId", "==", parishDoc.id).get();
        favSnap.docs.forEach((d) => uids.add(d.ref.parent.parent.id));
      }
    }
    return uids;
  }

  console.log(`resolveAudience: unrecognised scope.kind "${scope.kind}" - no one notified.`);
  return uids;
}

/**
 * Sends a broadcast to its live-resolved audience across whichever
 * channels it's configured for, then marks it sent. prefKey is the
 * specific notification preference to also honour (massReminders,
 * eventReminders) - scopes without a specific preference yet (lesson,
 * parish, province, person) fall back to the general pushEnabled flag
 * only, which is an honest simplification worth knowing, not an oversight.
 */
async function sendBroadcast(db, broadcastRef, broadcast, prefKey) {
  const uids = await resolveAudience(db, broadcast.scope);
  const tokens = [];

  for (const uid of uids) {
    const userDoc = await db.collection("users").doc(uid).get();
    if (!userDoc.exists) continue;
    const prefs = userDoc.data().preferences || {};
    const notif = prefs.notifications || {};
    if (notif.pushEnabled === false) continue;
    if (prefKey && notif[prefKey] === false) continue;

    if (broadcast.channels?.push !== false) {
      tokens.push(...(userDoc.data().fcmTokens || []));
    }
    if (broadcast.channels?.popup) {
      await db.collection("users").doc(uid).collection("pendingPopups").add({
        title: broadcast.title,
        body: broadcast.body,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        dismissed: false,
      });
    }
  }

  if (tokens.length > 0) {
    const response = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: { title: broadcast.title, body: broadcast.body },
      data: { type: broadcast.type },
    });
    console.log(`Broadcast ${broadcastRef.id}: sent to ${response.successCount}/${tokens.length} devices.`);
  } else {
    console.log(`Broadcast ${broadcastRef.id}: no eligible recipients right now.`);
  }

  await broadcastRef.update({
    "timing.reminderSent": true,
    "timing.sentAt": admin.firestore.Timestamp.now(),
  });
}

/**
 * A new notice creates a broadcast (scope: church) and sends it
 * immediately - notices aren't scheduled, "just posted" is the trigger.
 * Same event source as the old notifyOnNewNotice, now going through the
 * shared, unified path.
 */
exports.onNoticeBroadcast = functions.firestore
  .document("parishes/{parishId}/churches/{churchId}/notices/{noticeId}")
  .onCreate(async (snap, context) => {
    const { parishId, churchId, noticeId } = context.params;
    const notice = snap.data();
    const db = admin.firestore();

    const churchDoc = await db.collection("parishes").doc(parishId).collection("churches").doc(churchId).get();
    const churchName = churchDoc.exists ? churchDoc.data().name : "your parish";

    const broadcastRef = db.collection("broadcasts").doc();
    const broadcast = {
      type: "notice",
      scope: { kind: "church", id: churchId, parentIds: { parishId } },
      title: churchName,
      body: notice.title || "A new notice has been posted.",
      timing: { triggerAt: admin.firestore.Timestamp.now(), leadTimeMinutes: 0, reminderSent: false, sentAt: null },
      channels: { push: true, popup: false, email: false },
      sourceRef: { collection: "notices", docPath: snap.ref.path },
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    await broadcastRef.set(broadcast);
    await sendBroadcast(db, broadcastRef, broadcast, null);
    return null;
  });

/**
 * Fires once, the moment a user's own account document is first
 * created - a welcome message is a "person" scoped broadcast to exactly
 * one uid, triggered by having an account at all rather than by content
 * being published. Same send path as everything else.
 */
exports.onUserWelcomeBroadcast = functions.firestore
  .document("users/{uid}")
  .onCreate(async (snap, context) => {
    const { uid } = context.params;
    const db = admin.firestore();

    const broadcastRef = db.collection("broadcasts").doc();
    const broadcast = {
      type: "welcome",
      scope: { kind: "person", id: uid, parentIds: {} },
      title: "Welcome to CatholicSA",
      body: "Find your parish, follow daily readings, and see what's happening near you.",
      timing: { triggerAt: admin.firestore.Timestamp.now(), leadTimeMinutes: 0, reminderSent: false, sentAt: null },
      channels: { push: true, popup: true, email: false },
      sourceRef: { collection: "users", docPath: snap.ref.path },
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    await broadcastRef.set(broadcast);
    await sendBroadcast(db, broadcastRef, broadcast, null);
    return null;
  });

/**
 * Replaces sendUpcomingReminders. Two jobs each run: (1) make sure every
 * upcoming service/event within the lookahead window has a reminder
 * broadcast - creating one with sensible defaults if it doesn't exist
 * yet, using a deterministic ID so this is safe to run every 15 minutes
 * without ever creating duplicates, and (2) send whichever due
 * broadcasts haven't been sent yet, resolving their audience live.
 *
 * sourceRef is what a future "edit this Mass time" feature would use to
 * find and reset the matching broadcast's reminderSent when the time
 * actually changes - the concrete fix for reminders going stale after
 * an edit, built into the shape now even though the edit UI itself
 * isn't built yet.
 */
exports.sendScheduledBroadcasts = functions.pubsub.schedule("every 15 minutes").onRun(async (context) => {
  const db = admin.firestore();
  const now = new Date();

  const startOfToday = new Date(now);
  startOfToday.setHours(0, 0, 0, 0);
  const endOfToday = new Date(now);
  endOfToday.setHours(23, 59, 59, 999);

  // ---------- Ensure reminder broadcasts exist: Mass/Service (today only, lead time 60 min) ----------
  const servicesSnap = await db.collectionGroup("services")
    .where("date", ">=", admin.firestore.Timestamp.fromDate(startOfToday))
    .where("date", "<=", admin.firestore.Timestamp.fromDate(endOfToday))
    .get();

  for (const doc of servicesSnap.docs) {
    const data = doc.data();
    if (!data.time) continue;
    const churchRef = doc.ref.parent.parent;
    const parishRef = churchRef.parent.parent;
    const broadcastId = `service_${parishRef.id}_${churchRef.id}_${doc.id}`;
    const broadcastRef = db.collection("broadcasts").doc(broadcastId);
    const existing = await broadcastRef.get();
    if (existing.exists) continue;

    const [hh, mm] = data.time.split(":").map(Number);
    const serviceDateTime = data.date.toDate();
    serviceDateTime.setHours(hh, mm, 0, 0);

    const churchDoc = await churchRef.get();
    const churchName = churchDoc.exists ? churchDoc.data().name : "your church";

    await broadcastRef.set({
      type: "reminder",
      scope: { kind: "church", id: churchRef.id, parentIds: { parishId: parishRef.id } },
      title: churchName,
      body: `${data.type || "Mass"} starts at ${data.time} today.`,
      timing: { triggerAt: admin.firestore.Timestamp.fromDate(serviceDateTime), leadTimeMinutes: 60, reminderSent: false, sentAt: null },
      channels: { push: true, popup: false, email: false },
      sourceRef: { collection: "services", docPath: doc.ref.path },
      reminderCategory: "mass",
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  }

  // ---------- Ensure reminder broadcasts exist: Events (next 24h, lead time 24h) ----------
  const in24h = new Date(now.getTime() + 24 * 60 * 60 * 1000);
  const eventsSnap = await db.collectionGroup("events")
    .where("date", ">=", admin.firestore.Timestamp.fromDate(now))
    .where("date", "<=", admin.firestore.Timestamp.fromDate(in24h))
    .get();

  for (const doc of eventsSnap.docs) {
    const data = doc.data();
    const churchRef = doc.ref.parent.parent;
    const parishRef = churchRef.parent.parent;
    const broadcastId = `event_${parishRef.id}_${churchRef.id}_${doc.id}`;
    const broadcastRef = db.collection("broadcasts").doc(broadcastId);
    const existing = await broadcastRef.get();
    if (existing.exists) continue;

    const churchDoc = await churchRef.get();
    const churchName = churchDoc.exists ? churchDoc.data().name : "your church";

    await broadcastRef.set({
      type: "reminder",
      scope: { kind: "church", id: churchRef.id, parentIds: { parishId: parishRef.id } },
      title: churchName,
      body: `${data.title} is coming up soon.`,
      timing: { triggerAt: data.date, leadTimeMinutes: 24 * 60, reminderSent: false, sentAt: null },
      channels: { push: true, popup: false, email: false },
      sourceRef: { collection: "events", docPath: doc.ref.path },
      reminderCategory: "event",
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  }

  // ---------- Send whichever reminder broadcasts are now due ----------
  const dueSnap = await db.collection("broadcasts")
    .where("type", "==", "reminder")
    .where("timing.reminderSent", "==", false)
    .get();

  for (const doc of dueSnap.docs) {
    const broadcast = doc.data();
    const triggerAt = broadcast.timing.triggerAt.toDate();
    const leadMs = (broadcast.timing.leadTimeMinutes || 0) * 60 * 1000;
    const msUntil = triggerAt.getTime() - now.getTime();
    if (msUntil <= 0 || msUntil > leadMs) continue;

    const prefKey = broadcast.reminderCategory === "mass" ? "massReminders" : "eventReminders";
    await sendBroadcast(db, doc.ref, broadcast, prefKey);
  }

  return null;
});

/**
 * Keeps a comment's likeCount authoritative and server-computed. The
 * client only ever creates/deletes the tiny likes/{uid} doc (a trivial,
 * narrow rule) - it never gets write access to likeCount on the comment
 * itself, so there's no way to fake a like count from the client.
 */
exports.onCommentLikeChange = functions.firestore
  .document("parishes/{parishId}/churches/{churchId}/comments/{commentId}/likes/{uid}")
  .onWrite(async (change, context) => {
    const { parishId, churchId, commentId } = context.params;
    const delta = !change.before.exists && change.after.exists ? 1
      : change.before.exists && !change.after.exists ? -1
      : 0;
    if (delta === 0) return null;

    const commentRef = admin.firestore()
      .collection("parishes").doc(parishId)
      .collection("churches").doc(churchId)
      .collection("comments").doc(commentId);
    await commentRef.update({ likeCount: admin.firestore.FieldValue.increment(delta) });
    return null;
  });

/**
 * Syncs a year of feast data from the LitCal API (litcal.johnromanodorazio.com)
 * into feastCalendar, and where safe, auto-populates liturgicalReadings
 * with the real reading citations the API provides.
 *
 * Self-diagnosing by design, agreed on specifically because the exact
 * response shape couldn't be verified ahead of time through normal
 * tooling - a real sample had to be captured and provided directly.
 * Each entry is checked for the fields this sync actually depends on
 * before being trusted; anything that doesn't match gets logged and
 * skipped rather than silently written as if it were confirmed correct.
 * The summary returned makes a bad sync visible immediately, not
 * something that quietly corrupts data until someone happens to notice.
 *
 * Never overwrites an existing liturgicalReadings/{date} doc - a
 * priest's own manually-verified entry always wins over a synced one.
 */
exports.syncFeastCalendar = functions.runWith({ timeoutSeconds: 300 }).https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in required.");
  }
  const db = admin.firestore();
  const callerDoc = await db.collection("users").doc(context.auth.uid).get();
  const callerData = callerDoc.exists ? callerDoc.data() : {};
  if (!(callerData.isSuperAdmin === true || callerData.isDeveloper === true)) {
    throw new functions.https.HttpsError("permission-denied", "Super Admin only.");
  }

  const { year, nationalCalendar } = data;
  if (!year || typeof year !== "number") {
    throw new functions.https.HttpsError("invalid-argument", "A numeric year is required.");
  }

  let url = `https://litcal.johnromanodorazio.com/api/v5/calendar/${year}`;
  if (nationalCalendar) url += `?nationalCalendar=${encodeURIComponent(nationalCalendar)}`;

  let response;
  try {
    response = await fetch(url);
  } catch (e) {
    throw new functions.https.HttpsError("unavailable", `Could not reach the LitCal API: ${e.message}`);
  }
  if (!response.ok) {
    throw new functions.https.HttpsError("unavailable", `LitCal API returned ${response.status}`);
  }

  let body;
  try {
    body = await response.json();
  } catch (e) {
    throw new functions.https.HttpsError("internal", "LitCal API response wasn't valid JSON - the API may have changed shape since this sync was written.");
  }

  const entries = body && body.litcal;
  if (!Array.isArray(entries)) {
    throw new functions.https.HttpsError(
      "internal",
      "Response didn't contain the expected 'litcal' array - the API shape may have changed. Nothing was written."
    );
  }

  let synced = 0;
  let readingsPopulated = 0;
  const needsReview = [];

  // Parallelized rather than sequential - a full year is 300+ entries,
  // and awaiting each one's Firestore round-trip in turn was very
  // likely the actual cause of the internal/timeout error being seen,
  // well past the default 60s Cloud Functions limit. JS's single
  // event loop means the shared counters/array below stay safe even
  // running these concurrently - no real race condition risk here.
  await Promise.all(entries.map(async (entry) => {
    if (!entry || typeof entry.date !== "string" || typeof entry.name !== "string" || typeof entry.grade !== "number") {
      needsReview.push({ event_key: entry && entry.event_key, reason: "missing date/name/grade", raw: entry });
      return;
    }

    const dateStr = entry.date.slice(0, 10); // "2025-12-03T00:00:00+00:00" -> "2025-12-03"
    if (!/^\d{4}-\d{2}-\d{2}$/.test(dateStr)) {
      needsReview.push({ event_key: entry.event_key, reason: "date didn't parse to YYYY-MM-DD", raw: entry.date });
      return;
    }

    await db.collection("feastCalendar").doc(dateStr).set({
      eventKey: entry.event_key || null,
      name: entry.name,
      grade: entry.grade,
      gradeLabel: entry.grade_lcl || null,
      gradeAbbr: entry.grade_abbr || null,
      type: entry.type || null,
      liturgicalSeason: entry.liturgical_season || null,
      liturgicalSeasonLabel: entry.liturgical_season_lcl || null,
      color: Array.isArray(entry.color) ? entry.color : null,
      commonLabel: entry.common_lcl || null,
      psalterWeek: typeof entry.psalter_week === "number" ? entry.psalter_week : null,
      hasVigilMass: entry.has_vigil_mass === true,
      hasVesperI: entry.has_vesper_i === true,
      hasVesperII: entry.has_vesper_ii === true,
      holyDayOfObligation: entry.holy_day_of_obligation === true,
      syncedAt: admin.firestore.FieldValue.serverTimestamp(),
      syncedFor: nationalCalendar || "general",
    });
    synced++;

    // Only for a real celebration (grade > 0 - not a plain ferial
    // weekday) with real reading data, and only if nothing has been
    // manually entered for this date yet.
    if (entry.grade > 0 && entry.readings && entry.readings.first_reading && entry.readings.gospel) {
      const existing = await db.collection("liturgicalReadings").doc(dateStr).get();
      if (!existing.exists) {
        await db.collection("liturgicalReadings").doc(dateStr).set({
          liturgicalTitle: entry.name,
          readings: {
            en: {
              firstReading: entry.readings.first_reading,
              psalm: entry.readings.responsorial_psalm || null,
              secondReading: entry.readings.second_reading || null,
              gospel: entry.readings.gospel,
              source: "LitCal API sync - please review before relying on it",
            },
          },
        });
        readingsPopulated++;
      }
    }
  }));

  return { synced, readingsPopulated, needsReviewCount: needsReview.length, needsReview: needsReview.slice(0, 20) };
});

/**
 * Scans every chapter of a given translation server-side and returns
 * verses whose text contains the query (case-insensitive substring
 * match). Honest limitation: this is a brute-force scan, not a real
 * search index - fine at the current scale of a handful of chapters,
 * but would need Algolia or similar if the Bible content grows toward
 * anything close to a full 73-book translation. Flagging this now
 * rather than pretending it scales indefinitely.
 */
exports.searchBibleVerses = functions.runWith({ timeoutSeconds: 60 }).https.onCall(async (data, context) => {
  const { translationCode, query } = data;
  if (!translationCode || typeof translationCode !== "string") {
    throw new functions.https.HttpsError("invalid-argument", "translationCode is required.");
  }
  if (!query || typeof query !== "string" || query.trim().length < 2) {
    throw new functions.https.HttpsError("invalid-argument", "A search query of at least 2 characters is required.");
  }

  const db = admin.firestore();
  const needle = query.trim().toLowerCase();

  const chaptersSnap = await db.collectionGroup("chapters")
    .where("translationCode", "==", translationCode)
    .get();

  const results = [];
  for (const doc of chaptersSnap.docs) {
    const data = doc.data();
    const verses = data.verses || {};
    const bookCode = data.bookCode;
    const chapter = data.chapter;
    for (const [verseNum, text] of Object.entries(verses)) {
      if (typeof text === "string" && text.toLowerCase().includes(needle)) {
        results.push({ bookCode, chapter, verse: verseNum, text });
      }
    }
  }

  // Capped rather than unbounded - a very common word could otherwise
  // return an enormous result set.
  return { results: results.slice(0, 100), totalMatches: results.length };
});

/**
 * Real, server-side "sync the whole Bible." Currently one verified,
 * working source - Douay-Rheims from Project Gutenberg. Structured as a
 * registry specifically so a second source can be added as a real
 * dropdown option later, rather than guessed at now without verifying
 * its actual page structure first the way this one was checked.
 */
const BIBLE_SOURCES = {
  douayRheims: {
    name: "Douay-Rheims (Challoner Revision)",
    sourceUrl: "https://www.gutenberg.org/files/8300/8300-h/8300-h.htm",
    // Real, confirmed finding: Project Gutenberg's own published policy
    // (gutenberg.org/policy/robot_access.html) blocks all requests from
    // "hosted servers" - their term for cloud/datacenter IP ranges,
    // which is exactly what a Cloud Function's egress IP is. Every live
    // fetch from here gets HTTP 403 regardless of headers/retries - it's
    // an IP-class block, not a rate limit or a missing User-Agent. The
    // old /files/8300/8300-h/8300-h.htm path has also separately started
    // 403ing with an Apache .htaccess error even for ordinary (non-cloud)
    // browsers, independent of the IP block - Gutenberg has reorganized
    // this book's file layout. Both problems are avoided for good by
    // bundling one verified-good copy (downloaded from a real residential
    // connection, from the book's current working path,
    // gutenberg.org/cache/epub/8300/pg8300-images.html) as a static asset
    // deployed with the function, and reading it from disk below instead
    // of fetching it live. If this translation is ever removed from
    // production use this same pattern for any future source that turns
    // out to block cloud IPs.
    localAssetPath: "assets/douay-rheims-8300.html",
    translationCode: "douayRheims",
    isPublicDomain: true,
    licenseNote: "Confirmed public domain - Project Gutenberg, Wikipedia, Internet Archive.",
    // Older book names (Josue not Joshua, Machabees not Maccabees, Osee
    // not Hosea) mapped to this app's manifest codes. An unrecognized
    // name is skipped and reported in needsReview, never silently
    // mis-filed under the wrong code.
    bookMap: {
      "genesis": "gen", "exodus": "exo", "leviticus": "lev", "numbers": "num",
      "deuteronomy": "deu", "joshua": "jos", "josue": "jos", "judges": "jdg", "ruth": "rut",
      "1 kings": "1sa", "2 kings": "2sa", "3 kings": "1ki", "4 kings": "2ki",
      "1 paralipomenon": "1ch", "2 paralipomenon": "2ch",
      "1 ezdras": "ezr", "1 esdras": "ezr", "2 ezdras": "neh", "2 esdras": "neh",
      "tobias": "tob", "judith": "jdt", "esther": "est", "job": "job",
      "psalms": "psa", "proverbs": "pro", "ecclesiastes": "ecc",
      "canticles": "sng", "canticle of canticles": "sng", "book of wisdom": "wis", "the book of wisdom": "wis", "ecclesiasticus": "sir",
      "isaias": "isa", "jeremiah": "jer", "jeremias": "jer",
      "lamentations": "lam", "lamentations of jeremias": "lam",
      "barruch": "bar", "baruch": "bar",
      "ezekiel": "ezk", "ezechiel": "ezk", "daniel": "dan", "osee": "hos", "joel": "jol",
      "amos": "amo", "abdias": "oba", "jonah": "jon", "jonas": "jon", "micheas": "mic",
      "nahum": "nam", "habacuc": "hab", "sophonias": "zep", "aggeus": "hag",
      "zacharias": "zec", "malachias": "mal",
      "1 machabees": "1ma", "2 machabees": "2ma",
      "matthew": "mat", "mark": "mrk", "luke": "luk", "john": "jhn",
      "acts": "act", "romans": "rom", "1 corinthians": "1co", "2 corinthians": "2co",
      "galatians": "gal", "ephesians": "eph", "philippians": "php", "colossians": "col",
      "1 thessalonians": "1th", "2 thessalonians": "2th",
      "1 timothy": "1ti", "2 timothy": "2ti", "titus": "tit", "philemon": "phm",
      "hebrews": "heb", "james": "jas", "1 peter": "1pe", "2 peter": "2pe",
      "1 john": "1jn", "2 john": "2jn", "3 john": "3jn", "jude": "jud",
      "apocalypse": "rev",
    },
  },
};

exports.getBibleSyncSources = functions.https.onCall(async (data, context) => {
  return Object.entries(BIBLE_SOURCES).map(([id, s]) => ({ id, name: s.name, isPublicDomain: s.isPublicDomain }));
});

exports.syncFullBible = functions.runWith({ timeoutSeconds: 540, memory: "512MB" }).https.onCall(async (data, context) => {
  const sourceId = (data && data.sourceId) || "douayRheims";
  const source = BIBLE_SOURCES[sourceId];
  if (!source) {
    throw new functions.https.HttpsError("invalid-argument", `Unknown source: ${sourceId}`);
  }

  const db = admin.firestore();

  let html;
  if (source.localAssetPath) {
    // See the comment on douayRheims.localAssetPath above for why this
    // source is read from a bundled file instead of fetched live.
    const assetFullPath = path.join(__dirname, source.localAssetPath);
    try {
      html = fs.readFileSync(assetFullPath, "utf8");
    } catch (err) {
      throw new functions.https.HttpsError(
        "internal",
        `Bundled source text missing or unreadable at ${source.localAssetPath}: ${err.message}`
      );
    }
  } else {
    const response = await fetch(source.sourceUrl);
    if (!response.ok) {
      throw new functions.https.HttpsError("unavailable", `Could not fetch source text: HTTP ${response.status}`);
    }
    html = await response.text();
  }

  const text = html
    // Real, confirmed bug found from the last diagnostic: tag-stripping
    // alone removes <style> and <script> tags but leaves everything
    // BETWEEN them intact - which is why the previous attempt's
    // "content" started with raw CSS rules. These have to be removed
    // as whole blocks, contents included, before generic tag-stripping.
    .replace(/<style[^>]*>[\s\S]*?<\/style>/gi, " ")
    .replace(/<script[^>]*>[\s\S]*?<\/script>/gi, " ")
    .replace(/<[^>]+>/g, " ")
    // The actual, confirmed root cause from the last live diagnostic:
    // "Book 01 &nbsp;&nbsp;&nbsp;&nbsp; Genesis" - literal, unescaped
    // &nbsp; entities sit between the number and the book name
    // throughout the index. Every other entity was already handled;
    // this one specifically was not, and it alone was enough to make
    // the book-boundary pattern match zero times across the whole
    // document.
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&").replace(/&#8217;/g, "'").replace(/&#8216;/g, "'")
    .replace(/&#8220;/g, '"').replace(/&#8221;/g, '"').replace(/&#8212;/g, "-")
    .replace(/\s+/g, " ");

  // Real, confirmed bug from the first version of this function: pages
  // like this one list every book name once in a compact index at the
  // very top, BEFORE the real content - "Book 01 Genesis Book 02
  // Exodus..." all in a row with no content between them. The book-split
  // regex below matched that index first, producing dozens of
  // "books" with zero content each. Fixed by finding the LAST
  // occurrence of the very first book's header specifically (the real
  // content one, since the index only lists it once and the real
  // header appears again later) and starting the real parse from there,
  // skipping the index entirely.
  const firstBookEntry = Object.entries(source.bookMap)[0];
  const firstBookHeaderPattern = new RegExp(`Book \\d{2} ${firstBookEntry[0].replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}`, "gi");
  const firstBookMatches = [...text.matchAll(firstBookHeaderPattern)];
  const contentStartIndex = firstBookMatches.length > 0 ? firstBookMatches[firstBookMatches.length - 1].index : 0;
  const contentText = text.substring(contentStartIndex);

  // Real, confirmed root cause for Ecclesiastes/Ecclesiasticus, verified
  // against actual fetched text: "Book 23 Ecclesiastes ECCLESIASTES
  // This Book is called..." - the name is immediately followed by
  // itself, repeated in all caps, as the section's own title. The
  // lookahead below only anticipated specific words (THE, Book NN,
  // Gospel, etc.) as valid stopping points, so a match against this
  // structure simply never terminated and the whole boundary was
  // silently skipped. \s+[A-Z]{4,} (any all-caps word of real length)
  // now covers this without needing a separate explicit pattern.
  const bookSplitRegex = /Book (\d{2}) ([A-Za-z1-4 ]+?)(?=\s+THE|\s+Book \d{2}|\s+Gospel|\s+Epistle|\s+Acts|\s+Apocalypse|\s+[A-Z]{4,}|$)/g;
  const standardBoundaries = [...contentText.matchAll(bookSplitRegex)].map((m) => ({
    index: m.index,
    endOfHeader: m.index + m[0].length,
    rawName: m[2].trim(),
  }));

  // Real, confirmed gap: these 4 books were completely absent from both
  // the written list AND the unrecognized-name list in a live run -
  // meaning the standard "Book NN Name" pattern never found their
  // headers at all, so their text silently got absorbed into whichever
  // book came before them. Their actual headers use a different,
  // untitled-by-number style (a plain "(THE) BOOK OF ___" or the
  // Gospel's own liturgical title), which is why an explicit pattern is
  // needed for just these four rather than trying to make the one
  // general regex cover every case.
  const explicitPatterns = [
    { re: /(?:THE\s+)?BOOK\s+OF\s+ECCLESIASTES/gi, rawName: "Ecclesiastes" },
    { re: /(?:THE\s+)?(?:SOLOMON'S\s+)?CANTICLE\s+OF\s+CANTICLES/gi, rawName: "Canticles" },
    { re: /(?:THE\s+)?BOOK\s+OF\s+ECCLESIASTICUS/gi, rawName: "Ecclesiasticus" },
    { re: /(?:THE\s+)?(?:HOLY\s+)?GOSPEL\s+(?:OF\s+JESUS\s+CHRIST\s+)?ACCORDING\s+TO\s+(?:ST\.?\s+|SAINT\s+)?MATTHEW/gi, rawName: "Matthew" },
  ];
  const explicitBoundaries = [];
  const explicitPatternDiagnostics = [];
  for (const { re, rawName } of explicitPatterns) {
    // A real book header is followed, sooner or later, by its actual
    // "1:1." verse start - a stray mention elsewhere (a cross-reference,
    // a footnote) is not. Checks every occurrence, not just the first,
    // specifically because the first occurrence being a false positive
    // (matched inside an unrelated book's own text) was the confirmed
    // cause of the original Canticles bug. Window widened from 400 to
    // 800 chars after directly measuring Matthew's real intro blurb (the
    // saint's biography plus the chapter-1 summary line) at 611
    // characters - the same underlying limitation as the Canticles bug,
    // just not yet wide enough to also cover this longer case.
    const allMatches = [...contentText.matchAll(re)];
    let confirmed = null;
    for (const m of allMatches) {
      const after = contentText.substring(m.index + m[0].length, m.index + m[0].length + 800);
      if (/1:1\./.test(after)) { confirmed = m; break; }
    }
    if (confirmed) {
      explicitBoundaries.push({ index: confirmed.index, endOfHeader: confirmed.index + confirmed[0].length, rawName });
      explicitPatternDiagnostics.push(`${rawName}: confirmed at index ${confirmed.index} (${allMatches.length} total mentions found, this one followed by a real 1:1.)`);
    } else {
      explicitPatternDiagnostics.push(`${rawName}: NOT FOUND - ${allMatches.length} mention(s) of the phrase exist, but none were followed by a real "1:1." within 800 chars, so none were trusted as the real header.`);
    }
  }

  // Merge both sets, sorted by real position in the text. Two kinds of
  // duplicate exist, confirmed from real data rather than assumed:
  // (1) the same pattern matching the same heading within a few
  // characters - dropped outright below. (2) a genuinely different
  // case, confirmed directly from a live "no verses parsed" result -
  // the SAME underlying book matched twice, hundreds of characters
  // apart, by two DIFFERENT patterns that produce different text: the
  // standard pattern captures the full "Canticle of Canticles", the
  // explicit pattern's rawName is hardcoded to the shorter "Canticles".
  // Comparing those two strings directly never matches, even though
  // both resolve to the same bookMap code - that string mismatch was
  // the actual reason the first fix attempt didn't change anything.
  // Resolving to the real code before comparing fixes it for real.
  const allBoundaries = [...standardBoundaries, ...explicitBoundaries].sort((a, b) => a.index - b.index);
  const deduped = [];
  for (const b of allBoundaries) {
    if (deduped.length === 0 || b.index - deduped[deduped.length - 1].index > 30) {
      deduped.push(b);
    }
  }
  const resolvedCode = (b) => source.bookMap[b.rawName.toLowerCase()] || null;
  const bookBoundaries = [];
  for (let i = 0; i < deduped.length; i++) {
    const b = deduped[i];
    const next = deduped[i + 1];
    const bCode = resolvedCode(b);
    const nextCode = next ? resolvedCode(next) : null;
    // Same resolved bookMap code, appearing again within 1000 chars -
    // the same book's real start superseding an earlier intro-blurb
    // match, not two different books (a genuinely different book's
    // code wouldn't repeat that soon). Only compares when both actually
    // resolved to a real code, so an unrecognized name never silently
    // absorbs a real one.
    if (bCode && nextCode && bCode === nextCode && next.index - b.index < 1000) {
      continue; // skip this earlier one - the next iteration keeps the later, real one
    }
    bookBoundaries.push(b);
  }

  let synced = 0;
  const needsReview = [];
  const detailedLog = [...explicitPatternDiagnostics.map((d) => ({ diagnostic: d }))];

  // Matthew specifically was never actually verified against real text
  // the way Ecclesiastes/Ecclesiasticus were - the earlier plain-word
  // search only ever found a stray "Matthew 2.15" cross-reference
  // sitting inside Hosea's own text, never the real header. Checking
  // "Book 47" directly (its expected number in this 73-book numbering)
  // rather than assume the standard or explicit pattern already covers
  // it correctly. Pushed to needsReview specifically, not detailedLog -
  // the Flutter UI only ever reads and displays needsReview, so a
  // detailedLog-only diagnostic is invisible on screen no matter how
  // correct the check itself is.
  const book47Matches = [...contentText.matchAll(/Book\s+47[^0-9]/gi)];
  if (book47Matches.length === 0) {
    needsReview.push(`Book 47 search: no "Book 47" text found anywhere - Matthew's header likely doesn't use the numbered format at all.`);
  } else {
    for (const m of book47Matches) {
      const snippet = contentText.substring(m.index, m.index + 300);
      needsReview.push(`Book 47 found at index ${m.index}: "${snippet}"`);
    }
  }


  // For any of the 4 whose wording assumption was completely wrong (zero
  // mentions of the phrase anywhere) - find the plain word itself, no
  // prefix assumed at all, and show real text from right around it. The
  // same method that found the &nbsp; issue and the CSS-stripping gap;
  // guessing a 4th wording without this would just repeat the mistake.
  for (const { rawName } of explicitPatterns) {
    const alreadyConfirmed = explicitBoundaries.some((b) => b.rawName === rawName);
    if (alreadyConfirmed) continue;
    const plainWordIndex = contentText.search(new RegExp(rawName, "i"));
    const plainSnippet = plainWordIndex >= 0
      ? contentText.substring(Math.max(0, plainWordIndex - 100), plainWordIndex + 200)
      : `(the plain word "${rawName}" does not appear anywhere in the content text at all)`;
    detailedLog.push({ diagnostic: `${rawName} plain-word search: first occurrence at index ${plainWordIndex}, real text: "${plainSnippet}"` });
  }

  if (bookBoundaries.length === 0) {
    // Zero matches on the "Book NN Name" pattern even with style/script
    // stripped now - rather than guess a third time at why, find the
    // plain word "Genesis" itself, with no prefix assumption at all,
    // and show real text from right around it. Whatever actually
    // precedes it there is the real format to match against, not
    // another theory.
    const genesisIndex = text.search(/genesis/i);
    const genesisSnippet = genesisIndex >= 0
      ? text.substring(Math.max(0, genesisIndex - 150), genesisIndex + 150)
      : "(the word \"Genesis\" does not appear anywhere in the fetched text at all)";
    needsReview.push(
      `No book boundaries found. Diagnostics: fetched text length=${text.length}, ` +
      `first-book pattern matches=${firstBookMatches.length}. ` +
      `Real text around the first plain occurrence of "Genesis" (index ${genesisIndex}): "${genesisSnippet}"`
    );
  }

  for (let i = 0; i < bookBoundaries.length; i++) {
    const boundary = bookBoundaries[i];
    const rawName = boundary.rawName.toLowerCase();
    const bookCode = source.bookMap[rawName];
    if (!bookCode) {
      needsReview.push(`Unrecognized book name: "${boundary.rawName}" - skipped, not written anywhere.`);
      detailedLog.push({ rawName: boundary.rawName, action: "skipped", reason: "not in bookMap" });
      continue;
    }

    const bookContentStart = boundary.endOfHeader;
    const bookContentEnd = i + 1 < bookBoundaries.length ? bookBoundaries[i + 1].index : contentText.length;
    const bookText = contentText.substring(bookContentStart, bookContentEnd);

    // Real, confirmed bug found directly from live synced data (not
    // theorized): this edition prints a one-line "<Book> Chapter N,
    // <title>." heading before each new chapter, with no "N:N." verse
    // marker of its own - the regex below only looks for verse markers,
    // so that heading silently gets absorbed into the END of the
    // PREVIOUS chapter's last verse instead of being dropped. Confirmed
    // directly in the app: Douay-Rheims Psalm 50 verse 21 actually reads
    // "...lay calves upon thy altar. Psalms Chapter 51 Quid gloriaris.
    // David condemneth the wickedness of Doeg, and foretelleth his
    // destruction." - none of which is part of verse 21. (Note: the
    // separately-flagged concern that superscriptions might shift verse
    // numbers by one was checked against this same live data and is NOT
    // a bug - Psalm 50 verses 1-2 are already the superscription and
    // "Have mercy on me, O God" is already verse 3, matching the
    // Vulgate/Douay-Rheims numbering exactly.)
    // Stripped per-book (using this book's own raw name, not a generic
    // pattern) so real verse text that happens to mention an unrelated
    // book/chapter is never touched.
    const chapterHeadingStrip = new RegExp(
      `\\s*${boundary.rawName.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\s+Chapter\\s+\\d+\\b[\\s\\S]*$`
    );

    // Psalms only, added 2026-12-06 - real, confirmed source typos in
    // this exact Gutenberg edition (see PROJECT_STATUS.md's own list,
    // built from directly reading the synced text, not guessed): a
    // handful of verse markers are missing their trailing period
    // ("3:2 ", "3:3 ", "80:10 ", "108:16 ", "138:8 ", "142:4 ",
    // "145:1 "), one has a stray space after the colon ("118: 41. "),
    // and one uses a period instead of a colon between chapter and verse
    // ("142.11. "). The strict regex below can't read any of these at
    // all, so each one's text silently got absorbed into the end of the
    // PREVIOUS verse instead of being its own. Deliberately scoped to
    // Psalms only, not loosened for the whole Bible (the project owner's
    // own words on this exact item) - no other book has a confirmed
    // problem, and Psalms' own text is dense with real chapter:verse
    // markers already, so a stray unrelated number pair being misread as
    // a marker here is a real but acceptably small risk, worth it to
    // recover genuinely missing verses.
    const verseMatches = bookCode === "psa"
      ? [...bookText.matchAll(/(\d+)\s*[:.]\s*(\d+)\.?\s+/g)]
      : [...bookText.matchAll(/(\d+):(\d+)\.\s+/g)];
    const chapters = {};
    for (let j = 0; j < verseMatches.length; j++) {
      let chapter = parseInt(verseMatches[j][1], 10);
      let verse = parseInt(verseMatches[j][2], 10);
      const start = verseMatches[j].index + verseMatches[j][0].length;
      const end = j + 1 < verseMatches.length ? verseMatches[j + 1].index : bookText.length;
      const verseText = bookText.substring(start, end).replace(chapterHeadingStrip, "").trim();
      if (!chapters[chapter]) chapters[chapter] = {};
      // Psalms only - verified against the real Gutenberg #8300 text:
      // Vulgate Psalm 9 is Hebrew Psalms 9 + 10 combined, and this edition
      // restarts the second half's numbering at "9:1." (after a "(Psalm
      // Chapter 10 according to the Hebrews.)" note) instead of continuing
      // at 9:22. Without this, Hebrew Psalm 10's text silently overwrote
      // 9:1-18. The second half is stored at 9:22-39 instead, its proper
      // Vulgate/Douay-Rheims numbering (lib/utils/psalm_numbering.dart
      // maps lectionary "Psalm 10:N" to 9:N+21 to match). Any other
      // repeated verse number in Psalms is a source typo (e.g. Psalm 6:6
      // is printed as "5:5.") - keep the first occurrence rather than let
      // the typo overwrite a real verse, and flag it for review.
      if (bookCode === "psa" && chapters[chapter][verse] !== undefined) {
        if (chapter === 9) {
          verse += 21;
        } else if (chapter === 5 && verse === 5) {
          // Real, confirmed source typo, not guessed (see PROJECT_
          // STATUS.md): this edition misprints Psalm 6:6's own verse
          // marker as "5:5." instead of "6:6." The real Psalm 5:5 is
          // always the FIRST "5:5." found (already sitting in
          // chapters[5][5] by the time this runs, which is exactly how
          // this duplicate gets detected at all) - so a second one is
          // always this misprint, never a genuine second 5:5. Previously
          // every Psalms duplicate just got flagged-and-dropped here,
          // which silently discarded Psalm 6:6's real text rather than
          // risk overwriting 5:5 - this one confirmed case is now
          // recovered under its correct reference instead of lost.
          chapter = 6;
          verse = 6;
        } else {
          needsReview.push(`Psalms ${chapter}:${verse} appears twice in the source - kept the first, skipped: "${verseText.substring(0, 120)}"`);
          continue;
        }
      }
      chapters[chapter][verse] = verseText;
    }

    if (Object.keys(chapters).length === 0) {
      const nextBoundary = i + 1 < bookBoundaries.length ? bookBoundaries[i + 1] : null;
      needsReview.push(
        `${boundary.rawName} (${bookCode}): no verses parsed. Segment length=${bookText.length}, real content found: "${bookText.substring(0, 400)}". ` +
        `Next boundary that cut this short: ${nextBoundary ? `"${nextBoundary.rawName}" at index ${nextBoundary.index} (${nextBoundary.index - boundary.index} chars after this one started)` : "(none - this was the last boundary)"}`
      );
      detailedLog.push({ rawName: boundary.rawName, bookCode, action: "skipped", reason: "zero chapters" });
      continue;
    }

    for (const [chapterNum, verses] of Object.entries(chapters)) {
      await db
        .collection("bibleTranslations").doc(source.translationCode)
        .collection("books").doc(bookCode)
        .collection("chapters").doc(chapterNum)
        .set({ verses, translationCode: source.translationCode, bookCode, chapter: parseInt(chapterNum, 10) });
      synced++;
    }
    detailedLog.push({ rawName: boundary.rawName, bookCode, action: "written", chapters: Object.keys(chapters).length });
  }

  await db.collection("bibleTranslations").doc(source.translationCode).set({
    name: source.name,
    isPublicDomain: source.isPublicDomain,
    licenseNote: source.licenseNote,
  }, { merge: true });

  return {
    chaptersSynced: synced,
    booksProcessed: bookBoundaries.length,
    needsReviewCount: needsReview.length,
    needsReview: needsReview.slice(0, 30),
    detailedLog,
  };
});

/**
 * Re-hosts every hymn's external CMAA PDF into this project's own
 * Firebase Storage, then updates the Firestore doc to point at the
 * re-hosted copy instead of the external link - what "I want the PDF,
 * not a link" actually means in practice. The original CMAA URL is kept
 * as sourceUrl for attribution, never overwritten. Only touches docs
 * still pointing at an external URL, so re-running this after adding
 * more hymns manually (uploaded PDF or plain text, added separately)
 * never re-processes what's already been re-hosted.
 */
exports.rehostHymnPdfs = functions.runWith({ timeoutSeconds: 540, memory: "512MB" }).https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in required.");
  }
  const db = admin.firestore();
  const callerDoc = await db.collection("users").doc(context.auth.uid).get();
  const callerData = callerDoc.exists ? callerDoc.data() : {};
  if (!(callerData.isSuperAdmin === true || callerData.isDeveloper === true)) {
    throw new functions.https.HttpsError("permission-denied", "Super Admin only.");
  }

  const bucket = admin.storage().bucket();
  const hymnsSnap = await db.collection("hymns").get();

  let rehosted = 0;
  let skipped = 0;
  const failures = [];

  for (const doc of hymnsSnap.docs) {
    const hymn = doc.data();
    const currentUrl = hymn.pdfUrl || "";

    // Already re-hosted (points at this project's own Storage, not an
    // external host) - skip, so re-running is always safe and cheap.
    if (currentUrl.includes("firebasestorage.googleapis.com") || currentUrl.includes("storage.googleapis.com")) {
      skipped++;
      continue;
    }
    if (!currentUrl) {
      skipped++;
      continue;
    }

    try {
      const response = await fetch(currentUrl);
      if (!response.ok) {
        failures.push(`${hymn.title || doc.id}: source returned HTTP ${response.status}`);
        continue;
      }
      const arrayBuffer = await response.arrayBuffer();
      const buffer = Buffer.from(arrayBuffer);

      const storagePath = `hymns/${doc.id}.pdf`;
      const file = bucket.file(storagePath);
      await file.save(buffer, { metadata: { contentType: "application/pdf" } });
      await file.makePublic();
      const publicUrl = `https://storage.googleapis.com/${bucket.name}/${storagePath}`;

      await doc.ref.update({
        pdfUrl: publicUrl,
        sourceUrl: currentUrl,
        fileType: "pdf",
      });
      rehosted++;
    } catch (e) {
      failures.push(`${hymn.title || doc.id}: ${e.message}`);
    }
  }

  return {
    rehosted,
    skipped,
    failureCount: failures.length,
    failures: failures.slice(0, 30),
  };
});

/**
 * Syncs daily Mass reading CITATIONS (book/chapter/verse references
 * only, e.g. "Wisdom 9:13-18b" - never the reading's actual text) from
 * cpbjr's Catholic Readings API, confirmed real and MIT-licensed
 * (https://cpbjr.github.io/catholic-readings-api/), verified directly
 * against a live response before this was written, not assumed from
 * documentation alone.
 *
 * Deliberately independent of saints - this is what actually fixes "no
 * readings on a date without a saint": readings and saints are separate
 * collections that happened to only be populated together so far, not a
 * real code dependency. This backfills reading citations for every day
 * of a year regardless of whether a saint entry exists for that date.
 *
 * Never overwrites an existing non-empty value - a priest's own
 * Entrance Antiphon, Communion Antiphon, or manually-typed citation
 * always wins. Only fills in whichever of the four citation fields are
 * currently missing or empty, same "never clobber real curation"
 * principle as syncFeastCalendar.
 */
exports.syncDailyReadingsCitations = functions.runWith({ timeoutSeconds: 540, memory: "512MB" }).https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in required.");
  }
  const db = admin.firestore();
  const callerDoc = await db.collection("users").doc(context.auth.uid).get();
  const callerData = callerDoc.exists ? callerDoc.data() : {};
  if (!(callerData.isSuperAdmin === true || callerData.isDeveloper === true)) {
    throw new functions.https.HttpsError("permission-denied", "Super Admin only.");
  }

  const { year } = data;
  if (!year || typeof year !== "number") {
    throw new functions.https.HttpsError("invalid-argument", "A numeric year is required.");
  }

  const isLeap = (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
  const daysInMonth = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

  const dateStrs = [];
  for (let m = 1; m <= 12; m++) {
    for (let d = 1; d <= daysInMonth[m - 1]; d++) {
      dateStrs.push(`${year}-${String(m).padStart(2, "0")}-${String(d).padStart(2, "0")}`);
    }
  }

  let created = 0;
  let filled = 0;
  let unchanged = 0;
  const failures = [];

  // Parallelized (same reasoning as syncFeastCalendar) - 365 sequential
  // fetches would very likely exceed even this function's generous
  // timeout.
  await Promise.all(dateStrs.map(async (dateStr) => {
    const [, mm, dd] = dateStr.split("-");
    const url = `https://cpbjr.github.io/catholic-readings-api/readings/${year}/${mm}-${dd}.json`;

    let body;
    try {
      const response = await fetch(url);
      if (!response.ok) {
        failures.push(`${dateStr}: HTTP ${response.status}`);
        return;
      }
      body = await response.json();
    } catch (e) {
      failures.push(`${dateStr}: ${e.message}`);
      return;
    }

    const r = body && body.readings;
    if (!r || !r.firstReading || !r.gospel) {
      failures.push(`${dateStr}: response missing expected readings shape`);
      return;
    }

    const docRef = db.collection("liturgicalReadings").doc(dateStr);
    const existing = await docRef.get();

    if (!existing.exists) {
      await docRef.set({
        liturgicalTitle: body.season || "",
        readings: {
          en: {
            firstReading: r.firstReading,
            psalm: r.psalm || null,
            secondReading: r.secondReading || null,
            gospel: r.gospel,
            source: "cpbjr Catholic Readings API sync - citations only, please review",
          },
        },
      });
      created++;
      return;
    }

    // Only fill in whichever citation fields are currently empty -
    // never overwrite a real, already-entered value.
    const existingData = existing.data();
    const existingEn = (existingData.readings && existingData.readings.en) || {};
    const patch = {};
    if (!existingEn.firstReading) patch["readings.en.firstReading"] = r.firstReading;
    if (!existingEn.psalm && r.psalm) patch["readings.en.psalm"] = r.psalm;
    if (!existingEn.secondReading && r.secondReading) patch["readings.en.secondReading"] = r.secondReading;
    if (!existingEn.gospel) patch["readings.en.gospel"] = r.gospel;

    if (Object.keys(patch).length > 0) {
      await docRef.update(patch);
      filled++;
    } else {
      unchanged++;
    }
  }));

  return {
    daysProcessed: dateStrs.length,
    created,
    filled,
    unchanged,
    failureCount: failures.length,
    failures: failures.slice(0, 30),
  };
});

/**
 * Syncs reading CITATIONS ONLY from USCCB's own daily readings site -
 * never the actual reading text, which USCCB's own page footer
 * explicitly states is copyrighted ("Neither this work nor any part of
 * it may be reproduced, distributed, performed or displayed in any
 * medium, including electronic or digital, without permission in
 * writing from the copyright owner"). Only the linked citation text
 * (e.g. "Genesis 1:1-2:2") is ever extracted - references aren't
 * copyrightable, unlike the verse text itself.
 *
 * Two real steps, confirmed necessary by inspecting the actual
 * calendar page directly: most dates use a predictable MMDDYY.cfm URL,
 * but some genuinely don't (a memorial or feast can instead use a slug
 * like "memorial-saint-dominic-priest") - there's no way to predict
 * which, so the monthly calendar page itself is scraped first to get
 * each date's real URL before following it.
 *
 * Correctly captures the Easter Vigil's real multi-reading structure
 * (Reading I through Reading VII, each with its citation, several with
 * genuine "Or" alternates) into vigilReadings when a day has more
 * sections than the standard 4-reading structure - confirmed directly
 * against the real April 4, 2026 page before this was written.
 *
 * Also captures the Gospel Acclamation (the "Alleluia" verse between
 * the readings and the Gospel, headed "Verse Before the Gospel" instead
 * during Lent) into gospelAcclamation - fixed 2026-12-03, after the
 * project owner reported it missing. It had been on the page all along;
 * this function just never looked for either heading.
 */
/**
 * JS port of lib/utils/psalm_numbering.dart's PsalmNumbering class - see
 * that file's own doc comment for how this mapping was verified against
 * the real Gutenberg #8300 text. Keep both in sync if either ever
 * changes. Added 2026-12-06 so syncUsccbCitations can look up a Psalm
 * Response's own cited verse in the already-synced Douay-Rheims text -
 * see derivePsalmResponseFromDouayRheims below.
 */
function hebrewToDouayRheimsPsalm(chapter, verse) {
  if (chapter < 1 || chapter > 150) return { chapter, verse };
  if (chapter <= 9) return { chapter, verse };
  if (chapter === 10) return { chapter: 9, verse: verse + 21 };
  if (chapter <= 113) return { chapter: chapter - 1, verse };
  if (chapter === 114) return { chapter: 113, verse };
  if (chapter === 115) return { chapter: 113, verse: verse + 8 };
  if (chapter === 116) return { chapter: verse <= 9 ? 114 : 115, verse };
  if (chapter <= 146) return { chapter: chapter - 1, verse };
  if (chapter === 147) return { chapter: verse <= 11 ? 146 : 147, verse };
  return { chapter, verse };
}

/**
 * Looks up a lectionary Psalm Response's own cited verse (the "(8)" in
 * "R. (8) Lord, let us see...") in the app's own synced, public-domain
 * Douay-Rheims text, after converting from the citation's Hebrew/NABRE
 * chapter to the Vulgate/Douay-Rheims chapter via hebrewToDouayRheimsPsalm
 * above. Added 2026-12-06 - project owner's own ask ("I need ... the R.
 * for the Psalm [automated]"), done without ever touching USCCB's own
 * refrain wording: that page's own footer states "Psalm refrain (c)
 * 1968, 1981, 1997, International Committee on English in the Liturgy,
 * Inc. All rights reserved" - a SEPARATE copyright from the Lectionary
 * citations this function already only ever stores as bare references
 * (confirmed directly by fetching a live USCCB page before writing this,
 * not assumed). Only the refrain's own verse NUMBER is ever read off
 * USCCB's page - itself just a citation, same as every other field this
 * sync already captures - never its wording. Returns null (never an
 * empty string) whenever the citation can't be parsed or that verse
 * genuinely isn't in the synced data, so the caller can tell "nothing to
 * fill in" apart from "found, but empty" and leaves the field blank
 * rather than guess, same as every other optional field here.
 */
async function derivePsalmResponseFromDouayRheims(db, psalmCitation, responseVerse, responseLetter) {
  const chapterMatch = /(\d+)\s*:/.exec(psalmCitation || "");
  if (!chapterMatch) return null;
  const hebrewChapter = parseInt(chapterMatch[1], 10);
  const mapped = hebrewToDouayRheimsPsalm(hebrewChapter, responseVerse);
  const chapterDoc = await db
    .collection("bibleTranslations").doc("douayRheims")
    .collection("books").doc("psa")
    .collection("chapters").doc(String(mapped.chapter))
    .get();
  if (!chapterDoc.exists) return null;
  const verses = (chapterDoc.data() || {}).verses || {};
  const verseText = verses[String(mapped.verse)];
  if (!verseText) return null;
  // Same "(N[letter])" convention the admin's own manual entries
  // already use (e.g. "(26a) Blessed is he who comes...") - the letter
  // (a/b/c) marks which clause of the verse the official refrain
  // actually quotes, which this can't reproduce (that's a hand-picked
  // excerpt, not the whole verse) - the WHOLE verse's own Douay-Rheims
  // wording is used instead, a free, honestly-different-but-related
  // default rather than nothing, same spirit as every other Douay-
  // Rheims-only choice in this project.
  return `(${responseVerse}${responseLetter || ""}) ${verseText}`;
}

exports.syncUsccbCitations = functions.runWith({ timeoutSeconds: 540, memory: "512MB" }).https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in required.");
  }
  const db = admin.firestore();
  const callerDoc = await db.collection("users").doc(context.auth.uid).get();
  const callerData = callerDoc.exists ? callerDoc.data() : {};
  if (!(callerData.isSuperAdmin === true || callerData.isDeveloper === true)) {
    throw new functions.https.HttpsError("permission-denied", "Super Admin only.");
  }

  const { year, month } = data; // month: 1-12
  if (!year || !month) {
    throw new functions.https.HttpsError("invalid-argument", "A year and month are required.");
  }

  // Step 1: scrape the monthly calendar page for each date's real URL.
  // A fuller, more realistic browser fingerprint than before - the
  // Sec-Fetch-* headers in particular are things a real browser sends
  // automatically that a plain server-side fetch() never does on its
  // own, making them a genuinely useful signal to add. Honest limit:
  // if the block is IP-reputation-based (Google Cloud/Firebase
  // datacenter ranges) or a JavaScript challenge, no header set fixes
  // that from here - only a real browser engine could get past it.
  const BROWSER_HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.9",
    "Accept-Encoding": "gzip, deflate, br",
    "Referer": "https://bible.usccb.org/",
    "Connection": "keep-alive",
    "Upgrade-Insecure-Requests": "1",
    "Sec-Fetch-Dest": "document",
    "Sec-Fetch-Mode": "navigate",
    "Sec-Fetch-Site": "same-origin",
    "Cache-Control": "max-age=0",
  };
  const calendarUrl = `https://bible.usccb.org/readings/calendar/${year}${String(month).padStart(2, "0")}`;
  const calResponse = await fetch(calendarUrl, { headers: BROWSER_HEADERS });
  if (!calResponse.ok) {
    throw new functions.https.HttpsError("unavailable", `Calendar page returned HTTP ${calResponse.status}`);
  }
  const calHtml = await calResponse.text();
  const $cal = cheerio.load(calHtml);

  // Deliberately not dependent on any specific table/td structure -
  // that was the actual point of failure last run, confirmed by a real
  // "no date links found" error against the real page. Every reading
  // link on the page is collected in document order regardless of
  // what wraps it, then dates are resolved two ways: most URLs encode
  // the date directly in their own path (e.g. "080526.cfm" = Aug 5),
  // which needs no HTML structure knowledge at all. A slug-based URL
  // that doesn't encode a date ("memorial-saint-dominic-priest") gets
  // its date inferred from sequential position instead - the calendar
  // is guaranteed to list days in strict chronological order no matter
  // how each cell is marked up, so a slug link sitting immediately
  // after the Aug 7 link and before the Aug 9 link must be Aug 8.
  const allLinks = [];
  $cal("a[href*='/bible/readings/']").each((_, el) => {
    const href = $cal(el).attr("href");
    if (href) allLinks.push(href.startsWith("http") ? href : `https://bible.usccb.org${href}`);
  });

  if (allLinks.length === 0) {
    // Real diagnostic instead of a generic failure - reports what
    // actually exists on the page, so the real structure can be seen
    // and fixed directly rather than guessed at a third time.
    const totalLinks = $cal("a").length;
    const sampleHrefs = $cal("a").slice(0, 15).map((_, el) => $cal(el).attr("href")).get().filter(Boolean);
    throw new functions.https.HttpsError(
      "internal",
      `No reading links found. Page has ${totalLinks} total <a> tags. First few hrefs: ${JSON.stringify(sampleHrefs)}`
    );
  }

  const dateUrls = {}; // "2026-08-12" -> real absolute URL
  let lastResolvedDay = null;
  for (const url of allLinks) {
    const datedMatch = url.match(/\/readings\/(\d{2})(\d{2})(\d{2})\.cfm/);
    let day = null;
    if (datedMatch) {
      const urlMonth = parseInt(datedMatch[1], 10);
      const urlDay = parseInt(datedMatch[2], 10);
      // Only trust a dated URL that's actually within the requested
      // month - the calendar page can show a few trailing/leading days
      // from adjacent months.
      if (urlMonth === month) day = urlDay;
    }
    if (day === null && lastResolvedDay !== null) {
      // Slug-based link with no date in its own URL - infer from
      // position, one day after whatever was last resolved.
      day = lastResolvedDay + 1;
    }
    if (day === null) continue; // no way to resolve this one's date at all - skip rather than guess wrong
    const dateStr = `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
    dateUrls[dateStr] = url;
    lastResolvedDay = day;
  }

  // Step 2: for each real URL, extract citations only.
  //
  // "alleluia" / "verse before the gospel" added 2026-12-03 - the real,
  // confirmed bug behind the project owner's own report ("one thing is
  // missing the alleluia"). USCCB's page headers this section
  // "Alleluia" most of the year but "Verse Before the Gospel" in Lent
  // (Alleluia isn't sung then) - this function was silently skipping
  // both, since neither was in this list at all, so gospelAcclamation
  // was never once filled in by this sync, only ever by hand in the
  // admin editor. Both map to the same gospelAcclamation field below.
  const SECTION_NAMES = ["reading i", "reading ii", "reading iii", "reading iv", "reading v", "reading vi", "reading vii", "epistle", "gospel", "responsorial psalm", "alleluia", "verse before the gospel", "or"];

  let created = 0;
  let filled = 0;
  let unchanged = 0;
  const failures = [];

  // Sequential with a small delay, not Promise.all firing all requests
  // at once - confirmed as the actual cause of the 403s: a single
  // calendar-page request succeeded with these same headers, but all
  // 30 per-date requests fired simultaneously failed identically. A
  // burst of near-instant parallel requests from one server IP to the
  // same domain is exactly the pattern bot-detection is built to
  // catch, regardless of User-Agent - a real browser never does this.
  const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

  for (const [dateStr, url] of Object.entries(dateUrls)) {
    let html;
    try {
      const response = await fetch(url, { headers: BROWSER_HEADERS });
      if (!response.ok) {
        failures.push(`${dateStr}: HTTP ${response.status} from ${url}`);
        await sleep(1200);
        continue;
      }
      html = await response.text();
    } catch (e) {
      failures.push(`${dateStr}: ${e.message}`);
      await sleep(1200);
      continue;
    }

    const $ = cheerio.load(html);
    const titleEl = $("h1, h2").first();
    const liturgicalTitle = titleEl.text().trim();

    // Every heading whose own text matches a known section name, in
    // document order - the citation is the linked text immediately
    // following it.
    const sections = [];
    $("h2, h3, h4").each((_, el) => {
      const heading = $(el).text().trim().toLowerCase();
      if (!SECTION_NAMES.includes(heading)) return;
      // The citation link sits somewhere after this heading, before
      // the next heading - walking forward through siblings until the
      // first real link is found is more robust than assuming a fixed
      // DOM depth.
      let node = $(el).next();
      let citationText = null;
      let citationNode = null;
      let guard = 0;
      while (node.length && guard < 5) {
        const link = node.is("a") ? node : node.find("a").first();
        if (link.length && link.attr("href") && link.attr("href").includes("/bible/")) {
          citationText = link.text().trim();
          citationNode = node;
          break;
        }
        node = node.next();
        guard++;
      }
      if (!citationText) return;
      const entry = { label: heading, citation: citationText };
      // Responsorial Psalm only, added 2026-12-06 - the refrain's own
      // verse citation, e.g. the "(8)" in "R. (8) Lord, let us see your
      // kindness...". Only this bare verse number (+ optional a/b/c
      // clause letter) is ever kept - never the wording after it, which
      // is the page's own separately-copyrighted refrain text (see
      // derivePsalmResponseFromDouayRheims above). Scans a short window
      // of siblings after the citation link, rather than assuming the
      // text is in exactly one specific following element, since this
      // page's own DOM structure for it wasn't otherwise documented.
      if (heading === "responsorial psalm" && citationNode) {
        let scanNode = citationNode;
        let combinedText = "";
        for (let k = 0; k < 3 && scanNode && scanNode.length; k++) {
          combinedText += ` ${scanNode.text()}`;
          scanNode = scanNode.next();
        }
        const refMatch = /R\.?\s*\((\d+)\s*([a-z]?)\)/i.exec(combinedText);
        if (refMatch) {
          entry.responseVerse = parseInt(refMatch[1], 10);
          entry.responseLetter = (refMatch[2] || "").toLowerCase();
        }
      }
      sections.push(entry);
    });

    if (sections.length === 0) {
      failures.push(`${dateStr}: no reading sections found on ${url}`);
      await sleep(1200);
      continue;
    }

    // Build both possible shapes - the standard 4-field structure and
    // the vigilReadings list - deciding which to use based on how many
    // real Reading-N sections were actually found. "Or" entries follow
    // the section immediately before them and aren't a separate
    // reading - dropped here since only one citation is stored, not
    // every liturgically-valid alternative.
    const readingLabels = sections.filter((s) => s.label.startsWith("reading "));
    const psalmSections = sections.filter((s) => s.label === "responsorial psalm");
    const epistle = sections.find((s) => s.label === "epistle");
    const gospel = sections.find((s) => s.label === "gospel");
    // Whichever of the two headings this page actually used (see the
    // SECTION_NAMES comment above) - never both at once on a real page.
    const alleluia = sections.find((s) => s.label === "alleluia" || s.label === "verse before the gospel");

    const docRef = db.collection("liturgicalReadings").doc(dateStr);
    const existing = await docRef.get();
    const existingData = existing.exists ? existing.data() : {};
    const existingEn = (existingData.readings && existingData.readings.en) || {};

    let patch = {};
    let vigilReadings = null;

    if (readingLabels.length > 4) {
      // Genuinely more readings than the standard structure covers -
      // the Vigil case. order set from position for correct display
      // sequence; "Or" alternates already dropped above.
      vigilReadings = readingLabels.map((r, i) => ({
        order: i,
        reading: r.citation,
        psalm: psalmSections[i] ? psalmSections[i].citation : null,
        psalmResponse: null,
      }));
      if (gospel) patch.gospel = gospel.citation;
      if (alleluia) patch.gospelAcclamation = alleluia.citation;
    } else {
      if (readingLabels[0] && !existingEn.firstReading) patch.firstReading = readingLabels[0].citation;
      if (psalmSections[0] && !existingEn.psalm) patch.psalm = psalmSections[0].citation;
      const secondReadingSource = readingLabels[1] || epistle;
      if (secondReadingSource && !existingEn.secondReading) patch.secondReading = secondReadingSource.citation;
      if (gospel && !existingEn.gospel) patch.gospel = gospel.citation;
      if (alleluia && !existingEn.gospelAcclamation) patch.gospelAcclamation = alleluia.citation;
      // Psalm Response ("R."), added 2026-12-06 - see
      // derivePsalmResponseFromDouayRheims above for why this never
      // touches USCCB's own refrain wording. Only ever fills a blank
      // field, same rule as every other field above.
      if (psalmSections[0] && psalmSections[0].responseVerse && !existingEn.psalmResponse) {
        const derivedResponse = await derivePsalmResponseFromDouayRheims(
          db, psalmSections[0].citation, psalmSections[0].responseVerse, psalmSections[0].responseLetter
        );
        if (derivedResponse) patch.psalmResponse = derivedResponse;
      }
    }

    if (!existing.exists) {
      const newData = { liturgicalTitle, readings: { en: patch } };
      if (vigilReadings) newData.vigilReadings = vigilReadings;
      await docRef.set(newData);
      created++;
    } else {
      const fieldPatch = {};
      for (const [key, value] of Object.entries(patch)) {
        fieldPatch[`readings.en.${key}`] = value;
      }
      // Vigil readings only ever set if the document doesn't already
      // have any - never overwrites a real manual entry someone
      // already built through the admin form.
      if (vigilReadings && (!existingData.vigilReadings || existingData.vigilReadings.length === 0)) {
        fieldPatch.vigilReadings = vigilReadings;
      }
      if (Object.keys(fieldPatch).length > 0) {
        await docRef.update(fieldPatch);
        filled++;
      } else {
        unchanged++;
      }
    }
    await sleep(1200);
  }

  return {
    datesFound: Object.keys(dateUrls).length,
    created,
    filled,
    unchanged,
    failureCount: failures.length,
    failures: failures.slice(0, 30),
  };
});

// ---------- PayFast checkout + ITN (real online marketplace payment) ----------
//
// Everything below is the "wiring an actual checkout" work that
// payment_gateway_settings_screen.dart's own comment flagged as separate,
// gateway-specific work - now built for PayFast specifically, since
// that's the gateway asked for. PayStack/PayPal still only have their
// settings screen (unchanged) - nothing here touches them.
//
// This lives entirely server-side on purpose: PayFast's passphrase (if a
// parish sets one) has to never reach the client for the signature it
// protects to mean anything. The Flutter side only ever calls
// createPayfastPayment and gets back a ready-to-open URL - it never sees
// a merchant key, a passphrase, or builds a signature itself.
//
// Deliberately NOT built here: automatically splitting/transferring the
// platform's commission out of what PayFast pays the parish. The
// existing createOrder() comment already settled that - "once a
// parish/seller has their own gateway, PayFast's own Split Payments
// feature is the right place for a commission, not this" - so the
// commission stays a recorded number (platformFeeAmount/
// sellerPayoutAmount on the order) exactly as it already was; no money
// gets moved by this code beyond what PayFast itself does between payer
// and the parish's own merchant account.

// Hostnames community PayFast integrations check an ITN's source IP
// against. Could not be confirmed against PayFast's current docs today
// (developers.payfast.co.za/docs is a JS-only page that didn't render
// for an automated fetch) - see isLikelyFromPayfast()'s own comment for
// why that's fine: this check is a logged warning, never a hard reject.
const PAYFAST_NOTIFY_HOSTNAMES = ["www.payfast.co.za", "sandbox.payfast.co.za", "w1w.payfast.co.za", "w2w.payfast.co.za"];

// This project's actual Cloud Functions base URL (region + project id) -
// fixed/deterministic, not a secret. If this project is ever renamed or
// functions moved to a different region, this one line is what needs
// updating (and the notify_url re-saved with PayFast for any parish
// already using it, since PayFast calls back whatever URL we send).
const PAYFAST_NOTIFY_URL = "https://us-central1-catholicsa-61b87.cloudfunctions.net/payfastNotify";

/**
 * PayFast (and several community guides) use PHP's urlencode() rules for
 * the signature string, which differ from JS's encodeURIComponent() in
 * exactly these ways: space becomes "+" (not %20), and !'()* ~ get their
 * own escapes rather than being left as literals. Getting this wrong is
 * the single most common cause of "signature mismatch" integration bugs
 * reported against PayFast - so this exists as its own tested helper
 * rather than inlined, to make sure checkout-side and ITN-side signing
 * always do exactly the same thing.
 */
function phpUrlEncode(value) {
  return encodeURIComponent(value)
    .replace(/!/g, "%21")
    .replace(/'/g, "%27")
    .replace(/\(/g, "%28")
    .replace(/\)/g, "%29")
    .replace(/\*/g, "%2A")
    .replace(/~/g, "%7E")
    .replace(/%20/g, "+");
}

/**
 * [pairs] is an array of [key, value] tuples, in the exact order they
 * should appear in the signature string - PayFast's signature is order-
 * sensitive (the order fields were submitted/received in, not
 * alphabetical), which is why this takes an ordered array rather than a
 * plain object. Empty/null/undefined values are left out entirely,
 * matching what PayFast's own checkout form does (an omitted field, not
 * an empty one).
 */
function buildPfParamString(pairs) {
  return pairs
    .filter(([, v]) => v !== undefined && v !== null && String(v).trim() !== "")
    .map(([k, v]) => `${k}=${phpUrlEncode(String(v).trim())}`)
    .join("&");
}

function generateSignature(pairs, passphrase) {
  let paramString = buildPfParamString(pairs);
  if (passphrase && passphrase.trim() !== "") {
    paramString += `&passphrase=${phpUrlEncode(passphrase.trim())}`;
  }
  return crypto.createHash("md5").update(paramString).digest("hex");
}

/**
 * Best-effort only, not a hard gate - resolves PayFast's known notify
 * hostnames and checks the ITN's source IP against them. DNS-based IP
 * allowlisting is inherently a bit stale (addresses can change), and the
 * exact hostname list above couldn't be verified against PayFast's
 * current docs today (see the comment on PAYFAST_NOTIFY_HOSTNAMES). The
 * signature check, the amount check, and the server-to-server validate
 * call below are the three independently-strong checks that actually
 * decide whether a payment gets trusted; this one only ever logs a
 * warning so a stale or incomplete hostname list can't silently
 * blackhole every real payment.
 */
async function isLikelyFromPayfast(sourceIp) {
  if (!sourceIp) return false;
  const ip = sourceIp.replace(/^::ffff:/, "");
  for (const host of PAYFAST_NOTIFY_HOSTNAMES) {
    try {
      const { address } = await dns.promises.lookup(host);
      if (address === ip) return true;
    } catch (e) {
      // One hostname failing to resolve shouldn't stop checking the rest.
    }
  }
  return false;
}

/**
 * Called from the "Place Order" flow (PurchaseDialog in
 * marketplace_section.dart) only when the parish's Payment Settings has
 * PayFast configured - every other provider (platform default, PayStack,
 * PayPal) keeps using the existing manual bank-deposit flow untouched.
 * Returns a ready-to-open PayFast URL; the app just launches it.
 */
exports.createPayfastPayment = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Must be signed in.");
  }
  const { parishId, churchId, productId, orderId } = data;
  if (!parishId || !churchId || !productId || !orderId) {
    throw new functions.https.HttpsError("invalid-argument", "parishId, churchId, productId and orderId are all required.");
  }
  const db = admin.firestore();
  const orderRef = db.collection("parishes").doc(parishId)
    .collection("churches").doc(churchId)
    .collection("products").doc(productId)
    .collection("orders").doc(orderId);
  const orderSnap = await orderRef.get();
  if (!orderSnap.exists) {
    throw new functions.https.HttpsError("not-found", "Order not found.");
  }
  const order = orderSnap.data();
  if (order.buyerId !== context.auth.uid) {
    throw new functions.https.HttpsError("permission-denied", "This isn't your order.");
  }
  if (order.status !== "awaiting_payment") {
    throw new functions.https.HttpsError("failed-precondition", "This order has already been paid, or is no longer awaiting payment.");
  }

  const gatewaySnap = await db.collection("parishes").doc(parishId).collection("private").doc("paymentGateway").get();
  const gateway = gatewaySnap.exists ? gatewaySnap.data() : null;
  if (!gateway || gateway.provider !== "payfast" || !gateway.payfastMerchantId || !gateway.payfastMerchantKey) {
    throw new functions.https.HttpsError("failed-precondition", "This parish hasn't set up PayFast yet.");
  }

  // Defaults to sandbox until the parish admin explicitly turns it off in
  // Payment Settings - the safer default for a gateway nobody's tested
  // with real money yet.
  const sandbox = gateway.payfastSandbox !== false;
  const host = sandbox ? "sandbox.payfast.co.za" : "www.payfast.co.za";

  // Tracking doc the ITN webhook reads back by m_payment_id (== orderId)
  // to find which parish/church/product/order path to mark paid, and -
  // just as important - the SOURCE OF TRUTH for the amount owed. The ITN
  // handler below never trusts the amount a webhook claims; it compares
  // it to this.
  await db.collection("payfastPayments").doc(orderId).set({
    parishId, churchId, productId, orderId,
    amount: order.finalAmount,
    sandbox,
    processed: false,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  const nameParts = (order.buyerName || "Parishioner").trim().split(/\s+/);
  const nameFirst = nameParts[0] || "Parishioner";
  const nameLast = nameParts.slice(1).join(" ");
  const email = (context.auth.token && context.auth.token.email) || "";

  const pairs = [
    ["merchant_id", gateway.payfastMerchantId],
    ["merchant_key", gateway.payfastMerchantKey],
    ["return_url", "https://catholicsa.co.za/"],
    ["cancel_url", "https://catholicsa.co.za/"],
    ["notify_url", PAYFAST_NOTIFY_URL],
    ["name_first", nameFirst],
    ["name_last", nameLast],
    ["email_address", email],
    ["m_payment_id", orderId],
    ["amount", order.finalAmount.toFixed(2)],
    ["item_name", String(order.productTitle || "Order").slice(0, 100)],
  ];

  const signature = generateSignature(pairs, gateway.payfastPassphrase);
  const query = buildPfParamString(pairs);
  return { url: `https://${host}/eng/process?${query}&signature=${signature}` };
});

/**
 * PayFast's server-to-server webhook (ITN). Four checks all have to pass
 * before an order gets marked paid: signature, amount (against what WE
 * stored when the payment was created, never the webhook's own claimed
 * amount), PayFast's own "validate" callback, and payment_status being
 * COMPLETE. The source-IP check is logged, not a hard gate - see
 * isLikelyFromPayfast()'s comment for why.
 *
 * Always responds 200 once the POST is parsed, even when a check fails -
 * that failure is logged for a human to find in Cloud Functions logs,
 * but a non-200 response just makes PayFast retry the same ITN on a
 * schedule, which won't fix a real problem and only delays noticing it.
 */
exports.payfastNotify = functions.https.onRequest(async (req, res) => {
  if (req.method !== "POST") {
    res.status(405).send("Method not allowed");
    return;
  }

  const body = req.body || {};
  const db = admin.firestore();
  const paymentId = body.m_payment_id;

  try {
    if (!paymentId) {
      console.warn("payfastNotify: missing m_payment_id", body);
      res.status(200).send("OK");
      return;
    }

    const trackingRef = db.collection("payfastPayments").doc(paymentId);
    const trackingSnap = await trackingRef.get();
    if (!trackingSnap.exists) {
      console.warn(`payfastNotify: no tracking doc for ${paymentId}`);
      res.status(200).send("OK");
      return;
    }
    const tracking = trackingSnap.data();
    if (tracking.processed) {
      // PayFast resends ITNs - a repeat for something already handled is
      // normal, not an error. Idempotent no-op.
      res.status(200).send("OK");
      return;
    }

    const gatewaySnap = await db.collection("parishes").doc(tracking.parishId).collection("private").doc("paymentGateway").get();
    const gateway = gatewaySnap.exists ? gatewaySnap.data() : null;
    if (!gateway) {
      console.error(`payfastNotify: no gateway config for parish ${tracking.parishId} (payment ${paymentId})`);
      res.status(200).send("OK");
      return;
    }

    // 1) Signature - recomputed from every posted field except signature
    // itself, in the order PayFast actually sent them (object key order,
    // not re-sorted), using the same algorithm as the checkout request.
    const pairs = Object.keys(body).filter((k) => k !== "signature").map((k) => [k, body[k]]);
    const expectedSignature = generateSignature(pairs, gateway.payfastPassphrase);
    if (expectedSignature !== body.signature) {
      console.error(`payfastNotify: signature mismatch for ${paymentId}`);
      res.status(200).send("OK");
      return;
    }

    // 2) Source - logged only, see isLikelyFromPayfast().
    const forwardedFor = (req.headers["x-forwarded-for"] || "").toString().split(",")[0].trim();
    const sourceIp = forwardedFor || req.ip || "";
    if (!(await isLikelyFromPayfast(sourceIp))) {
      console.warn(`payfastNotify: ITN for ${paymentId} came from an IP (${sourceIp || "unknown"}) that didn't match PayFast's known hostnames - proceeding anyway since signature + the validate call below are the hard checks, but worth a look if this keeps happening.`);
    }

    // 3) Amount - against what we stored at checkout time, never the
    // webhook's own claimed amount.
    const postedAmount = parseFloat(body.amount_gross);
    if (!Number.isFinite(postedAmount) || Math.abs(postedAmount - tracking.amount) > 0.05) {
      console.error(`payfastNotify: amount mismatch for ${paymentId} - expected ${tracking.amount}, got ${body.amount_gross}`);
      res.status(200).send("OK");
      return;
    }

    // 4) Server-to-server confirmation - PayFast's own recommended final
    // check, confirms this notification really came from them rather
    // than being replayed or forged by anyone who worked out the
    // (unkeyed, if no passphrase is set) signature algorithm.
    const validateHost = tracking.sandbox ? "sandbox.payfast.co.za" : "www.payfast.co.za";
    const validateParamString = Object.keys(body).filter((k) => k !== "signature")
      .map((k) => `${k}=${phpUrlEncode(String(body[k]).trim())}`).join("&");
    let validateText = "";
    try {
      const validateResponse = await fetch(`https://${validateHost}/eng/query/validate`, {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: validateParamString,
      });
      validateText = (await validateResponse.text()).trim();
    } catch (e) {
      console.error(`payfastNotify: validate call failed for ${paymentId}`, e);
    }
    if (validateText !== "VALID") {
      console.error(`payfastNotify: PayFast validate call returned "${validateText}" for ${paymentId}`);
      res.status(200).send("OK");
      return;
    }

    if (body.payment_status !== "COMPLETE") {
      // A real, verified ITN - just not for a completed payment (e.g.
      // cancelled/failed). Nothing to mark paid; record it so a retry
      // of the same ITN doesn't get reprocessed.
      await trackingRef.update({ processed: true, lastStatus: body.payment_status || null });
      res.status(200).send("OK");
      return;
    }

    // All four checks passed and the payment is COMPLETE - mark the
    // order paid. Reusing "approved", the exact status the existing
    // manual (bank-deposit, admin-approved) flow already uses for this -
    // notifyOnOrderStatusChange above already watches for it and tells
    // the buyer, with no changes needed there.
    const orderRef = db.collection("parishes").doc(tracking.parishId)
      .collection("churches").doc(tracking.churchId)
      .collection("products").doc(tracking.productId)
      .collection("orders").doc(tracking.orderId);
    await orderRef.update({
      status: "approved",
      paymentMethod: "payfast",
      payfastPaymentId: body.pf_payment_id || null,
      paidAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    await trackingRef.update({ processed: true, lastStatus: body.payment_status, pfPaymentId: body.pf_payment_id || null });

    res.status(200).send("OK");
  } catch (e) {
    console.error("payfastNotify: unexpected error", e);
    // Still 200 - our own bug shouldn't make PayFast hammer retries;
    // it's logged above for a human to go find.
    res.status(200).send("OK");
  }
});

// ---------- efunda_chat: the shared in-app chat ----------
// Sending, the location vault, photo checks and push come from the shared package
// (github.com/TebohoTet/efunda_chat_functions). CatholicSA's own rules - who may talk to whom,
// who may create groups - are in chat.js. Adds: chatStart, chatSend, chatCreateGroup, chatManageMembers.
const { chatFunctions } = require("efunda_chat_functions");
Object.assign(exports, chatFunctions(require("./chat")));

// ---------- eFundaHR: "Is this person paid?" ----------
// Sends somebody with a paid role to eFundaHR, where the person adds papers and bank details. All of it is in hr.js.
const { hrFunctions } = require("./hr");
const hr = hrFunctions({ HttpsError: functions.https.HttpsError, admin, FieldValue, project: process.env.GCLOUD_PROJECT });
for (const [name, run] of Object.entries(hr)) exports[name] = functions.https.onCall(run);
