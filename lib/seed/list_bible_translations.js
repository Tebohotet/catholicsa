// Read-only. Lists every document in the `bibleTranslations` collection,
// with how many books it actually has text for - so the project owner can
// see exactly which one is the real, in-use Douay-Rheims (Challoner
// Revision), and confirm the real document id of the duplicate "Douay-
// Rheims (public domain)" and "KJV (public domain)" entries before anyone
// deletes anything. Run this first; delete_bible_translation.js (same
// folder) does the actual deleting, and takes the id this script prints,
// not a guess.
//
// Run with: node list_bible_translations.js
// Needs the same credentials as seed.js in this same folder - set ONE of
// GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT first, exactly
// as seed.js's own header comment explains. Never commit a key file to git.
//
// Makes no writes at all - safe to run as many times as you like.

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

async function main() {
  const snap = await db.collection("bibleTranslations").get();
  if (snap.empty) {
    console.log("No documents in bibleTranslations at all.");
    return;
  }
  console.log(`Found ${snap.size} translation(s) in bibleTranslations:\n`);
  for (const doc of snap.docs) {
    const data = doc.data();
    const booksSnap = await doc.ref.collection("books").get();
    let chapterCount = 0;
    for (const bookDoc of booksSnap.docs) {
      const chaptersSnap = await bookDoc.ref.collection("chapters").get();
      chapterCount += chaptersSnap.size;
    }
    console.log(`id: ${doc.id}`);
    console.log(`  name: ${data.name ?? "(no name field)"}`);
    console.log(`  isPublicDomain: ${data.isPublicDomain ?? "(not set)"}`);
    console.log(`  licenseNote: ${data.licenseNote ?? "(none)"}`);
    console.log(`  books with any text: ${booksSnap.size}, total chapters: ${chapterCount}`);
    console.log("");
  }
  console.log(
    "Copy the id of whichever entry you don't want (e.g. the duplicate " +
    "Douay-Rheims and the KJV one), and pass each to:\n" +
    "  node delete_bible_translation.js <id>\n" +
    "one at a time. The one with the most books/chapters and the name " +
    "'Douay-Rheims (Challoner Revision)' is the real one - don't delete that one."
  );
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("Failed:", e);
  process.exit(1);
});
