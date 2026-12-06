// Deletes ONE bibleTranslations document, plus its entire books/chapters
// subcollection tree underneath it - the project owner's own ask: "Can I
// be able to remove other bibles and only have the free one, incase
// auditors come and ask." There's no delete button in the admin UI for
// this (BibleManagementSection can only add a translation, never remove
// one), so this is a one-off script instead, same pattern as the other
// scripts in this folder.
//
// ALWAYS run list_bible_translations.js (same folder) first to see the
// real document ids and how much text each one actually has - this
// script takes an id, not a name, specifically so a typo in the name
// can't silently match (and delete) the wrong one.
//
// Run with: node delete_bible_translation.js <translationId>
//   e.g.   node delete_bible_translation.js douayrheims2
//
// Needs the same credentials as seed.js in this same folder - set ONE of
// GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT first, exactly
// as seed.js's own header comment explains. Never commit a key file to git.
//
// Safety built in: prints the full document (name, book/chapter count)
// and waits 8 seconds before deleting anything, so there's a real window
// to Ctrl+C out of it if it's the wrong one. Deletes chapters, then
// books, then the translation document itself, in that order, and prints
// a running count as it goes. This is irreversible - there is no undo,
// and no separate backup is made by this script.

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

async function main() {
  const id = process.argv[2];
  if (!id) {
    console.error(
      "Usage: node delete_bible_translation.js <translationId>\n" +
      "Run list_bible_translations.js first to see the real ids."
    );
    process.exit(1);
  }

  const ref = db.collection("bibleTranslations").doc(id);
  const doc = await ref.get();
  if (!doc.exists) {
    console.error(`No bibleTranslations document with id "${id}". Run list_bible_translations.js to see the real ids.`);
    process.exit(1);
  }
  const data = doc.data();

  const booksSnap = await ref.collection("books").get();
  let chapterCount = 0;
  for (const bookDoc of booksSnap.docs) {
    const chaptersSnap = await bookDoc.ref.collection("chapters").get();
    chapterCount += chaptersSnap.size;
  }

  console.log("About to permanently delete:");
  console.log(`  id: ${id}`);
  console.log(`  name: ${data.name ?? "(no name field)"}`);
  console.log(`  isPublicDomain: ${data.isPublicDomain ?? "(not set)"}`);
  console.log(`  books: ${booksSnap.size}, chapters: ${chapterCount}`);
  console.log("\nIf this is the wrong one, press Ctrl+C now. Deleting in 8 seconds...");
  await sleep(8000);

  let deletedChapters = 0;
  for (const bookDoc of booksSnap.docs) {
    const chaptersSnap = await bookDoc.ref.collection("chapters").get();
    const batch = db.batch();
    for (const chapterDoc of chaptersSnap.docs) {
      batch.delete(chapterDoc.ref);
      deletedChapters++;
    }
    if (chaptersSnap.size > 0) await batch.commit();
    await bookDoc.ref.delete();
  }
  await ref.delete();

  console.log(`\nDone. Deleted ${deletedChapters} chapter(s) across ${booksSnap.size} book(s), plus the translation document itself ("${id}").`);
  console.log("Reload the Bible tab's translation picker to confirm it's gone from the list.");
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("Failed:", e);
  process.exit(1);
});
