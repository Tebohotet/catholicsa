// Responsorial Psalm refrain ("℟.") helpers, shared by
// functions/index.js's syncUsccbCitations and both lib/seed USCCB sync
// scripts. No dependencies on purpose, so the seed scripts can require
// it straight from this folder.
//
// Why this file exists (2026-12-31): the old refrain regex,
// /R\.?\s*\((\d+)\s*([a-z]?)\)/i, only understood a bare same-chapter
// verse number like "R. (8)". On 12 December 2026 USCCB's refrain was
// "R. (15:9d)" - Judith chapter 15, while the main citation was Judith
// 13 - so nothing matched and psalmResponse stayed empty. The old lookup
// also always read the Book of Psalms, even when the "psalm" was really
// a canticle from another book (Isaiah 12, Luke 1, Daniel 3, Judith 13,
// and so on), so a match would have pulled the wrong book's verse.
//
// Only the refrain's reference (book, chapter, verse) is ever read from
// USCCB's page, never its wording, which has its own ICEL copyright.
// The wording stored is the app's own public-domain Douay-Rheims verse.

/** Same mapping as lib/utils/psalm_numbering.dart. Keep both in sync. */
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

// Modern (USCCB/NABRE) book names and common abbreviations -> this app's
// manifest codes. Only books that can plausibly fill the Responsorial
// Psalm slot are listed. An unknown name returns null, so the refrain is
// left blank rather than looked up in the wrong book.
const BOOK_CODES = {
  "psalm": "psa", "psalms": "psa", "ps": "psa", "pss": "psa",
  "exodus": "exo", "ex": "exo", "exod": "exo",
  "deuteronomy": "deu", "dt": "deu", "deut": "deu",
  "1 samuel": "1sa", "1 sm": "1sa", "1 sam": "1sa",
  "1 chronicles": "1ch", "1 chr": "1ch",
  "tobit": "tob", "tb": "tob", "tob": "tob",
  "judith": "jdt", "jdt": "jdt",
  "wisdom": "wis", "wis": "wis",
  "sirach": "sir", "sir": "sir",
  "isaiah": "isa", "is": "isa", "isa": "isa",
  "jeremiah": "jer", "jer": "jer",
  "daniel": "dan", "dn": "dan", "dan": "dan",
  "jonah": "jon", "jon": "jon",
  "habakkuk": "hab", "hab": "hab",
  "luke": "luk", "lk": "luk",
  "ephesians": "eph", "eph": "eph",
  "philippians": "php", "phil": "php",
  "colossians": "col", "col": "col",
  "1 peter": "1pe", "1 pt": "1pe",
  "revelation": "rev", "rv": "rev", "rev": "rev",
};

// Books whose Douay-Rheims (Vulgate) verse numbers don't line up with the
// NABRE numbers USCCB cites. Same list as readings_screen.dart's
// _unreliableVerseNumbering, which hides the inline verse preview for
// these books for the same reason. A refrain from one of these is left
// blank for an admin to fill in by hand, rather than showing an
// unrelated verse.
const UNRELIABLE_NUMBERING = new Set(["tob", "jdt", "1ma", "2ma", "wis", "sir", "bar"]);

function bookCodeFor(name) {
  const key = String(name || "").toLowerCase().replace(/\./g, "").replace(/\s+/g, " ").trim();
  return BOOK_CODES[key] || null;
}

/**
 * Splits "Judith 13:18bcde, 19" or "1 Samuel 2:1, 4-5" into
 * { bookName, chapter }. Returns null if it can't.
 */
function parseMainCitation(citation) {
  const m = /^\s*((?:[1-3]\s*)?[A-Za-z][A-Za-z.\s]*?)\s*(\d+)\s*:/.exec(citation || "");
  if (!m) return null;
  return { bookName: m[1].trim(), chapter: parseInt(m[2], 10) };
}

