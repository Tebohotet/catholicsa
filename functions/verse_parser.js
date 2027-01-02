// Splits one book's raw Douay-Rheims (Gutenberg #8300) text into
// { chapter: { verse: text } }. Pulled out of syncFullBible in
// index.js (2027-01-02) unchanged, so the Psalms-only source-typo
// handling can be unit-tested: see verse_parser.test.js
// (cd functions && node --test).
//
// needsReview: an array the caller already collects warnings in;
// Psalms duplicates that aren't a known case are pushed onto it.
function parseBookVerses(bookText, bookCode, chapterHeadingStrip, needsReview) {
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
  return chapters;
}

module.exports = { parseBookVerses };
