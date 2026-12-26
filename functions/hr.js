// CatholicSA's side of eFundaHR: "Is this person paid?"
//
// A Super Admin gives somebody a role in a parish. When that person is paid, this file sends the name, the email address
// and the role to eFundaHR, where the person adds ID, papers and bank details. None of that ever comes back here.
//
// Each eFundaHR business has its own key, and a parish can be its own employer. So the keys are not one shared secret but
// documents in hrConnections, which firestore.rules gives to nobody (there is no rule for them, and no rule means closed).
//   hrConnections/platform        CatholicSA itself
//   hrConnections/parish_{id}     one parish
//   hrPeople/{connection}_{uid}   who was sent, for which roles, and how far they are
// The API is described on https://efundahr-dev-developer.web.app/api/overview

// The live app never talks to the test system, or the other way around.
const HR_PROJECT = { "catholicsa-61b87": "efundahr-prod", "catholicsa-dev": "efundahr-dev" };
const WORKER_TYPES = ["employee", "contractor", "clergy_volunteer"];
const ROLE_NAMES = { priest: "Priest", deacon: "Deacon", secretary: "Secretary" };
const ID = /^[A-Za-z0-9_-]{1,128}$/;
const KEY = /^efhr_[A-Za-z0-9_-]{10,300}$/;
const HOUR = 3600 * 1000;

