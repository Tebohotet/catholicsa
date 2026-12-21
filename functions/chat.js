// CatholicSA's side of efunda_chat: who may talk to whom, and who may create groups.
// The chat itself (sending, the location vault, photo checks, push) is the shared package
// efunda_chat_functions; this file only holds CatholicSA's own rules, read on the server so a
// modified phone cannot get around them.
//
// Who may start a one-to-one chat (the project owner's list, 2026-12-21):
//   - staff (Super Admin / Developer) and any user, both ways
//   - buyer and seller of an order; anyone and the seller of a listing
//   - anyone and an event's organiser (or the parish office running it); the organiser and people who RSVP'd
//   - anyone and their parish's priests and office (parish admins); priests and office to people of
//     that parish (users with homeParishId set to it)
//   - open one-to-one between any two people - unless the parish turned it off
//     (featureFlags.openChat == false) or the person said "don't message me" (handled by the package)
//   - the eFundaSA assistant: reserved, comes in phase 6
// Groups: staff, and a parish's priests/office for that parish.

const OPEN_CHAT = true; // app-wide switch for plain one-to-one chats

const ORDER_PATH = /^parishes\/[^/]+\/churches\/[^/]+\/products\/[^/]+\/orders\/[^/]+$/;
const PRODUCT_PATH = /^parishes\/[^/]+\/churches\/[^/]+\/products\/[^/]+$/;
const EVENT_PATH = /^parishes\/[^/]+\/churches\/[^/]+\/events\/[^/]+$/;
const PARISH_ID = /^[A-Za-z0-9_-]{1,100}$/;

const no = (reason) => ({ ok: false, reason });

async function userOf(db, uid) {
  const d = await db.collection("users").doc(uid).get();
  return d.exists ? d.data() : null;
}

const isStaff = (u) => !!u && (u.isSuperAdmin === true || u.isDeveloper === true);

// Same as firestore.rules' isParishAdmin: the demo parish lets anyone act as its office, for testing.
async function isParishOffice(db, parishId, uid) {
  if (parishId === "demo-parish") return true;
  return (await db.doc(`parishes/${parishId}/admins/${uid}`).get()).exists;
}

const parishOf = (path) => path.split("/")[1];

async function openChat(db, parishId) {
  if (!OPEN_CHAT) return no("Open messages are turned off.");
  if (parishId) {
    const parish = await db.doc(`parishes/${parishId}`).get();
    if (parish.exists && parish.get("featureFlags.openChat") === false) {
      return no("This parish has turned off open messages. You can still message the parish office.");
    }
  }
  return { ok: true, open: true };
}

async function canTalk({ db, from, to, context }) {
  const [me, them] = await Promise.all([userOf(db, from), userOf(db, to)]);
  if (!them) return no("That person was not found.");
  if (isStaff(me) || isStaff(them)) return { ok: true };

  const kind = context ? context.kind : null;
  const id = context ? context.id : "";

  if (kind === "order") {
    if (!ORDER_PATH.test(id)) return no("Order not found.");
    const order = await db.doc(id).get();
    if (!order.exists) return no("Order not found.");
    const pair = [order.get("buyerId"), order.get("sellerId")];
    if (pair.includes(from) && pair.includes(to)) return { ok: true };
    if (await isParishOffice(db, parishOf(id), from) && pair.includes(to)) return { ok: true };
    if (await isParishOffice(db, parishOf(id), to) && pair.includes(from)) return { ok: true };
    return no("Only the buyer, the seller and the parish office can chat about this order.");
  }

  if (kind === "product") {
    if (!PRODUCT_PATH.test(id)) return no("Listing not found.");
    const product = await db.doc(id).get();
    if (!product.exists || product.get("status") !== "approved") return no("Listing not found.");
    if (to === product.get("sellerId")) return { ok: true };
    return no("You can message the seller of this listing.");
  }

  if (kind === "event") {
    if (!EVENT_PATH.test(id)) return no("Event not found.");
    const event = await db.doc(id).get();
    if (!event.exists) return no("Event not found.");
    const parishId = parishOf(id);
    const organiser = event.get("organiserUid") || event.get("createdBy") || null;
    const toRunsIt = to === organiser || (await isParishOffice(db, parishId, to));
    if (toRunsIt) return { ok: true };
    const fromRunsIt = from === organiser || (await isParishOffice(db, parishId, from));
    if (fromRunsIt && (await db.doc(`${id}/attendees/${to}`).get()).exists) return { ok: true };
    return no("You can message the organiser of this event.");
  }

  if (kind === "parish") {
    if (!PARISH_ID.test(id)) return no("Parish not found.");
    if (await isParishOffice(db, id, to)) return { ok: true }; // a member to Father or the parish office
    if ((await isParishOffice(db, id, from)) && them.homeParishId === id) return { ok: true }; // the office to its people
    return openChat(db, id);
  }

  if (kind === "assistant") return no("The eFundaSA assistant is coming soon.");

  if (!context) return openChat(db, null);
  return no("Chats about this are not available.");
}

// Moderators (hide messages, mute or remove members, close chats, read reports):
//   - Super Admins and Developers: every chat (conversation null = "may they see all reports?")
//   - a parish's priests and office: chats tied to their parish (an order, event or the parish itself)
// Group admins always moderate their own group; the package handles that.
async function isModerator({ db, uid, conversation }) {
  if (isStaff(await userOf(db, uid))) return true;
  const ctx = conversation && conversation.context;
  if (!ctx || typeof ctx.id !== "string") return false;
  const parishId = ctx.kind === "parish" ? ctx.id : (ctx.id.startsWith("parishes/") ? parishOf(ctx.id) : null);
  if (!parishId || !PARISH_ID.test(parishId) || parishId === "demo-parish") return false;
  return (await db.doc(`parishes/${parishId}/admins/${uid}`).get()).exists;
}

async function canCreateGroup({ db, from, context }) {
  const me = await userOf(db, from);
  if (isStaff(me)) return true;
  if (!context) return false;
  const parishId = context.kind === "parish" ? context.id : (context.id.startsWith("parishes/") ? parishOf(context.id) : null);
  if (!parishId || !PARISH_ID.test(parishId)) return false;
  return isParishOffice(db, parishId, from);
}

module.exports = {
  app: "catholicsa",
  region: "africa-south1",
  root: "chats",
  webBaseUrl: "https://catholicsa.co.za", // tapping a chat notification on web opens /chat/{id} here
  location: "optional", // sent without a location if refused, recorded as "location refused"
  retentionDays: 90,
  consentVersion: 1,
  canTalk,
  canCreateGroup,
  isModerator,
  // Sending limits per person (spam): 20 a minute, 500 a day, 60 photos/voice notes/videos/files a day.
  limits: { perMinute: 20, perDay: 500, mediaPerDay: 60 },
  // The daily retention job runs in Cloud Scheduler here (the handover: scheduled jobs in europe-west1).
  jobsRegion: "europe-west1",
};
