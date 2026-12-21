/**
 * Privacy rules (2026-12-21): users/{uid} is private, publicProfiles/{uid} is the public card,
 * and a participant can no longer add people to an old Messages conversation.
 *
 * Requires the Firestore emulator - see README.md in this folder. Run with `npm test`.
 */
const { initializeTestEnvironment, assertFails, assertSucceeds } = require('@firebase/rules-unit-testing');
const { doc, getDoc, getDocs, setDoc, updateDoc, collection, query, orderBy, startAt, endAt, serverTimestamp } = require('firebase/firestore');
const fs = require('fs');
const path = require('path');
const { test, describe, before, after, beforeEach } = require('node:test');

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'catholicsa-privacy-rules-test',
    firestore: { rules: fs.readFileSync(path.resolve(__dirname, '..', 'firestore.rules'), 'utf8') },
  });
});

after(async () => { await testEnv.cleanup(); });

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/alice'), { displayName: 'Alice', email: 'alice@example.com', fcmTokens: ['t1'], isSuperAdmin: false });
    await setDoc(doc(db, 'users/bob'), { displayName: 'Bob', email: 'bob@example.com', isSuperAdmin: false });
    await setDoc(doc(db, 'users/boss'), { displayName: 'Boss', isSuperAdmin: true });
    await setDoc(doc(db, 'publicProfiles/alice'), { displayName: 'Alice', searchName: 'alice', photoUrl: null, favouritesPublic: false, publicFavouriteChurches: [] });
    await setDoc(doc(db, 'conversations/alice_bob'), { participants: ['alice', 'bob'], lastMessage: 'hi' });
  });
});

const card = (name) => ({ displayName: name, searchName: name.toLowerCase(), photoUrl: null, favouritesPublic: false, publicFavouriteChurches: [], updatedAt: serverTimestamp() });

describe('users/{uid} is private', () => {
  test('signed out cannot read anyone (emails used to be public)', async () => {
    await assertFails(getDoc(doc(testEnv.unauthenticatedContext().firestore(), 'users/alice')));
  });
  test('another member cannot read your document or list everyone', async () => {
    const bob = testEnv.authenticatedContext('bob').firestore();
    await assertFails(getDoc(doc(bob, 'users/alice')));
    await assertFails(getDocs(collection(bob, 'users')));
  });
  test('you can read your own; a Super Admin can read anyone', async () => {
    await assertSucceeds(getDoc(doc(testEnv.authenticatedContext('alice').firestore(), 'users/alice')));
    await assertSucceeds(getDoc(doc(testEnv.authenticatedContext('boss').firestore(), 'users/alice')));
    await assertSucceeds(getDocs(collection(testEnv.authenticatedContext('boss').firestore(), 'users')));
  });
});

describe('publicProfiles/{uid} is the public card', () => {
  test('signed-in members can read and search cards; signed out cannot', async () => {
    const bob = testEnv.authenticatedContext('bob').firestore();
    await assertSucceeds(getDoc(doc(bob, 'publicProfiles/alice')));
    await assertSucceeds(getDocs(query(collection(bob, 'publicProfiles'), orderBy('searchName'), startAt('al'), endAt('al\uf8ff'))));
    await assertFails(getDoc(doc(testEnv.unauthenticatedContext().firestore(), 'publicProfiles/alice')));
  });
  test('you write your own card; never someone else\'s', async () => {
    const bob = testEnv.authenticatedContext('bob').firestore();
    await assertSucceeds(setDoc(doc(bob, 'publicProfiles/bob'), card('Bob')));
    await assertFails(setDoc(doc(bob, 'publicProfiles/alice'), card('Not Alice')));
  });
  test('a card cannot carry an email or any other field', async () => {
    const bob = testEnv.authenticatedContext('bob').firestore();
    await assertFails(setDoc(doc(bob, 'publicProfiles/bob'), { ...card('Bob'), email: 'bob@example.com' }));
    await assertFails(setDoc(doc(bob, 'publicProfiles/bob'), { ...card('Bob'), searchName: 'someone else' }));
    await assertFails(setDoc(doc(bob, 'publicProfiles/bob'), { ...card('Bob'), publicFavouriteChurches: [{ churchId: 'c' }] })); // favourites only when shared
  });
  test('a Super Admin can fix someone\'s card', async () => {
    await assertSucceeds(setDoc(doc(testEnv.authenticatedContext('boss').firestore(), 'publicProfiles/alice'), card('Alice M')));
  });
});

describe('old Messages: nobody can add people to a conversation', () => {
  test('a participant can still update the last-message summary', async () => {
    const alice = testEnv.authenticatedContext('alice').firestore();
    await assertSucceeds(updateDoc(doc(alice, 'conversations/alice_bob'), { lastMessage: 'hello', lastSenderId: 'alice', lastMessageAt: serverTimestamp() }));
  });
  test('a participant cannot add a third person (who could then read everything)', async () => {
    const alice = testEnv.authenticatedContext('alice').firestore();
    await assertFails(updateDoc(doc(alice, 'conversations/alice_bob'), { participants: ['alice', 'bob', 'carol'] }));
  });
});