/** HttpsError, admin (with firestore() and auth()), fetch and project come in from outside, so that hr.test.js can run it without a server. */
function hrFunctions({ HttpsError, admin, FieldValue, fetchFn = fetch, project, now = Date.now }) {
  const fail = (code, message) => {
    throw new HttpsError(code, message);
  };
  const db = () => admin.firestore();
  const connRef = (id) => db().collection("hrConnections").doc(id);
  const personRef = (conn, uid) => db().collection("hrPeople").doc(`${conn}_${uid}`);
  const idOf = (v, name) => (typeof v === "string" && ID.test(v) ? v : fail("invalid-argument", `${name} is missing.`));
  const text = (v, name, max) => {
    const s = typeof v === "string" ? v.trim().replace(/\s+/g, " ") : "";
    return s && s.length <= max ? s : fail("invalid-argument", `${name} is missing, or too long.`);
  };
  const parishConn = (parishId) => `parish_${parishId}`;

  async function call(key, method, path, body) {
    const hr = HR_PROJECT[project];
    if (!hr) fail("failed-precondition", "eFundaHR only works on the test site and the live site.");
    let res, answer;
    try {
      res = await fetchFn(`https://africa-south1-${hr}.cloudfunctions.net/api/v1${path}`, {
        method,
        headers: { Authorization: `Bearer ${key}`, ...(body ? { "Content-Type": "application/json" } : {}) },
        ...(body ? { body: JSON.stringify(body) } : {}),
        signal: AbortSignal.timeout(10000),
      });
      answer = await res.json();
    } catch (e) {
      // Never the key or the person in a log.
      console.error("eFundaHR not reached", method, path.split("?")[0], String(e && e.name));
      fail("unavailable", "eFundaHR could not be reached. Try again later.");
    }
    if (res.ok) return answer;
    const message = (answer && answer.error && answer.error.message) || "Something went wrong.";
    if (res.status === 401) fail("failed-precondition", "eFundaHR does not accept this key. Make a new one there, under Connected apps.");
    if (res.status === 404) return null;
    return fail(res.status >= 500 ? "unavailable" : "failed-precondition", `eFundaHR: ${message}`);
  }

  async function superAdmin(context) {
    if (!context.auth) fail("unauthenticated", "Sign in first.");
    const u = (await db().collection("users").doc(context.auth.uid).get()).data();
    // The same as isSuperAdmin() in firestore.rules.
    if (!u || (u.isSuperAdmin !== true && u.isDeveloper !== true)) fail("permission-denied", "Only a Super Admin can do this.");
    return context.auth;
  }
  // In auditLogs, but written by the server, so it is also there when the app closes too early.
  const audit = (by, action, targetId, detail) =>
    db().collection("auditLogs").add({ actorUid: by.uid, actorEmail: (by.token && by.token.email) || null, action, targetId, targetPath: null, detail, pageRoute: "/super-admin/roles", timestamp: FieldValue.serverTimestamp() });

  /** What this app keeps about somebody in eFundaHR: only how far they are. */
  const viewOf = (a) => ({ status: a.status, ready: a.ready === true, forPerson: a.forPerson || 0, forBusiness: a.forBusiness || 0, invited: a.invited === true, link: a.link || null });

  /** Which employers are connected, and who of this parish was sent. */
  async function hrStatus(data, context) {
    await superAdmin(context);
    const parishId = idOf(data && data.parishId, "The parish");
    const connections = [];
    for (const [id, own] of [[parishConn(parishId), true], ["platform", false]]) {
      const c = (await connRef(id).get()).data();
      if (c) connections.push({ id, own, business: c.business, last4: c.key.slice(-4) });
    }
    const found = await db().collection("hrPeople").where("parishes", "array-contains", parishId).get();
    const people = {};
    for (const d of found.docs) {
      const p = d.data();
      if (connections.some((c) => c.id === p.conn)) people[p.uid] = { conn: p.conn, business: p.business, ...p.view };
    }
    return { connections, people };
  }

  /** Saves the key of an employer, after eFundaHR said which business it belongs to. */
  async function hrConnect(data, context) {
    const by = await superAdmin(context);
    const parishId = data && data.parishId ? idOf(data.parishId, "The parish") : null;
    const key = String((data && data.key) || "").trim();
    if (!KEY.test(key)) fail("invalid-argument", "A key of eFundaHR starts with efhr_. Copy all of it.");
    if (parishId && !(await db().collection("parishes").doc(parishId).get()).exists) fail("not-found", "This parish does not exist.");
    const id = parishId ? parishConn(parishId) : "platform";
    const b = await call(key, "GET", "/business");
    if (!b) fail("failed-precondition", "eFundaHR is too old for this. Update eFundaHR first.");
    if (b.app !== "catholicsa") fail("failed-precondition", "This key was made for another app. In eFundaHR, choose CatholicSA as the app.");
    await connRef(id).set({ key, business: b.name, savedBy: by.uid, savedAt: FieldValue.serverTimestamp() });
    await audit(by, "hr.connect", id, b.name);
    return { business: b.name };
  }
  async function hrDisconnect(data, context) {
    const by = await superAdmin(context);
    const id = idOf(data && data.conn, "The connection");
    const c = (await connRef(id).get()).data();
    if (!c) fail("not-found", "This is not connected.");
    await connRef(id).delete();
    await audit(by, "hr.disconnect", id, c.business);
    return { ok: true };
  }

  /** "Yes, this person is paid". Sending twice is safe: eFundaHR keeps one record for each person. */
  async function hrSend(data, context) {
    const by = await superAdmin(context);
    const [uid, parishId, conn] = [idOf(data && data.uid, "The person"), idOf(data && data.parishId, "The parish"), idOf(data && data.conn, "Who pays")];
    if (conn !== "platform" && conn !== parishConn(parishId)) fail("invalid-argument", "Another parish cannot pay for this role.");
    const [firstName, lastName] = [text(data.firstName, "The first name", 60), text(data.lastName, "The surname", 60)];
    if (!WORKER_TYPES.includes(data.workerType)) fail("invalid-argument", "Say how this person works.");
    const [c, role, parish] = await Promise.all([
      connRef(conn).get(),
      db().doc(`parishes/${parishId}/admins/${uid}`).get(),
      db().collection("parishes").doc(parishId).get(),
    ]);
    if (!c.exists) fail("failed-precondition", "This employer is not connected to eFundaHR.");
    if (!role.exists) fail("failed-precondition", "First give this person a role in the parish.");
    const user = await admin.auth().getUser(uid).catch(() => null);
    // Whoever reads that mailbox can sign in there, so it must be proven.
    if (!user || !user.email || !user.emailVerified) fail("failed-precondition", "This person has no proven email address. They must sign in with Google, or confirm their address, first.");
    const occupation = ROLE_NAMES[role.data().role] || "Parish office";
    const a = await call(c.data().key, "POST", "/employees", { externalRef: uid, firstName, lastName, email: user.email, occupation, department: String((parish.data() || {}).name || "").slice(0, 80) || undefined, workerType: data.workerType, invite: true });
    if (!a) fail("unavailable", "eFundaHR did not answer. Try again later.");
    await personRef(conn, uid).set(
      { uid, conn, business: c.data().business, parishes: FieldValue.arrayUnion(parishId), role: occupation, view: viewOf(a), checkedAt: now() },
      { merge: true },
    );
    await audit(by, "hr.send", uid, `${occupation}, paid by ${c.data().business}`);
    return { business: c.data().business, ...viewOf(a) };
  }

  /**
   * After a role was taken away. Says which employers were told. With a paid role left in another parish of the same
   * employer nothing is sent, because the person still works there.
   */
  async function hrRoleEnded(data, context) {
    const by = await superAdmin(context);
    const [uid, parishId] = [idOf(data && data.uid, "The person"), idOf(data && data.parishId, "The parish")];
    if ((await db().doc(`parishes/${parishId}/admins/${uid}`).get()).exists) fail("failed-precondition", "This person still has a role here.");
    const told = [];
    const failed = [];
    for (const conn of [parishConn(parishId), "platform"]) {
      const ref = personRef(conn, uid);
      const p = (await ref.get()).data();
      if (!p || !p.parishes.includes(parishId)) continue;
      const left = p.parishes.filter((x) => x !== parishId);
      if (left.length) {
        await ref.update({ parishes: left });
        continue;
      }
      const c = (await connRef(conn).get()).data();
      try {
        if (!c) throw new Error("not connected");
        if (!(await call(c.key, "PUT", "/ended", { externalRef: uid, role: p.role }))) throw new Error("not found");
        await ref.delete();
        told.push(p.business);
        await audit(by, "hr.roleEnded", uid, `${p.role}, ${p.business}`);
      } catch (e) {
        // Kept, so that it can be tried again. The administrator must know it now.
        failed.push(p.business);
      }
    }
    return { told, failed };
  }

  /** For the person: how far they are, at most asked once an hour. */
  async function hrMine(data, context) {
    if (!context.auth) fail("unauthenticated", "Sign in first.");
    const uid = context.auth.uid;
    const found = await db().collection("hrPeople").where("uid", "==", uid).get();
    const work = [];
    for (const d of found.docs) {
      const p = d.data();
      let view = p.view;
      if (now() - (p.checkedAt || 0) > HOUR) {
        const c = (await connRef(p.conn).get()).data();
        if (!c) continue;
        // Old news is better than an error on the person's own page.
        const a = await call(c.key, "GET", `/employees?externalRef=${encodeURIComponent(uid)}`).catch(() => null);
        if (a) view = viewOf(a);
        await d.ref.update({ view, checkedAt: now() });
      }
      work.push({ business: p.business, role: p.role, ...view });
    }
    return { work };
  }

  return { hrStatus, hrConnect, hrDisconnect, hrSend, hrRoleEnded, hrMine };
}
module.exports = { hrFunctions };
