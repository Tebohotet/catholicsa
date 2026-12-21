/**
 * efunda_chat rules - the promises the chat makes, checked against the real firestore.rules:
 *   - nobody (app user, staff, super admin, developer) can read or write the location vault;
 *   - messages are only written by the server, never straight from a phone;
 *   - only members read a conversation, and never a message a moderator hid;
 *   - a member can only touch their own read marker and mute switch.
 *
 * Requires the Firestore emulator - see README.md in this folder. Run with `npm test`.
 */
const { initializeTestEnvironment, assertFails, assertSucceeds } = require('@firebase/rules-unit-testing');
const {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, collectionGroup, query, where, serverTimestamp,
} = require('firebase/firestore');
const fs = require('fs');
const path = require('path');
const { test, describe, before, after, beforeEach } = require('node:test');

let testEnv;
const CID = 'd_test_conversation';

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'catholicsa-chat-rules-test',
    firestore: { rules: fs.readFileSync(path.resolve(__dirname, '..', 'firestore.rules'), 'utf8') },
  });
});

after(async () => { await testEnv.cleanup(); });

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/boss'), { isSuperAdmin: true, isDeveloper: true });
    await setDoc(doc(db, `chats/${CID}`), { members: ['alice', 'bob'], kind: 'direct', lastAt: new Date() });
    await setDoc(doc(db, `chats/${CID}/members/alice`), { chat: true, uid: 'alice', lastReadAt: null, muted: false, unread: 3 });
    await setDoc(doc(db, `chats/${CID}/members/bob`), { chat: true, uid: 'bob', lastReadAt: null, muted: false, unread: 1 });
    await setDoc(doc(db, `chats/${CID}/messages/m1`), { from: 'alice', text: 'hi', removed: false, sentAt: new Date() });
    await setDoc(doc(db, `chats/${CID}/messages/m2`), { from: 'bob', text: 'hidden', removed: true, sentAt: new Date() });
    await setDoc(doc(db, `chatEvidence/${CID}_m1`), { sealed: { data: 'xx' }, from: 'alice' });
    await setDoc(doc(db, 'chatAudit/a1'), { action: 'release' });
  });
});

describe('location vault (chatEvidence) is closed to everyone', () => {
  for (const who of ['alice', 'bob', 'boss']) {
    test(`${who} cannot read a sealed location`, async () => {
      const db = testEnv.authenticatedContext(who).firestore();
      await assertFails(getDoc(doc(db, `chatEvidence/${CID}_m1`)));
      await assertFails(getDocs(collection(db, 'chatEvidence')));
    });
    test(`${who} cannot write or delete a sealed location`, async () => {
      const db = testEnv.authenticatedContext(who).firestore();
      await assertFails(setDoc(doc(db, 'chatEvidence/new'), { sealed: 'x' }));
      await assertFails(deleteDoc(doc(db, `chatEvidence/${CID}_m1`)));
    });
  }
  test('signed-out cannot read it either', async () => {
    await assertFails(getDoc(doc(testEnv.unauthenticatedContext().firestore(), `chatEvidence/${CID}_m1`)));
  });
  test('reports and sending limits are closed too (moderators use the chatListReports function)', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'chatReports/r1'), { reportedBy: 'alice' });
      await setDoc(doc(ctx.firestore(), 'chatLimits/alice'), { minuteCount: 1 });
    });
    for (const who of ['alice', 'boss']) {
      const db = testEnv.authenticatedContext(who).firestore();
      await assertFails(getDoc(doc(db, 'chatReports/r1')));
      await assertFails(getDoc(doc(db, 'chatLimits/alice')));
      await assertFails(setDoc(doc(db, 'chatLimits/alice'), { minuteCount: 0 }));
    }
  });
  test('legal roles, legal requests and holds are closed to everyone (phase 3b)', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'chatLegalRoles/alice'), { role: 'security' });
      await setDoc(doc(ctx.firestore(), 'chatLegalRequests/q1'), { requestedBy: 'alice' });
      await setDoc(doc(ctx.firestore(), 'chatHolds/h1'), { placedBy: 'alice' });
    });
    for (const who of ['alice', 'boss']) {
      const db = testEnv.authenticatedContext(who).firestore();
      await assertFails(getDoc(doc(db, 'chatLegalRoles/alice')));
      await assertFails(setDoc(doc(db, 'chatLegalRoles/' + who), { role: 'ceo_office' }));
      await assertFails(getDoc(doc(db, 'chatLegalRequests/q1')));
      await assertFails(setDoc(doc(db, 'chatLegalRequests/q2'), { status: 'released' }));
      await assertFails(getDoc(doc(db, 'chatHolds/h1')));
      await assertFails(setDoc(doc(db, 'chatHolds/h1'), { active: false }, { merge: true }));
    }
  });
  test('helpdesk saved replies are closed to everyone (phase 4)', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'chatSavedReplies/r1'), { team: 'app', title: 'Hi', text: 'Hello' });
    });
    for (const who of ['alice', 'boss']) {
      const db = testEnv.authenticatedContext(who).firestore();
      await assertFails(getDoc(doc(db, 'chatSavedReplies/r1')));
      await assertFails(setDoc(doc(db, 'chatSavedReplies/r2'), { team: 'app', title: 'x', text: 'y' }));
    }
  });
  test('the audit trail is closed too', async () => {
    await assertFails(getDoc(doc(testEnv.authenticatedContext('boss').firestore(), 'chatAudit/a1')));
  });
});

