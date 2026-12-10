// Runs the exact same USCCB citation sync as the "Sync Citations from
// USCCB" button in the Super Admin -> Liturgical Readings page
// (functions/index.js's exports.syncUsccbCitations), but from YOUR OWN
// computer instead of from a Firebase Cloud Function.
//
// Why this exists: every run from the Cloud Function side has failed
// with HTTP 403 for every single date (confirmed - 31/31 failures for
// December 2026). That function's own comment already named the likely
// cause: "if the block is IP-reputation-based (Google Cloud/Firebase
// datacenter ranges) ... no header set fixes that from here." Google
// Cloud's IP ranges are well-known and commonly blocked by sites that
// don't want to be scraped by bots/datacenters - which is exactly the
// same situation this project already hit once before with Project
// Gutenberg blocking cloud IPs for the Douay-Rheims text (solved by
// using a bundled local copy instead of a live fetch). Your own home/
// office internet connection is not a datacenter IP, so this is worth
// trying - it costs nothing and can't make anything worse. It is NOT
// guaranteed to work (if USCCB's block is instead a JavaScript
// challenge, or blocks by something other than IP, this will fail the
// same way). CONFIRMED (2026-12-06): it still 403s from here too - this
// plain-fetch approach is a dead end, the block isn't IP-based. Kept in
// the project (not deleted) only so its parsing logic stays alongside
// sync_usccb_citations_browser.js's - the real one that works - in case
// either ever needs updating again; use the browser version to actually
// sync.
//
// This fills in TWO fields that nothing else in this app currently
// populates: gospelAcclamation (the "Alleluia" verse) and psalmResponse
// (the "R." refrain line under the Responsorial Psalm) - both are only
// ever written by this same sync, never by the other working sync
// (cpbjr's Catholic Readings API, which only has First/Second
// Reading/Psalm citation/Gospel - no Alleluia, no Psalm Response at
// all). It NEVER overwrites a citation or response that's already
// there, whether synced before or typed in by hand in the admin editor -
// same "only fill in what's missing" rule the Cloud Function version
// always had.
//
// IMPORTANT - copyright note, same one already in the Cloud Function's
// own comments: only bare Scripture CITATIONS (e.g. "Isaiah 40:1-5,9-11")
// are ever read off USCCB's page and stored - never the reading text
// itself, and never USCCB's own copyrighted Psalm refrain wording. The
// Psalm Response text this script writes always comes from this app's
// own already-synced, public-domain Douay-Rheims text, looked up by the
// refrain's bare verse NUMBER (which USCCB's page shows as a citation
// like the "(8)" in "R. (8) Lord, let us see...") - same as the Cloud
// Function version.
//
// MULTI-MASS DAYS (added 2026-12-10, Christmas Day): see
// sync_usccb_citations_browser.js's own header comment for the full
// explanation - some dates (Christmas) link out to 4 separate per-Mass
// pages instead of having their own reading sections. Same handling
// ported here for parity, even though this plain-fetch script can't
// actually reach any USCCB page right now.
//
// SETUP (one-time):
//   1. npm install cheerio          <- new, this script needs it, the
//                                      other seed scripts don't
//   2. Same credentials as every other script in this folder - set ONE
//      of GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT,
//      exactly as seed.js's own header comment explains. Never commit a
//      key file to git.
//
// RUN WITH:
//   node sync_usccb_citations.js <year> <month>
//   e.g. node sync_usccb_citations.js 2026 12
//
// Safe to re-run any time - it only ever fills in blanks, never
// replaces anything already there. Fine to run month by month as you
// go, or loop it yourself for a whole year.

const admin = require("firebase-admin");

let cheerio;
try {
  cheerio = require("cheerio");
} catch (e) {
  console.error(
    "Missing the \"cheerio\" package. Run this once first, in this same " +
    "folder (or anywhere above it in the project):\n\n  npm install cheerio\n"
  );
  process.exit(1);
}

if (typeof fetch !== "function") {
  console.error(
    "Your Node version doesn't have a built-in fetch(). Install Node 18 " +
    "or newer (check with: node -v), or run:\n  npm install node-fetch\n" +
    "and add: const fetch = require(\"node-fetch\"); near the top of this " +
    "file."
  );
  process.exit(1);
}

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

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// ---------------------------------------------------------------------
// Everything below this line is a direct port of
// functions/index.js's hebrewToDouayRheimsPsalm, derivePsalmResponseFrom
// DouayRheims, and exports.syncUsccbCitations - same logic, same field
// names, same "never overwrite" rules. Only the auth check (Super Admin
// only) is dropped, since this already only runs with your own real
// credentials, and the year/month come from argv instead of from the
// admin page's dropdowns.
// ---------------------------------------------------------------------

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

