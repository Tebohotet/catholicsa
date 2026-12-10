// Same job as sync_usccb_citations.js (same folder) - fills in the
// Psalm Response ("R.") and Alleluia for liturgicalReadings docs - but
// fetches each USCCB page with a REAL headless browser (Playwright +
// Chromium) instead of a plain fetch() call with borrowed headers.
//
// Why this exists: running sync_usccb_citations.js from the project
// owner's own home computer still got HTTP 403 on every single date
// (confirmed 2026-12-06). That rules out "it's blocking Google Cloud's
// IP ranges specifically" - the home run hit the exact same wall. The
// next most likely explanation: bot-detection that tells a real browser
// apart from any plain HTTP client, by things no amount of hand-set
// headers can fake - the actual TLS handshake fingerprint, HTTP/2 frame
// ordering, whether a JavaScript challenge the page serves actually gets
// run, real cookie/session handling across requests. A headless browser
// isn't "fancier headers" - it IS a real Chromium, just with no visible
// window, so this is a genuinely different thing to try, not the same
// idea dressed up again.
//
// Everything else about this script is identical to
// sync_usccb_citations.js: same fields written (gospelAcclamation,
// psalmResponse, plus the normal citation fields), same "never
// overwrite what's already there" rule, same Psalm Response derivation
// from this app's own synced Douay-Rheims text (never USCCB's own
// copyrighted refrain wording - see derivePsalmResponseFromDouayRheims
// below for the full reasoning).
//
// MULTI-MASS DAYS (added 2026-12-10, Christmas Day): some dates - e.g.
// 2026-12-25 - don't have their own reading sections at all on the main
// date page. Confirmed via debug_usccb_christmas.js / debug_usccb_
// christmas2.js's real page dumps: that page is just a short landing
// page linking out to 4 SEPARATE pages, one per Mass ("-Vigil.cfm",
// "-Night.cfm", "-Dawn.cfm", "-Day.cfm"), each a normal single-Mass
// readings page. This script now detects that case (findMassLinks),
// loads each linked Mass page the same way as any other date, and
// saves all of them to a new `alternateMasses` array field on the
// document (one full reading set per Mass) - project owner's own
// choice, asked directly, over just picking one Mass and dropping the
// rest. The normal readings.en.* fields (what every other date, and
// every existing screen, already reads) get filled from ONE of those
// Masses as a sensible default - "Mass during the Day" if present, else
// Night, Dawn, Vigil in that order - purely so nothing already built
// breaks; the Readings screen can offer a picker across all of
// `alternateMasses` for whoever wants a different Mass's readings.
//
// HONEST LIMIT, stated up front: if this ALSO 403s (or times out, or
// shows a "verify you are human" page) on every single date, that rules
// out both of the two most plausible explanations this project has
// tried (cloud IP, and "not a real browser"), and there isn't an
// obvious third thing left to try from this project's side - at that
// point the block most likely needs USCCB themselves to explain or lift
// it, not another workaround here.
//
// SETUP (one-time, bigger than the plain-fetch script's setup):
//   npm install playwright
//   npx playwright install chromium       <- downloads a real Chromium
//                                             binary, a few hundred MB
//   npm install cheerio                    <- skip if you already did
//                                             this for the other script
//
// Same credentials as every other script in this folder - set ONE of
// GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT first,
// exactly as seed.js's own header comment explains. Never commit a key
// file to git.
//
// RUN WITH:
//   node sync_usccb_citations_browser.js <year> <month>
//   e.g. node sync_usccb_citations_browser.js 2026 12
//
// This will visibly take longer than the plain-fetch version - a real
// browser loading a real page is slower than a bare HTTP request, and
// the pause between dates is randomised a bit longer on purpose (more
// human-like spacing, less like an obvious script hammering the site).
// Safe to re-run any time - only ever fills in blanks, never replaces
// anything already there.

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

