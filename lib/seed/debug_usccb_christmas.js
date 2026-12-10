// One-off DEBUG script, not part of the normal workflow. Makes no writes
// to Firestore - just prints the real page structure of a date that
// sync_usccb_citations_browser.js reported as "no reading sections
// found", so the one remaining gap (2026-12-25, Christmas Day) can be
// fixed from real evidence instead of a guess.
//
// Why this exists: every other December 2026 date was handled correctly
// by the sync script (psalmResponse and gospelAcclamation both filling
// in where missing), but 2026-12-25 came back as "no reading sections
// found" - meaning the script's h2/h3/h4 heading scan found nothing
// matching SECTION_NAMES, or found headings but no citation link
// shortly after any of them. Christmas has multiple Masses (Vigil,
// Night/Midnight, Dawn, Day), so the real page likely nests each Mass's
// own "Reading I" / "Responsorial Psalm" / "Gospel" headings under a
// Mass-name heading, or labels them differently - this just prints what
// is really there.
//
// SETUP: same as sync_usccb_citations_browser.js - needs playwright +
// its Chromium already installed (npx playwright install chromium).
// Does NOT need Firebase credentials at all - makes no Firestore calls.
//
// RUN WITH:
//   node debug_usccb_christmas.js 2026 12 25
//
// Paste the FULL output back.

let chromium;
try {
  ({ chromium } = require("playwright"));
} catch (e) {
  console.error("Missing \"playwright\" - run: npm install playwright && npx playwright install chromium");
  process.exit(1);
}

const DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

async function main() {
  const year = parseInt(process.argv[2], 10);
  const month = parseInt(process.argv[3], 10);
  const day = parseInt(process.argv[4], 10);
  if (!year || !month || !day) {
    console.error("Usage: node debug_usccb_christmas.js <year> <month> <day>\n  e.g. node debug_usccb_christmas.js 2026 12 25");
    process.exit(1);
  }
  const yy = String(year).slice(-2);
  const url = `https://bible.usccb.org/bible/readings/${String(month).padStart(2, "0")}${String(day).padStart(2, "0")}${yy}.cfm`;

  console.log(`Loading ${url} in a real headless browser...\n`);
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ userAgent: DESKTOP_UA, locale: "en-US" });
  const page = await context.newPage();

  try {
    const resp = await page.goto(url, { waitUntil: "domcontentloaded", timeout: 30000 });
    if (!resp || !resp.ok()) {
      console.error(`Page returned HTTP ${resp ? resp.status() : "no response"} - can't debug a page that didn't load.`);
      await browser.close();
      process.exit(1);
    }

    // Print every h1/h2/h3/h4 on the page, in document order, each with
    // its tag name and what immediately follows it (the next element's
    // tag + first 150 chars of text) - enough to see the real heading
    // hierarchy (e.g. "Vigil Mass" as an h2, with "Reading I" as an h3
    // underneath it) without dumping the whole page.
    const result = await page.evaluate(() => {
      const headings = Array.from(document.querySelectorAll("h1, h2, h3, h4"));
      return headings.map((h) => {
        const next = h.nextElementSibling;
        return {
          tag: h.tagName,
          text: h.textContent.trim(),
          nextTag: next ? next.tagName : null,
          nextText: next ? next.textContent.trim().slice(0, 150) : null,
          nextHasLink: next ? !!next.querySelector("a[href*='/bible/']") : false,
        };
      });
    });

    console.log(`Found ${result.length} heading(s) (h1-h4) on this page, in order:\n`);
    result.forEach((r, i) => {
      console.log(`${i + 1}. <${r.tag}> "${r.text}"`);
      console.log(`   next element: <${r.nextTag}> "${r.nextText}" (has /bible/ link: ${r.nextHasLink})`);
    });

    // Also dump the first 3000 characters of plain body text as a
    // cross-check, in case the real structure uses something other than
    // h1-h4 for section headings (e.g. bold paragraphs, divs with a
    // class) that the selector above would miss entirely.
    const bodyText = await page.evaluate(() => document.body.innerText);
    console.log("\n=== First 3000 characters of plain page text (for cross-checking) ===");
    console.log(bodyText.slice(0, 3000));
  } finally {
    await browser.close();
  }
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("Failed:", e);
  process.exit(1);
});
