// Run with: cd functions && node --test verse_parser.test.js
//
// Covers the Douay-Rheims Psalms source typos listed in PROJECT_STATUS.md
// ("Fix Douay-Rheims Psalms source typos the sync parser can't read").
// The sample text is made up around each real marker shape - it is not
// the Gutenberg text itself.
const test = require("node:test");
const assert = require("node:assert/strict");
const { parseBookVerses } = require("./verse_parser");

const psalmsHeading = /\s*Psalms\s+Chapter\s+\d+\b[\s\S]*$/;

function parsePsalms(text) {
  const needsReview = [];
  const chapters = parseBookVerses(text, "psa", psalmsHeading, needsReview);
  return { chapters, needsReview };
}

test("ordinary strict markers still parse", () => {
  const { chapters, needsReview } = parsePsalms("1:1. Blessed is the man. 1:2. But his will is in the law. ");
  assert.equal(chapters[1][1], "Blessed is the man.");
  assert.equal(chapters[1][2], "But his will is in the law.");
  assert.deepEqual(needsReview, []);
});

for (const [ch, v] of [[3, 2], [3, 3], [80, 10], [108, 16], [138, 8], [142, 4], [145, 1]]) {
  test(`marker missing its trailing period: ${ch}:${v}`, () => {
    const text = `${ch}:${v - 1 || 0}. Verse before. ${ch}:${v} The verse that used to vanish. ${ch}:${v + 1}. Verse after. `;
    const { chapters } = parsePsalms(text);
    assert.equal(chapters[ch][v], "The verse that used to vanish.");
    assert.equal(chapters[ch][v + 1], "Verse after.");
    // Not absorbed into the verse before it.
    assert.equal(chapters[ch][v - 1 || 0], "Verse before.");
  });
}

test("stray space after the colon: 118: 41.", () => {
  const { chapters } = parsePsalms("118:40. Behold I have longed. 118: 41. Let thy mercy also come upon me. 118:42. So shall I answer. ");
  assert.equal(chapters[118][40], "Behold I have longed.");
  assert.equal(chapters[118][41], "Let thy mercy also come upon me.");
  assert.equal(chapters[118][42], "So shall I answer.");
});

test("period instead of colon: 142.11.", () => {
  const { chapters } = parsePsalms("142:10. Teach me to do thy will. 142.11. For thy name's sake. 142:12. And in thy mercy. ");
  assert.equal(chapters[142][10], "Teach me to do thy will.");
  assert.equal(chapters[142][11], "For thy name's sake.");
});

test("Psalm 6:6 misprinted as a second 5:5. is stored as 6:6", () => {
  const text =
    "5:5. For thou art not a God that willest iniquity. 5:6. Neither shall the wicked dwell near thee. " +
    "6:5. Turn to me, O Lord. 5:5. For there is no one in death, that is mindful of thee. 6:7. I have laboured in my groanings. ";
  const { chapters, needsReview } = parsePsalms(text);
  assert.equal(chapters[5][5], "For thou art not a God that willest iniquity.");
  assert.equal(chapters[6][6], "For there is no one in death, that is mindful of thee.");
  assert.equal(chapters[6][5], "Turn to me, O Lord.");
  assert.deepEqual(needsReview, []);
});

test("Vulgate Psalm 9's restarted numbering is moved to 9:22+", () => {
  const { chapters } = parsePsalms("9:1. I will give praise. 9:2. I will be glad. 9:1. Why, O Lord, hast thou retired afar off? ");
  assert.equal(chapters[9][1], "I will give praise.");
  assert.equal(chapters[9][22], "Why, O Lord, hast thou retired afar off?");
});

test("any other Psalms duplicate keeps the first and is flagged", () => {
  const { chapters, needsReview } = parsePsalms("20:10. First one. 20:11. Next. 20:10. Second one. ");
  assert.equal(chapters[20][10], "First one.");
  assert.equal(needsReview.length, 1);
  assert.match(needsReview[0], /Psalms 20:10 appears twice/);
});

test("chapter heading is stripped off the last verse", () => {
  const { chapters } = parsePsalms("50:21. Then shall they lay calves upon thy altar. Psalms Chapter 51 Quid gloriaris. 51:1. Unto the end. ");
  assert.equal(chapters[50][21], "Then shall they lay calves upon thy altar.");
});

test("other books keep the strict regex (no loosening outside Psalms)", () => {
  const needsReview = [];
  const chapters = parseBookVerses(
    "1:1. In the beginning. 1:2 Not a marker outside Psalms. 1:3. And God said. ",
    "gen",
    /\s*Genesis\s+Chapter\s+\d+\b[\s\S]*$/,
    needsReview
  );
  assert.equal(chapters[1][1], "In the beginning. 1:2 Not a marker outside Psalms.");
  assert.equal(chapters[1][2], undefined);
  assert.equal(chapters[1][3], "And God said.");
});