describe('messages', () => {
  test('a member reads visible messages', async () => {
    const db = testEnv.authenticatedContext('bob').firestore();
    await assertSucceeds(getDocs(query(collection(db, `chats/${CID}/messages`), where('removed', '==', false))));
  });
  test('a member cannot read a hidden message', async () => {
    const db = testEnv.authenticatedContext('bob').firestore();
    await assertFails(getDoc(doc(db, `chats/${CID}/messages/m2`)));
    await assertFails(getDocs(collection(db, `chats/${CID}/messages`))); // query without the filter is refused
  });
  test('a non-member reads nothing', async () => {
    const db = testEnv.authenticatedContext('carol').firestore();
    await assertFails(getDoc(doc(db, `chats/${CID}`)));
    await assertFails(getDoc(doc(db, `chats/${CID}/messages/m1`)));
  });
  test('nobody writes a message straight from the phone (it must go through chatSend)', async () => {
    const db = testEnv.authenticatedContext('alice').firestore();
    await assertFails(setDoc(doc(db, `chats/${CID}/messages/m3`), { from: 'alice', text: 'x', removed: false, lat: -33.9 }));
    await assertFails(updateDoc(doc(db, `chats/${CID}/messages/m1`), { text: 'edited' }));
    await assertFails(updateDoc(doc(db, `chats/${CID}`), { members: ['alice', 'bob', 'carol'] }));
    await assertFails(setDoc(doc(db, 'chats/new'), { members: ['alice'] }));
  });
});

describe('member settings and prefs', () => {
  test('a member marks read and mutes their own entry only', async () => {
    const alice = testEnv.authenticatedContext('alice').firestore();
    await assertSucceeds(updateDoc(doc(alice, `chats/${CID}/members/alice`), { lastReadAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(alice, `chats/${CID}/members/alice`), { muted: true }));
    await assertFails(updateDoc(doc(alice, `chats/${CID}/members/alice`), { role: 'admin' }));
    await assertFails(updateDoc(doc(testEnv.authenticatedContext('bob').firestore(), `chats/${CID}/members/alice`), { muted: true }));
  });
  test('a member can clear their own unread count, never raise it', async () => {
    const alice = testEnv.authenticatedContext('alice').firestore();
    await assertSucceeds(updateDoc(doc(alice, `chats/${CID}/members/alice`), { unread: 0, lastReadAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(alice, `chats/${CID}/members/alice`), { unread: 7 }));
  });
  test('the unread badge query returns only your own entries', async () => {
    const alice = testEnv.authenticatedContext('alice').firestore();
    await assertSucceeds(getDocs(query(collectionGroup(alice, 'members'), where('chat', '==', true), where('uid', '==', 'alice'), where('unread', '>', 0))));
    await assertFails(getDocs(query(collectionGroup(alice, 'members'), where('chat', '==', true), where('uid', '==', 'bob'))));
  });
  test('a person writes only their own chat prefs, only known fields', async () => {
    const alice = testEnv.authenticatedContext('alice').firestore();
    await assertSucceeds(setDoc(doc(alice, 'chatPrefs/alice'), { consentVersion: 1, consentAt: serverTimestamp(), allowDirect: false }));
    await assertFails(setDoc(doc(alice, 'chatPrefs/bob'), { allowDirect: false }));
    await assertFails(setDoc(doc(alice, 'chatPrefs/alice'), { consentVersion: 1, isStaff: true }));
    await assertSucceeds(setDoc(doc(alice, 'chatPrefs/alice'), { blocked: ['bob'] }, { merge: true }));
    await assertFails(setDoc(doc(alice, 'chatPrefs/alice'), { blocked: 'bob' }, { merge: true }));
    await assertFails(getDoc(doc(testEnv.authenticatedContext('bob').firestore(), 'chatPrefs/alice')));
  });
});
