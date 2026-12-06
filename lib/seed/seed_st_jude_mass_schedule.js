// One-time (but safely re-runnable) script to enter St Jude Parish's
// (Vredenburg) real recurring Mass schedule and its Christmas 2026 /
// New Year 2027 Mass times, transcribed directly from the parish's own
// bulletin photos the project owner sent 2026-12-06 - so this doesn't
// all have to be typed in by hand through the Admin Panel, one row at
// a time, across 5 churches.
//
// Run with: node seed_st_jude_mass_schedule.js
// Needs the same credentials as seed.js in this same folder - set ONE
// of GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT before
// running, exactly as seed.js's own header comment explains. Never
// commit a key file to git.
//
// Safe to re-run: every write below uses a deterministic document id
// built from its own church+day+time (or church+date+time, for the
// Christmas/New Year's entries) and a plain .set() - running this
// twice updates the same documents in place instead of creating
// duplicates.
//
// Checks church IDs exist before writing anything: this script assumes
// the 5 churches below already exist in the live database under
// parishes/st-jude-parish/churches, using the same ids as
// lib/seed/national_seed.json (vredenburg, laaiplek, laingville,
// langebaan, saldanha, holy-cross-convent). If the real church that
// was actually added through the Admin Panel has a different
// (auto-generated) id, this script will tell you exactly which ones
// don't match and write nothing, rather than silently writing Mass
// times nobody will ever see.

const admin = require("firebase-admin");

function loadCredential() {
  if (process.env.FIREBASE_SERVICE_ACCOUNT) {
    let parsed;
    try {
      parsed = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
    } catch (e) {
      throw new Error("FIREBASE_SERVICE_ACCOUNT is set but isn't valid JSON: " + e.message);
    }
    return admin.credential.cert(parsed);
  }
  if (process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    // applicationDefault() reads this env var itself - no need to
    // require() the file path directly.
    return admin.credential.applicationDefault();
  }
  throw new Error(
    "No Firebase credentials found. Set GOOGLE_APPLICATION_CREDENTIALS to " +
    "the path of a service account key file, or FIREBASE_SERVICE_ACCOUNT " +
    "to its JSON contents - see seed.js's own header comment for both " +
    "options. Never commit a key file to git."
  );
}

admin.initializeApp({ credential: loadCredential() });
const db = admin.firestore();

const PARISH_ID = "st-jude-parish";

// ---------------------------------------------------------------------
// 1) Recurring weekly Mass schedule - transcribed directly from the
// parish's own current bulletin ("THE HOLY MASS SCHEDULE THIS WEEK",
// week of 5-12 December 2026, the one listing Fr Jan Mostert, Deacon
// Roderick Andrew and Fr Kenneth Moteane - a different, newer clergy
// list than an older bulletin from March 2026 also sent, which is why
// that older one's times were NOT used here). dayOfWeek is
// 1=Monday...7=Sunday, matching DateTime.weekday in the app.
//
// One real correction made here, not a guess: the bulletin's own
// footnote says "Mass times with an Asterisk (*) is celebrated at the
// Holy Cross Convent" - so the Wednesday 09:00 Mass printed under the
// VREDENBURG column actually belongs to the separate "holy-cross-
// convent" church (already its own church in this parish), not to St
// Jude's Vredenburg itself.
//
// Two entries below aren't from the bulletin photos at all - confirmed
// directly by the project owner (2026-12-06), since the bulletin didn't
// cover them: Laingville's Tuesday row just showed "No Mass" with no
// time ("it just one week", i.e. a one-off cancellation, not a standing
// day off - added at 09:00, the usual time he gave); and Langebaan's own
// Monday 09:00 Mass, which the bulletin never listed at all (it only
// had Wed/Fri/Sat/Sun for Langebaan) but which he confirmed is real and
// recurring too.
const WEEKLY_SCHEDULE = [
  // St Jude Catholic Church - Vredenburg
  { churchId: "vredenburg", dayOfWeek: 5, time: "09:00" }, // Friday
  { churchId: "vredenburg", dayOfWeek: 7, time: "09:00" }, // Sunday

  // Holy Cross Convent - Louwville (the asterisked Vredenburg Wednesday Mass)
  { churchId: "holy-cross-convent", dayOfWeek: 3, time: "09:00" }, // Wednesday

  // St Helena - Laaiplek
  { churchId: "laaiplek", dayOfWeek: 4, time: "09:00" }, // Thursday
  { churchId: "laaiplek", dayOfWeek: 6, time: "17:00" }, // Saturday

  // St Peter the Fisherman - Laingville
  { churchId: "laingville", dayOfWeek: 2, time: "09:00" }, // Tuesday
  { churchId: "laingville", dayOfWeek: 7, time: "07:30" }, // Sunday

  // Star of the Sea - Langebaan
  { churchId: "langebaan", dayOfWeek: 1, time: "09:00" }, // Monday
  { churchId: "langebaan", dayOfWeek: 3, time: "09:00" }, // Wednesday
  { churchId: "langebaan", dayOfWeek: 5, time: "09:00" }, // Friday
  { churchId: "langebaan", dayOfWeek: 6, time: "17:30" }, // Saturday
  { churchId: "langebaan", dayOfWeek: 7, time: "11:00" }, // Sunday

  // Mother of Mercy - Saldanha
  { churchId: "saldanha", dayOfWeek: 2, time: "10:00" }, // Tuesday
  { churchId: "saldanha", dayOfWeek: 7, time: "09:00" }, // Sunday
];