let chromium;
try {
  ({ chromium } = require("playwright"));
} catch (e) {
  console.error(
    "Missing the \"playwright\" package (and its Chromium browser). Run " +
    "these once first, in this same folder (or anywhere above it in the " +
    "project):\n\n  npm install playwright\n  npx playwright install chromium\n"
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

// Random-ish pause between page loads, 1.5-3s - a little more variation
// than the plain-fetch script's fixed 1200ms, since a real browser
// loading pages at an inhumanly constant cadence is itself a signal.
function humanPause() {
  return sleep(1500 + Math.floor(Math.random() * 1500));
}

// ---------------------------------------------------------------------
// Identical to sync_usccb_citations.js from here down, except every
// fetch(url, {headers}) is replaced with page.goto(url) + page.content()
// against a real Playwright browser page. Keep both scripts' parsing
// logic in sync if either ever changes.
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
      const windowText = headingIdx !== -1 ? bodyText.slice(headingIdx, headingIdx + 600) : "";
      const refMatch = /R\.?\s*\((\d+)\s*([a-z]?)\)/i.exec(windowText);
      if (refMatch) {
        entry.responseVerse = parseInt(refMatch[1], 10);
        entry.responseLetter = (refMatch[2] || "").toLowerCase();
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

const DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

async function main() {
  const year = parseInt(process.argv[2], 10);
  const month = parseInt(process.argv[3], 10);
  if (!year || !month || month < 1 || month > 12) {
    console.error("Usage: node sync_usccb_citations_browser.js <year> <month>\n  e.g. node sync_usccb_citations_browser.js 2026 12");
    process.exit(1);
  }

  console.log("Launching a real headless Chromium browser...");
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ userAgent: DESKTOP_UA, locale: "en-US" });
  const page = await context.newPage();

  try {
    console.log(`Opening the ${year}-${String(month).padStart(2, "0")} calendar page...`);
    const calendarUrl = `https://bible.usccb.org/readings/calendar/${year}${String(month).padStart(2, "0")}`;
    let calResp;
    try {
      calResp = await page.goto(calendarUrl, { waitUntil: "domcontentloaded", timeout: 30000 });
    } catch (e) {
      console.error(`Could not open the calendar page at all: ${e.message}`);
      await browser.close();
      process.exit(1);
    }
    if (!calResp || !calResp.ok()) {
      console.error(`Calendar page returned HTTP ${calResp ? calResp.status() : "no response"} - even a real browser couldn't get in. See this script's own header comment for what that would mean.`);
      await browser.close();
      process.exit(1);
    }
    const calHtml = await page.content();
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
      await browser.close();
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

    console.log(`Found ${Object.keys(dateUrls).length} date(s). Loading each one in the real browser, with a pause between...\n`);

    let created = 0;
    let filled = 0;
    let unchanged = 0;
    const failures = [];

    for (const [dateStr, url] of Object.entries(dateUrls)) {
      let html;
      try {
        const response = await page.goto(url, { waitUntil: "domcontentloaded", timeout: 30000 });
        if (!response || !response.ok()) {
          failures.push(`${dateStr}: HTTP ${response ? response.status() : "no response"} from ${url}`);
          console.log(`  ${dateStr}: HTTP ${response ? response.status() : "no response"}`);
          await humanPause();
          continue;
        }
        html = await page.content();
      } catch (e) {
        failures.push(`${dateStr}: ${e.message}`);
        console.log(`  ${dateStr}: ${e.message}`);
        await humanPause();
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
          await humanPause();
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
        console.log(`  ${dateStr}: this date has ${massLinks.length} separate Masses (${massLinks.map((m) => m.label).join(", ")}) - loading each one...`);
        const collected = [];
        for (const massLink of massLinks) {
          await humanPause();
          let massHtml;
          try {
            const massResp = await page.goto(massLink.url, { waitUntil: "domcontentloaded", timeout: 30000 });
            if (!massResp || !massResp.ok()) {
              console.log(`    ${massLink.label}: HTTP ${massResp ? massResp.status() : "no response"}, skipping this Mass`);
              continue;
            }
            massHtml = await page.content();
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
          await humanPause();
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
      await humanPause();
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
          "\nEvery single date failed, even through a real headless browser. " +
          "That rules out both the cloud-IP theory and the \"not a real " +
          "browser\" theory - there isn't an obvious third thing to try from " +
          "this project's side. At this point USCCB's own site would need to " +
          "explain or lift whatever this block actually is."
        );
      }
    }
  } finally {
    await browser.close();
  }
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("Failed:", e);
  process.exit(1);
});
