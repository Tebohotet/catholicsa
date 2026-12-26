// Run with: cd functions && node --test hr.test.js
// No emulator: a small database in memory and a made-up eFundaHR.
const test = require("node:test");
const assert = require("node:assert/strict");
const { hrFunctions } = require("./hr");

class HttpsError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}
const FieldValue = { serverTimestamp: () => "now", arrayUnion: (x) => ({ union: x }) };
const KEY = "efhr_abcdefghij_secretsecretsecret1234";

function world() {
  const store = new Map();
  const sent = [];
  let clock = 1000;
  let answer = () => ({ status: 200, body: { status: "draft", ready: false, forPerson: 3, forBusiness: 1, invited: true, link: "https://hr.test" } });
  const ref = (path) => ({
    ref: null,
    path,
    get: async () => ({ exists: store.has(path), data: () => store.get(path), ref: ref(path) }),
    set: async (d, o) => {
      const old = (o && o.merge && store.get(path)) || {};
      const next = { ...old, ...d };
      for (const [k, v] of Object.entries(next)) if (v && v.union) next[k] = [...new Set([...(old[k] || []), v.union])];
      store.set(path, next);
    },
    update: async (d) => store.set(path, { ...store.get(path), ...d }),
    delete: async () => store.delete(path),
  });
  const collection = (name) => ({
    doc: (id) => ref(`${name}/${id}`),
    add: async (d) => store.set(`${name}/${store.size}`, d),
    where: (f, op, v) => ({
      get: async () => ({ docs: [...store].filter(([k, d]) => k.startsWith(`${name}/`) && (op === "==" ? d[f] === v : (d[f] || []).includes(v))).map(([k, d]) => ({ data: () => d, ref: ref(k) })) }),
    }),
  });
  const users = { ann: { email: "ann@x.test", emailVerified: true }, bob: { email: "bob@x.test", emailVerified: false } };
  const f = hrFunctions({
    HttpsError,
    FieldValue,
    project: "catholicsa-dev",
    now: () => clock,
    admin: { firestore: () => ({ collection, doc: ref }), auth: () => ({ getUser: async (u) => users[u] }) },
    fetchFn: async (url, o) => {
      sent.push({ url, method: o.method, key: o.headers.Authorization, body: o.body ? JSON.parse(o.body) : null });
      const a = answer(url, o);
      return { ok: a.status < 400, status: a.status, json: async () => a.body };
    },
  });
  store.set("users/boss", { isSuperAdmin: true });
  store.set("users/ann", { isSuperAdmin: false });
  for (const p of ["p1", "p2"]) store.set(`parishes/${p}`, { name: `Parish ${p}` });
  store.set("parishes/p1/admins/ann", { role: "secretary" });
  store.set("parishes/p1/admins/bob", { role: "priest" });
  const as = (uid, fn, data = {}) => f[fn](data, { auth: uid ? { uid, token: { email: `${uid}@x.test` } } : null });
  return { store, sent, as, reply: (a) => (answer = a), later: (ms) => (clock += ms) };
}
const code = (c) => (e) => e.code === c;
const PERSON = { uid: "ann", parishId: "p1", conn: "parish_p1", firstName: "Ann", lastName: "Botha", workerType: "employee" };
async function connected() {
  const w = world();
  const usual = { status: 200, body: { status: "draft", ready: false, forPerson: 3, forBusiness: 1, invited: true, link: "https://hr.test" } };
  w.reply((url) => (url.endsWith("/business") ? { status: 200, body: { name: "St Jude", app: "catholicsa" } } : usual));
  await w.as("boss", "hrConnect", { parishId: "p1", key: ` ${KEY} ` });
  return w;
}

test("only a Super Admin connects, and the key is tried first and never comes back", async () => {
  const w = world();
  await assert.rejects(w.as(null, "hrConnect", { key: KEY }), code("unauthenticated"));
  await assert.rejects(w.as("ann", "hrConnect", { key: KEY }), code("permission-denied"));
  await assert.rejects(w.as("boss", "hrConnect", { key: "password" }), /starts with efhr_/);
  await assert.rejects(w.as("boss", "hrConnect", { parishId: "p9", key: KEY }), code("not-found"));
  w.reply(() => ({ status: 401, body: { error: { message: "no" } } }));
  await assert.rejects(w.as("boss", "hrConnect", { key: KEY }), /does not accept this key/);
  w.reply(() => ({ status: 200, body: { name: "Ilapha", app: "ilapha" } }));
  await assert.rejects(w.as("boss", "hrConnect", { key: KEY }), /another app/);
  assert.equal(w.store.has("hrConnections/platform"), false);
  w.reply(() => ({ status: 200, body: { name: "CatholicSA", app: "catholicsa" } }));
  await w.as("boss", "hrConnect", { key: KEY });
  const s = await w.as("boss", "hrStatus", { parishId: "p1" });
  assert.deepEqual(s.connections, [{ id: "platform", own: false, business: "CatholicSA", last4: "1234" }]);
  assert.ok(!JSON.stringify([s, [...w.store].filter(([k]) => k.startsWith("auditLogs"))]).includes(KEY));
  assert.ok(w.sent.every((x) => x.url.startsWith("https://africa-south1-efundahr-dev.")));
});