// ---------------------------------------------------------------------
// 2) Christmas 2026 / New Year 2027 - transcribed directly from the
// parish's own "MASS SCHEDULE FOR CHRISTMAS 2026 AND NEW YEAR 2027"
// notice. These are real, one-off services (not templates) - per this
// app's own design (see mass_schedule_service.dart), a real entry on a
// given date always overrides whatever the recurring template above
// would otherwise generate for that same date, so these correctly take
// over for just those four days without touching the weekly templates
// above at all.
const SPECIAL_SERVICES = [
  // Thursday 24 December 2026 - Christmas Eve
  { churchId: "laaiplek",   date: "2026-12-24", time: "17:00", notes: "Christmas Eve" },
  { churchId: "langebaan",  date: "2026-12-24", time: "17:30", notes: "Christmas Eve" },
  { churchId: "vredenburg", date: "2026-12-24", time: "20:00", notes: "Christmas Eve - Christmas Carols from 19:30" },

  // Friday 25 December 2026 - Christmas Day
  { churchId: "laingville", date: "2026-12-25", time: "07:30", notes: "Christmas Day" },
  { churchId: "saldanha",   date: "2026-12-25", time: "07:30", notes: "Christmas Day" },
  { churchId: "vredenburg", date: "2026-12-25", time: "09:00", notes: "Christmas Day" },
  { churchId: "langebaan",  date: "2026-12-25", time: "09:00", notes: "Christmas Day" },

  // Thursday 31 December 2026 - New Year's Eve
  { churchId: "laaiplek",   date: "2026-12-31", time: "17:00", notes: "New Year's Eve" },
  { churchId: "saldanha",   date: "2026-12-31", time: "18:00", notes: "New Year's Eve" },
  { churchId: "vredenburg", date: "2026-12-31", time: "20:00", notes: "New Year's Eve" },

  // Friday 1 January 2027 - New Year's Day (Mary, Mother of God)
  { churchId: "laingville", date: "2027-01-01", time: "09:00", notes: "New Year's Day - Mary, Mother of God" },
  { churchId: "langebaan",  date: "2027-01-01", time: "09:00", notes: "New Year's Day - Mary, Mother of God" },
];

async function getRealChurchIds() {
  const snap = await db.collection("parishes").doc(PARISH_ID).collection("churches").get();
  const byId = {};
  snap.forEach((doc) => { byId[doc.id] = doc.data().name || "(no name)"; });
  return byId;
}

async function seedWeeklyTemplates() {
  console.log(`Writing ${WEEKLY_SCHEDULE.length} recurring Mass-time templates...`);
  for (const t of WEEKLY_SCHEDULE) {
    const docId = `${t.churchId}_${t.dayOfWeek}_${t.time.replace(":", "")}`;
    await db
      .collection("parishes").doc(PARISH_ID)
      .collection("churches").doc(t.churchId)
      .collection("scheduleTemplates").doc(docId)
      .set({
        dayOfWeek: t.dayOfWeek,
        time: t.time,
        type: "Mass",
        language: "EN",
        seasonStartMonth: null,
        seasonStartDay: null,
        seasonEndMonth: null,
        seasonEndDay: null,
        active: true,
        notes: t.notes || null,
      });
    console.log(`  ${t.churchId}: day ${t.dayOfWeek} ${t.time}`);
  }
}

async function seedSpecialServices() {
  console.log(`Writing ${SPECIAL_SERVICES.length} Christmas/New Year's services...`);
  for (const s of SPECIAL_SERVICES) {
    const docId = `${s.date}_${s.time}`;
    const [y, m, d] = s.date.split("-").map(Number);
    await db
      .collection("parishes").doc(PARISH_ID)
      .collection("churches").doc(s.churchId)
      .collection("services").doc(docId)
      .set({
        date: admin.firestore.Timestamp.fromDate(new Date(y, m - 1, d)),
        time: s.time,
        type: "Mass",
        language: "EN",
        notes: s.notes,
      });
    console.log(`  ${s.churchId}: ${s.date} ${s.time} (${s.notes})`);
  }
}

async function run() {
  const realChurches = await getRealChurchIds();
  const neededIds = new Set([
    ...WEEKLY_SCHEDULE.map((t) => t.churchId),
    ...SPECIAL_SERVICES.map((s) => s.churchId),
  ]);
  const missing = [...neededIds].filter((id) => !(id in realChurches));

  if (missing.length > 0) {
    console.error("\nStopping - these church ids are used below but don't exist under");
    console.error(`parishes/${PARISH_ID}/churches in the live database:`);
    missing.forEach((id) => console.error(`  - ${id}`));
    console.error("\nChurches that DO exist there right now:");
    Object.entries(realChurches).forEach(([id, name]) => console.error(`  - ${id} (${name})`));
    console.error(
      "\nIf a church above was added through the Admin Panel, it likely has\n" +
      "an auto-generated id rather than the plain slugs this script\n" +
      "expects (vredenburg, laaiplek, laingville, langebaan, saldanha,\n" +
      "holy-cross-convent). Update the churchId values in this script to\n" +
      "match the real ids listed above, then run it again. Nothing was\n" +
      "written."
    );
    process.exit(1);
  }

  await seedWeeklyTemplates();
  await seedSpecialServices();
  console.log("\nDone.");
}

run().then(() => process.exit(0)).catch((e) => {
  console.error(e);
  process.exit(1);
});