async function derivePsalmResponseFromDouayRheims(psalmCitation, responseVerse, responseLetter) {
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
  return `(${responseVerse}${responseLetter || ""}) ${verseText}`;
}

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

const SECTION_NAMES = ["reading i", "reading ii", "reading iii", "reading iv", "reading v", "reading vi", "reading vii", "epistle", "gospel", "responsorial psalm", "alleluia", "verse before the gospel", "or"];

// Reads a loaded page's own reading sections (First Reading, Psalm,
// Second Reading, Gospel, Alleluia, ...) straight from its headings -
// shared by the normal single-Mass path AND by each individual Mass
// page on a multi-Mass landing day like Christmas.
function scrapeReadingSections($) {
  const titleEl = $("h1, h2").first();
  const liturgicalTitle = titleEl.text().trim();
  // The refrain's "R. (N)" text does NOT sit in a DOM sibling of the
  // citation link the way an earlier pass assumed (confirmed by a live
  // debug dump: the citation link's own <p> has no next sibling
  // carrying it at all). It IS present in the page's plain rendered
  // text though, right after the citation - so this searches flattened
  // body text instead of walking DOM siblings.
  const bodyText = $("body").text();

  const sections = [];
  $("h2, h3, h4").each((_, el) => {
    const heading = $(el).text().trim().toLowerCase();
    if (!SECTION_NAMES.includes(heading)) return;
    let node = $(el).next();
    let citationText = null;
    let guard = 0;
    while (node.length && guard < 5) {
      const link = node.is("a") ? node : node.find("a").first();
      if (link.length && link.attr("href") && link.attr("href").includes("/bible/")) {
        citationText = link.text().trim();
        break;
      }
      node = node.next();
      guard++;
    }
    if (!citationText) return;
    const entry = { label: heading, citation: citationText };
    if (heading === "responsorial psalm") {
      const headingIdx = bodyText.toLowerCase().indexOf("responsorial psalm");
      if (headingIdx !== -1) {
        const windowText = bodyText.slice(headingIdx, headingIdx + 600);
        const refMatch = /R\.?\s*\((\d+)\s*([a-z]?)\)/i.exec(windowText);
        if (refMatch) {
          entry.responseVerse = parseInt(refMatch[1], 10);
          entry.responseLetter = (refMatch[2] || "").toLowerCase();
        }
      }
    }
    sections.push(entry);
  });

  return { liturgicalTitle, sections };
}

// Order these are always stored/displayed in, and the order tried when
// picking a default single Mass to fill the normal readings.en.* fields
// with (Day Mass is what most people mean by "today's readings"; Vigil
// is usually only for parishes offering an anticipated Mass the evening
// before, so it's the last resort, not the first).
const MASS_ORDER = ["vigil", "night", "dawn", "day"];
const MASS_DEFAULT_PRIORITY = ["day", "night", "dawn", "vigil"];

// Finds links to separate per-Mass pages on a landing page like
// Christmas Day's (122526.cfm), which has no reading sections of its
// own - just a short list linking out to "-Vigil.cfm"/"-Night.cfm"/
// "-Dawn.cfm"/"-Day.cfm" variants, each a normal single-Mass readings
// page. Confirmed via debug_usccb_christmas2.js's raw-HTML dump:
// <ul class="nested"><li>Readings for the <a href="https://bible.usccb.org/bible/readings/122526-Vigil.cfm" class="item">Vigil Mass</a></li>...
function findMassLinks($) {
  const links = [];
  $("a[href]").each((_, el) => {
    const href = $(el).attr("href");
    const m = href && href.match(/\/bible\/readings\/\d{6}-([A-Za-z]+)\.cfm/i);
    if (!m) return;
    const key = m[1].toLowerCase();
    if (!MASS_ORDER.includes(key)) return; // only the known Mass-name suffixes
    if (links.some((l) => l.key === key)) return; // the page can link the same Mass twice
    links.push({
      key,
      label: $(el).text().trim(),
      url: href.startsWith("http") ? href : `https://bible.usccb.org${href}`,
    });
  });
  links.sort((a, b) => MASS_ORDER.indexOf(a.key) - MASS_ORDER.indexOf(b.key));
  return links;
}

