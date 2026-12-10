// One-off DEBUG script, follow-up to debug_usccb_christmas.js. Makes no
// writes to Firestore - just prints more of the real page for Christmas
// Day, since the first debug pass showed something important: the page
// lists four Mass names as PLAIN TEXT ("Vigil Mass", "Mass during the
// Night", "Mass at Dawn", "Mass during the Day") but NONE of them is an
// h1-h4 heading, and no "Reading I" / "Responsorial Psalm" / "Gospel"
// text showed up anywhere in the first 3000 characters either - meaning
// either (a) the actual reading content for each Mass is below that
// 3000-character cutoff, (b) it only gets added to the page by
// client-side JavaScript after a tab/accordion is interacted with (so a
// plain page load - even with domcontentloaded already fired - would
// never see it at all), or (c) it uses some other tag/class entirely
// that the first debug pass didn't check for.
//
// This script checks all three possibilities directly:
//  1. Waits for "networkidle" (gives any lazy JS content more time to
//     load) instead of just "domcontentloaded", then re-checks.
//  2. Searches the FULL plain page text (not just the first 3000 chars)
//     for "Reading I", "Responsorial Psalm", and "Gospel", and prints a
//     window around each if found.
//  3. Prints the raw HTML (not just .textContent) around the first
//     occurrence of "Vigil Mass" in the page source, so the real
//     tag/class wrapping each Mass section can be seen directly.
//
// SETUP: same as the other debug scripts - needs playwright + its
// Chromium already installed. Does NOT touch Firestore.
//
// RUN WITH:
//   node debug_usccb_christmas2.js 2026 12 25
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
    console.error("Usage: node debug_usccb_christmas2.js <year> <month> <day>\n  e.g. node debug_usccb_christmas2.js 2026 12 25");
    process.exit(1);
  }
  const yy = String(year).slice(-2);
  const url = `https://bible.usccb.org/bible/readings/${String(month).padStart(2, "0")}${String(day).padStart(2, "0")}${yy}.cfm`;

  console.log(`Loading ${url} in a real headless browser, waiting for network to go idle...\n`);
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ userAgent: DESKTOP_UA, locale: "en-US" });
  const page = await context.newPage();

  try {
    const resp = await page.goto(url, { waitUntil: "networkidle", timeout: 45000 });
    if (!resp || !resp.ok()) {
      console.error(`Page returned HTTP ${resp ? resp.status() : "no response"} - can't debug a page that didn't load.`);
      await browser.close();
      process.exit(1);
    }

    // Give any late client-side rendering an extra moment on top of
    // networkidle, just in case.
    await page.waitForTimeout(1500);

    const bodyText = await page.evaluate(() => document.body.innerText);
    console.log(`Full plain page text length: ${bodyText.length} characters\n`);

    for (const needle of ["Reading I", "Responsorial Psalm", "Gospel", "Vigil Mass", "Mass during the Night", "Mass at Dawn", "Mass during the Day"]) {
      const idx = bodyText.indexOf(needle);
      console.log(`"${needle}": ${idx === -1 ? "NOT FOUND in plain text" : `found at character ${idx}`}`);
      if (idx !== -1) {
        console.log(`  context: ...${bodyText.slice(Math.max(0, idx - 80), idx + 200).replace(/\n+/g, " / ")}...`);
      }
    }

    const html = await page.content();
    console.log(`\nFull raw HTML length: ${html.length} characters\n`);

    const htmlIdx = html.indexOf("Vigil Mass");
    if (htmlIdx === -1) {
      console.log('"Vigil Mass" not found anywhere in the raw HTML at all (so it is injected by JS after the page already finished loading, or it is inside an iframe/shadow DOM).');
    } else {
      console.log("=== Raw HTML around the first \"Vigil Mass\" (2500 characters) ===");
      console.log(html.slice(Math.max(0, htmlIdx - 1000), htmlIdx + 1500));
    }

    // Also check for iframes, since some USCCB-style pages load
    // secondary content that way.
    const iframeCount = await page.evaluate(() => document.querySelectorAll("iframe").length);
    console.log(`\nNumber of <iframe> elements on the page: ${iframeCount}`);
  } finally {
    await browser.close();
  }
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("Failed:", e);
  process.exit(1);
});
