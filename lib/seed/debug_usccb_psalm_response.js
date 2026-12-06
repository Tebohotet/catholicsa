// One-off DEBUG script, not part of the normal workflow. Makes no
// writes to Firestore at all - just prints what the real USCCB page
// actually looks like around "Responsorial Psalm", so the refrain-verse
// regex in sync_usccb_citations_browser.js (and the Cloud Function it
// was ported from) can be fixed against the REAL current page structure
// instead of guessed at again.
//
// Why this exists: the browser-based sync (2026-12-06 run) successfully
// filled in gospelAcclamation for 13 of 31 December dates - so the real
// block is gone - but never once filled in psalmResponse, on ANY date,
// including today's (Dec 6) which the original ask was about. That
// means the `/R\.?\s*\((\d+)\s*([a-z]?)\)/i` pattern this project
// assumed USCCB's refrain citation would look like ("R. (8) Lord, let
// us see...") isn't matching the page's real, current text - something
// about the actual format is different from what was assumed when that
// regex was written (added 2026-12-06, but never actually verified
// against a real live page until now, since every earlier attempt hit
// the 403 block before any of this logic could even run).
//
// SETUP: same as sync_usccb_citations_browser.js - needs playwright +
// its Chromium already installed (npx playwright install chromium).
// Does NOT need Firebase credentials at all - makes no Firestore calls.
//
// RUN WITH:
//   node debug_usccb_psalm_response.js <year> <month> <day>
//   e.g. node debug_usccb_psalm_response.js 2026 12 6
//
// Paste the FULL output back - that's enough to fix the real pattern
// without guessing a third time.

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
    console.error("Usage: node debug_usccb_psalm_response.js <year> <month> <day>\n  e.g. node debug_usccb_psalm_response.js 2026 12 6");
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

    // Find every h2/h3/h4 whose text matches "responsorial psalm", and
    // for each one, print: the heading's own outerHTML, then the next
    // 5 siblings' outerHTML in full (not just .text()) - the exact
    // thing the real sync logic can't see today (it only ever reads
    // .text(), never the actual markup), so this is the one debug step
    // that can show whether the refrain verse is sitting in an
    // attribute, a different tag, an image, or just worded differently
    // than "R. (N)".
    const result = await page.evaluate(() => {
      const headings = Array.from(document.querySelectorAll("h2, h3, h4"));
      const matches = headings.filter((h) => h.textContent.trim().toLowerCase() === "responsorial psalm");
      return matches.map((h) => {
        const siblings = [];
        let node = h.nextElementSibling;
        for (let i = 0; i < 6 && node; i++) {
          siblings.push({ tag: node.tagName, text: node.textContent.trim(), html: node.outerHTML.slice(0, 2000) });
          node = node.nextElementSibling;
        }
        return { headingHtml: h.outerHTML, siblings };
      });
    });

    if (result.length === 0) {
      console.log('No heading with the exact text "Responsorial Psalm" was found at all on this page. Printing every h2/h3/h4 on the page instead, so the real heading text can be seen:\n');
      const allHeadings = await page.evaluate(() =>
        Array.from(document.querySelectorAll("h2, h3, h4")).map((h) => h.textContent.trim())
      );
      allHeadings.forEach((h) => console.log(`  - "${h}"`));
    } else {
      result.forEach((r, i) => {
        console.log(`=== Responsorial Psalm heading #${i + 1} ===`);
        console.log("Heading HTML:", r.headingHtml);
        console.log("");
        r.siblings.forEach((s, j) => {
          console.log(`--- sibling ${j + 1} (<${s.tag}>) ---`);
          console.log("text():", JSON.stringify(s.text));
          console.log("outerHTML:", s.html);
          console.log("");
        });
      });
    }

    // Also dump the full page text in a ~800-character window around
    // the word "Responsorial" as a second, independent cross-check -
    // in case the refrain text is genuinely nowhere near the heading in
    // the DOM tree, which the sibling-walk above would miss entirely.
    const bodyText = await page.evaluate(() => document.body.innerText);
    const idx = bodyText.toLowerCase().indexOf("responsorial");
    if (idx >= 0) {
      console.log("=== Plain page text window around \"Responsorial\" (for cross-checking) ===");
      console.log(bodyText.slice(Math.max(0, idx - 50), idx + 800));
    }
  } finally {
    await browser.close();
  }
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("Failed:", e);
  process.exit(1);
});