// Turns a page's own scraped sections into the citation fields this
// project stores (+ an optional vigilReadings sub-array for the rare
// case a single Mass page itself has more than 4 Old-Testament
// readings, e.g. the Easter Vigil). Shared by the normal path and by
// each individual Mass page on a multi-Mass day. existingEn only
// matters for suppressing fields that already have a value (the "never
// overwrite" rule) - pass {} to always collect everything, which is
// what every alternateMasses entry does, since each one is always a
// brand new entry in a list, never a partially-hand-edited field.
async function buildPatchFromSections(sections, existingEn) {
  const readingLabels = sections.filter((s) => s.label.startsWith("reading "));
  const psalmSections = sections.filter((s) => s.label === "responsorial psalm");
  const epistle = sections.find((s) => s.label === "epistle");
  const gospel = sections.find((s) => s.label === "gospel");
  const alleluia = sections.find((s) => s.label === "alleluia" || s.label === "verse before the gospel");

  let patch = {};
  let vigilReadings = null;

  if (readingLabels.length > 4) {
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
  }

  if (psalmSections[0] && psalmSections[0].responseVerse && !existingEn.psalmResponse) {
    const derivedResponse = await derivePsalmResponseFromDouayRheims(
      psalmSections[0].citation, psalmSections[0].responseVerse, psalmSections[0].responseLetter
    );
    if (derivedResponse) patch.psalmResponse = derivedResponse;
  }

  return { patch, vigilReadings };
}

