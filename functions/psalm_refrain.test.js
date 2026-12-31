// Run with: cd functions && node --test psalm_refrain.test.js
const test = require("node:test");
const assert = require("node:assert/strict");
const {
  parseRefrainReference,
  parseMainCitation,
  resolveRefrainLookup,
  derivePsalmResponseFromDouayRheims,
} = require("./psalm_refrain");

test("plain same-chapter refrain still works", () => {
  const r = parseRefrainReference("Responsorial Psalm Psalm 85:9-10, 11-12, 13-14 R. (8) Lord, let us see your kindness");
  assert.deepEqual(r, { label: "8", bookName: null, chapter: null, verse: 8, letter: "" });
});

test("refrain with clause letters and cf.", () => {
  assert.equal(parseRefrainReference("R. (26a) Blessed is he").label, "26a");
  const cf = parseRefrainReference("R. (cf. 1b) The Lord is my shepherd");
  assert.equal(cf.verse, 1);
  assert.equal(cf.letter, "b");
});

test("cross-chapter refrain: 12 Dec 2026, R. (15:9d)", () => {
  const r = parseRefrainReference("Responsorial Psalm Judith 13:18bcde, 19 R. (15:9d) You are the highest honor of our race.");
  assert.deepEqual(r, { label: "15:9d", bookName: null, chapter: 15, verse: 9, letter: "d" });
});

test("refrain citing another book", () => {
  const r = parseRefrainReference("R. (Isaiah 12:6) Cry out with joy");
  assert.equal(r.bookName, "Isaiah");
  assert.equal(r.chapter, 12);
  assert.equal(r.verse, 6);
});

test("the word Responsorial and other words are not mistaken for R.", () => {
  assert.equal(parseRefrainReference("Responsorial Psalm Psalm 23:1-3 Lord (hear us)"), null);
  assert.equal(parseRefrainReference("R. Alleluia, alleluia."), null);
});

test("main citation book and chapter", () => {
  assert.deepEqual(parseMainCitation("1 Samuel 2:1, 4-5, 6-7"), { bookName: "1 Samuel", chapter: 2 });
  assert.deepEqual(parseMainCitation("Psalm 85:9-10"), { bookName: "Psalm", chapter: 85 });
});

test("Psalm refrain maps to Douay-Rheims numbering", () => {
  const t = resolveRefrainLookup("Psalm 85:9-10", parseRefrainReference("R. (8)"));
  assert.deepEqual(t, { bookCode: "psa", chapter: 84, verse: 8 });
});

test("canticle refrain looks in its own book, not Psalms", () => {
  const t = resolveRefrainLookup("Isaiah 12:2-3, 4bcd, 5-6", parseRefrainReference("R. (6) Cry out"));
  assert.deepEqual(t, { bookCode: "isa", chapter: 12, verse: 6 });
  const lk = resolveRefrainLookup("Luke 1:46-48, 49-50", parseRefrainReference("R. (47b) My soul"));
  assert.deepEqual(lk, { bookCode: "luk", chapter: 1, verse: 47 });
});

test("Judith refrain is skipped, not filled with a mismatched verse", () => {
  const t = resolveRefrainLookup("Judith 13:18bcde, 19", parseRefrainReference("R. (15:9d) You are"));
  assert.ok(t.skip);
});

test("unknown book is skipped", () => {
  assert.ok(resolveRefrainLookup("Nowhere 1:1", parseRefrainReference("R. (1)")).skip);
});

function fakeDb(docs) {
  const make = (path) => ({
    collection: (c) => ({ doc: (d) => make(`${path}/${c}/${d}`) }),
    get: async () => ({ exists: path in docs, data: () => docs[path] }),
  });
  return make("");
}

test("derive reads the right book and keeps the cross-chapter label", async () => {
  const db = fakeDb({
    "/bibleTranslations/douayRheims/books/isa/chapters/12": { verses: { 6: "Rejoice, and praise, O thou habitation of Sion" } },
    "/bibleTranslations/douayRheims/books/psa/chapters/84": { verses: { 8: "Shew us, O Lord, thy mercy" } },
  });
  assert.equal(
    await derivePsalmResponseFromDouayRheims(db, "Isaiah 12:2-6", parseRefrainReference("R. (6)")),
    "(6) Rejoice, and praise, O thou habitation of Sion",
  );
  assert.equal(
    await derivePsalmResponseFromDouayRheims(db, "Psalm 85:9-14", parseRefrainReference("R. (8)")),
    "(8) Shew us, O Lord, thy mercy",
  );
  assert.equal(await derivePsalmResponseFromDouayRheims(db, "Judith 13:18", parseRefrainReference("R. (15:9d)")), null);
  assert.equal(await derivePsalmResponseFromDouayRheims(db, "Psalm 85:9", null), null);
});