/**
 * Finds the refrain reference in plain page text that starts at the
 * "Responsorial Psalm" heading. Understands:
 *   "R. (8)"            same chapter as the main citation
 *   "R. (26a)"          with a clause letter
 *   "R. (cf. 8a)"       "cf." / "see" prefix
 *   "R. (15:9d)"        a different chapter of the same book
 *   "R. (Isaiah 12:6)"  a different book (also "Is 12:6")
 * Returns { label, bookName, chapter, verse, letter } - bookName and
 * chapter are null when the refrain doesn't give them - or null.
 * label is the reference exactly as it should be shown, e.g. "15:9d".
 */
function parseRefrainReference(windowText) {
  const outer = /(?:^|[^A-Za-z])(?:R\.?|℟\.?)\s*\(([^)]{1,40})\)/.exec(windowText || "");
  if (!outer) return null;
  const inner = outer[1].replace(/^\s*(?:cf\.?|see)\s*/i, "").trim();
  const m = /^(?:((?:[1-3]\s*)?[A-Za-z][A-Za-z.\s]*?)\s+)?(?:(\d+)\s*:\s*)?(\d+)\s*([a-z]*)/i.exec(inner);
  if (!m) return null;
  const bookName = m[1] ? m[1].trim() : null;
  const chapter = m[2] ? parseInt(m[2], 10) : null;
  const verse = parseInt(m[3], 10);
  const letter = (m[4] || "").toLowerCase();
  const label = `${bookName ? `${bookName} ` : ""}${chapter !== null ? `${chapter}:` : ""}${verse}${letter}`;
  return { label, bookName, chapter, verse, letter };
}

/**
 * Works out where in the app's Douay-Rheims text a refrain's verse lives.
 * Returns { bookCode, chapter, verse } or { skip: reason } when it can't
 * be looked up safely.
 */
function resolveRefrainLookup(psalmCitation, refrain) {
  if (!refrain) return { skip: "no refrain reference found" };
  const main = parseMainCitation(psalmCitation);
  const bookName = refrain.bookName || (main && main.bookName);
  const chapter = refrain.chapter !== null && refrain.chapter !== undefined ? refrain.chapter : (main && main.chapter);
  if (!bookName || !chapter) return { skip: `can't read the psalm citation "${psalmCitation}"` };
  const bookCode = bookCodeFor(bookName);
  if (!bookCode) return { skip: `unknown book "${bookName}"` };
  if (UNRELIABLE_NUMBERING.has(bookCode)) {
    return { skip: `${bookName} verse numbers differ in Douay-Rheims, so the refrain is left for an admin` };
  }
  if (bookCode === "psa") {
    const mapped = hebrewToDouayRheimsPsalm(chapter, refrain.verse);
    return { bookCode, chapter: mapped.chapter, verse: mapped.verse };
  }
  return { bookCode, chapter, verse: refrain.verse };
}

/**
 * Looks the refrain verse up in Firestore's synced Douay-Rheims text and
 * returns the psalmResponse string, e.g. "(8) Shew us, O Lord...", or
 * null when there's nothing safe to fill in.
 */
async function derivePsalmResponseFromDouayRheims(db, psalmCitation, refrain) {
  const target = resolveRefrainLookup(psalmCitation, refrain);
  if (target.skip) return null;
  const chapterDoc = await db
    .collection("bibleTranslations").doc("douayRheims")
    .collection("books").doc(target.bookCode)
    .collection("chapters").doc(String(target.chapter))
    .get();
  if (!chapterDoc.exists) return null;
  const verses = (chapterDoc.data() || {}).verses || {};
  const verseText = verses[String(target.verse)];
  if (!verseText) return null;
  // The letter marks which clause the official refrain quotes. That
  // excerpt can't be reproduced, so the whole Douay-Rheims verse is used.
  return `(${refrain.label}) ${verseText}`;
}

module.exports = {
  hebrewToDouayRheimsPsalm,
  bookCodeFor,
  parseMainCitation,
  parseRefrainReference,
  resolveRefrainLookup,
  derivePsalmResponseFromDouayRheims,
};