test("a paid person is sent once with a proven address, by the right employer", async () => {
  const w = await connected();
  await assert.rejects(w.as("ann", "hrSend", PERSON), code("permission-denied"));
  await assert.rejects(w.as("boss", "hrSend", { ...PERSON, uid: "bob" }), /proven email/);
  await assert.rejects(w.as("boss", "hrSend", { ...PERSON, conn: "parish_p2" }), /Another parish/);
  await assert.rejects(w.as("boss", "hrSend", { ...PERSON, conn: "platform" }), /not connected/);
  await assert.rejects(w.as("boss", "hrSend", { ...PERSON, workerType: "volunteer" }), /how this person works/);
  await assert.rejects(w.as("boss", "hrSend", { ...PERSON, uid: "zed" }), /First give/);
  assert.equal((await w.as("boss", "hrSend", PERSON)).forPerson, 3);
  assert.deepEqual(w.sent.at(-1).body, { externalRef: "ann", firstName: "Ann", lastName: "Botha", email: "ann@x.test", occupation: "Secretary", department: "Parish p1", workerType: "employee", invite: true });
  assert.equal((await w.as("boss", "hrStatus", { parishId: "p1" })).people.ann.business, "St Jude");
});

test("the person sees how far they are, and eFundaHR is asked at most once an hour", async () => {
  const w = await connected();
  await w.as("boss", "hrSend", PERSON);
  const n = w.sent.length;
  assert.equal((await w.as("ann", "hrMine")).work[0].forPerson, 3);
  assert.equal(w.sent.length, n);
  assert.deepEqual((await w.as("bob", "hrMine")).work, []);
  w.later(3600 * 1000 + 1);
  w.reply(() => ({ status: 200, body: { status: "active", ready: true, forPerson: 0, forBusiness: 0, invited: true } }));
  assert.equal((await w.as("ann", "hrMine")).work[0].status, "active");
  w.later(3600 * 1000 + 1);
  w.reply(() => ({ status: 500, body: {} }));
  assert.equal((await w.as("ann", "hrMine")).work[0].status, "active", "old news, not an error");
});

test("a role that ended: told once, only when no paid role is left, and kept when it failed", async () => {
  const w = await connected();
  await w.as("boss", "hrSend", PERSON);
  await assert.rejects(w.as("boss", "hrRoleEnded", { uid: "ann", parishId: "p1" }), /still has a role/);
  w.store.delete("parishes/p1/admins/ann");
  w.reply(() => ({ status: 503, body: {} }));
  assert.deepEqual(await w.as("boss", "hrRoleEnded", { uid: "ann", parishId: "p1" }), { told: [], failed: ["St Jude"] });
  w.reply(() => ({ status: 200, body: { status: "active" } }));
  assert.deepEqual(await w.as("boss", "hrRoleEnded", { uid: "ann", parishId: "p1" }), { told: ["St Jude"], failed: [] });
  assert.deepEqual([w.sent.at(-1).method, w.sent.at(-1).body], ["PUT", { externalRef: "ann", role: "Secretary" }]);
  assert.deepEqual(await w.as("boss", "hrRoleEnded", { uid: "ann", parishId: "p1" }), { told: [], failed: [] });
  // Two parishes, both paid by CatholicSA itself.
  w.store.set("hrPeople/platform_ann", { uid: "ann", conn: "platform", business: "CatholicSA", role: "Secretary", parishes: ["p1", "p2"], view: {} });
  assert.deepEqual(await w.as("boss", "hrRoleEnded", { uid: "ann", parishId: "p1" }), { told: [], failed: [] });
  assert.deepEqual(w.store.get("hrPeople/platform_ann").parishes, ["p2"]);
});