async function main() {
  const year = parseInt(process.argv[2], 10);
  const month = parseInt(process.argv[3], 10);
  if (!year || !month || month < 1 || month > 12) {
    console.error("Usage: node sync_usccb_citations.js <year> <month>\n  e.g. node sync_usccb_citations.js 2026 12");
    process.exit(1);
  }

  console.log(`Fetching the ${year}-${String(month).padStart(2, "0")} calendar page from USCCB...`);
  const calendarUrl = `https://bible.usccb.org/readings/calendar/${year}${String(month).padStart(2, "0")}`;
  const calResponse = await fetch(calendarUrl, { headers: BROWSER_HEADERS });
  if (!calResponse.ok) {
    console.error(`Calendar page returned HTTP ${calResponse.status}. If this is also a 403, the block isn't about Cloud IPs specifically - this approach is a dead end and the page needs a different way in (or stays unfixable).`);
    process.exit(1);
  }
  const calHtml = await calResponse.text();
  const $cal = cheerio.load(calHtml);

  const allLinks = [];
  $cal("a[href*='/bible/readings/']").each((_, el) => {
    const href = $cal(el).attr("href");
    if (href) allLinks.push(href.startsWith("http") ? href : `https://bible.usccb.org${href}`);
  });

  if (allLinks.length === 0) {
    const totalLinks = $cal("a").length;
    const sampleHrefs = $cal("a").slice(0, 15).map((_, el) => $cal(el).attr("href")).get().filter(Boolean);
    console.error(`No reading links found. Page has ${totalLinks} total <a> tags. First few hrefs: ${JSON.stringify(sampleHrefs)}`);
    process.exit(1);
  }

  const dateUrls = {};
  let lastResolvedDay = null;
  for (const url of allLinks) {
    const datedMatch = url.match(/\/readings\/(\d{2})(\d{2})(\d{2})\.cfm/);
    let day = null;
    if (datedMatch) {
      const urlMonth = parseInt(datedMatch[1], 10);
      const urlDay = parseInt(datedMatch[2], 10);
      if (urlMonth === month) day = urlDay;
    }
    if (day === null && lastResolvedDay !== null) day = lastResolvedDay + 1;
    if (day === null) continue;
    const dateStr = `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
    dateUrls[dateStr] = url;
    lastResolvedDay = day;
  }

  console.log(`Found ${Object.keys(dateUrls).length} date(s). Fetching each one, with a pause between requests...\n`);

  let created = 0;
  let filled = 0;
  let unchanged = 0;
  const failures = [];

  for (const [dateStr, url] of Object.entries(dateUrls)) {
    let html;
    try {
      const response = await fetch(url, { headers: BROWSER_HEADERS });
      if (!response.ok) {
        failures.push(`${dateStr}: HTTP ${response.status} from ${url}`);
        console.log(`  ${dateStr}: HTTP ${response.status}`);
        await sleep(1200);
        continue;
      }
      html = await response.text();
    } catch (e) {
      failures.push(`${dateStr}: ${e.message}`);
      console.log(`  ${dateStr}: ${e.message}`);
      await sleep(1200);
      continue;
    }

    const $ = cheerio.load(html);
    const { liturgicalTitle, sections } = scrapeReadingSections($);

    let massLinks = [];
    if (sections.length === 0) {
      massLinks = findMassLinks($);
      if (massLinks.length === 0) {
        failures.push(`${dateStr}: no reading sections found on ${url}`);
        console.log(`  ${dateStr}: no reading sections found`);
        await sleep(1200);
        continue;
      }
    }

    const docRef = db.collection("liturgicalReadings").doc(dateStr);
    const existing = await docRef.get();
    const existingData = existing.exists ? existing.data() : {};
    const existingEn = (existingData.readings && existingData.readings.en) || {};

    let patch = {};
    let vigilReadings = null;
    let alternateMasses = null;

    if (massLinks.length > 0) {
      console.log(`  ${dateStr}: this date has ${massLinks.length} separate Masses (${massLinks.map((m) => m.label).join(", ")}) - fetching each one...`);
      const collected = [];
      for (const massLink of massLinks) {
        await sleep(1200);
        let massHtml;
        try {
          const massResp = await fetch(massLink.url, { headers: BROWSER_HEADERS });
          if (!massResp.ok) {
            console.log(`    ${massLink.label}: HTTP ${massResp.status}, skipping this Mass`);
            continue;
          }
          massHtml = await massResp.text();
        } catch (e) {
          console.log(`    ${massLink.label}: ${e.message}, skipping this Mass`);
          continue;
        }
        const $mass = cheerio.load(massHtml);
        const { sections: massSections } = scrapeReadingSections($mass);
        if (massSections.length === 0) {
          console.log(`    ${massLink.label}: no reading sections found on its own page either, skipping`);
          continue;
        }
        const { patch: massPatch, vigilReadings: massVigil } = await buildPatchFromSections(massSections, {});
        const massEntry = { key: massLink.key, label: massLink.label, ...massPatch };
        if (massVigil) massEntry.vigilReadings = massVigil;
        collected.push(massEntry);
        console.log(`    ${massLink.label}: scraped (${Object.keys(massPatch).join(", ") || "nothing usable"})`);
      }

      if (collected.length === 0) {
        failures.push(`${dateStr}: found ${massLinks.length} Mass link(s) but couldn't scrape any of them`);
        console.log(`  ${dateStr}: found Mass links but couldn't scrape any of them`);
        await sleep(1200);
        continue;
      }

      alternateMasses = collected;
      let defaultMass = null;
      for (const key of MASS_DEFAULT_PRIORITY) {
        defaultMass = collected.find((m) => m.key === key);
        if (defaultMass) break;
      }
      if (defaultMass) {
        if (defaultMass.firstReading && !existingEn.firstReading) patch.firstReading = defaultMass.firstReading;
        if (defaultMass.psalm && !existingEn.psalm) patch.psalm = defaultMass.psalm;
        if (defaultMass.secondReading && !existingEn.secondReading) patch.secondReading = defaultMass.secondReading;
        if (defaultMass.gospel && !existingEn.gospel) patch.gospel = defaultMass.gospel;
        if (defaultMass.gospelAcclamation && !existingEn.gospelAcclamation) patch.gospelAcclamation = defaultMass.gospelAcclamation;
        if (defaultMass.psalmResponse && !existingEn.psalmResponse) patch.psalmResponse = defaultMass.psalmResponse;
      }
    } else {
      const built = await buildPatchFromSections(sections, existingEn);
      patch = built.patch;
      vigilReadings = built.vigilReadings;
    }

    if (!existing.exists) {
      const newData = { liturgicalTitle, readings: { en: patch } };
      if (vigilReadings) newData.vigilReadings = vigilReadings;
      if (alternateMasses) newData.alternateMasses = alternateMasses;
      await docRef.set(newData);
      created++;
      console.log(`  ${dateStr}: created${alternateMasses ? ` with ${alternateMasses.length} Mass(es) saved` : ""}`);
    } else {
      const fieldPatch = {};
      for (const [key, value] of Object.entries(patch)) {
        fieldPatch[`readings.en.${key}`] = value;
      }
      if (vigilReadings && (!existingData.vigilReadings || existingData.vigilReadings.length === 0)) {
        fieldPatch.vigilReadings = vigilReadings;
      }
      if (alternateMasses && (!existingData.alternateMasses || existingData.alternateMasses.length === 0)) {
        fieldPatch.alternateMasses = alternateMasses;
      }
      if (Object.keys(fieldPatch).length > 0) {
        await docRef.update(fieldPatch);
        filled++;
        console.log(`  ${dateStr}: filled in ${Object.keys(fieldPatch).join(", ")}`);
      } else {
        unchanged++;
        console.log(`  ${dateStr}: already complete, nothing to add`);
      }
    }
    await sleep(1200);
  }

  console.log("\n--- Done ---");
  console.log(`Dates found: ${Object.keys(dateUrls).length}`);
  console.log(`Created: ${created}, Filled in: ${filled}, Already complete: ${unchanged}`);
  console.log(`Failures: ${failures.length}`);
  if (failures.length > 0) {
    console.log("\nFirst 30 failures:");
    failures.slice(0, 30).forEach((f) => console.log(`  ${f}`));
    if (failures.length === Object.keys(dateUrls).length) {
      console.log(
        "\nEvery single date failed the same way USCCB failed from the " +
        "Cloud Function - if these are also all 403, that means the block " +
        "isn't specific to Google Cloud's IPs after all, and running this " +
        "from your own computer doesn't get around it either."
      );
    }
  }
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("Failed:", e);
  process.exit(1);
});
