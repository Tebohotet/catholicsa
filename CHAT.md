# Chat in CatholicSA

CatholicSA's chat is the shared **efunda_chat** package, the same chat that Ilapha and the eFundaSA LMS
use. This file is for working on chat **inside CatholicSA**: where it sits in the app, how to make it
look like CatholicSA, how bookings, orders and reports become conversations, and how deleting a chat
works.

**Who changes what**

| Part | Lives in | Changed by |
|---|---|---|
| Chat screens, sending, the location vault, push, legal, helpdesk | `efunda_chat` (Flutter) and `efunda_chat_functions` (server), in `C:\eFundaSA\packages` | The package work, never inside CatholicSA. If CatholicSA needs something the package can't do, write it down (see the last section) and ask for it there. |
| Who may talk to whom, the switches, helpdesk routing | `functions/chat.js` | CatholicSA |
| Where chat appears, the look, buttons on pages, bookings and orders posting into chat | CatholicSA's own files (below) | CatholicSA |

Never copy package code into CatholicSA or edit it in `.pub-cache` / `node_modules`.

---

## 1. Where chat is today

| What | File |
|---|---|
| Start-up: `EfundaChat.init(...)` with the look (`ChatTheme`), `ChatAlerts.start(...)`, `isChatStaff()` | `lib/main.dart` |
| Routes: `/chat`, `/chat/help`, `/chat/helpdesk`, `/chat/helpdesk/replies`, `/chat/reports`, `/chat/legal`, `/chat/legal/release`, `/chat/settings`, `/chat/:conversationId`, `/chat/:conversationId/media/:messageId` | `lib/app.dart` |
| The Chat page (list, New message, Get help, Helpdesk, Legal, Reports, settings) and the pages with CatholicSA's own header: Get help, Helpdesk, Reports, Legal; the conversation and Saved replies with their help | `lib/screens/messaging/chat_home_screen.dart` |
| The chat panel on the right (list and a small conversation, with Full screen) | `lib/widgets/rail_panels.dart` (`ChatRailContent`) |
| The help text for every chat page (section 4b) | `lib/widgets/page_help_content.dart` |
| "Message" on a person's profile (`ChatButton.start`) | `lib/screens/user_profile_screen.dart` |
| Profile menu: "Chat" | `lib/widgets/profile_menu_button.dart` |
| CatholicSA's rules (who may talk, groups, moderators, helpdesk, switches) | `functions/chat.js` |
| The 25 chat functions | `functions/index.js`, the last lines: `Object.assign(exports, chatFunctions(require("./chat")))` |
| Firestore rules (between `efunda_chat:begin` and `efunda_chat:end`) | `firestore.rules` |
| Storage rules | `storage.rules` |
| Indexes | `firestore.indexes.json` |
| Web notifications | `web/firebase-messaging-sw.js` |

**Still there from before (to be replaced, step 3):** the old one-to-one messages. `/messages` already
redirects to `/chat`. The rest: `/messages/:otherUid` in `lib/app.dart`, `lib/screens/messaging/messages_inbox_screen.dart`,
`lib/screens/messaging/chat_screen.dart` and `lib/services/messaging_service.dart`. Their data is in the
top-level `conversations` collection. The "Messages" button in `lib/screens/account_screen.dart` and the
`messages` item in the profile menu still open the old page.

---

## 2. Stable mode: pin the package versions

Stable mode means CatholicSA uses a fixed, tagged version and moves to a newer one only on purpose.

**Today (26 December 2026):**

| Package | Where | Version |
|---|---|---|
| `efunda_chat` (Flutter) | `pubspec.yaml` | `ref: v1.3.0` - pinned |
| `efunda_chat_functions` (server) | `functions/package.json` | `#main` - **not pinned yet**: change it to `#v1.0.0` (step 3) |

Versions of `efunda_chat` so far: v1.0.0 first release; v1.1.0 CatholicSA's own look, an address for every
page, readable sizes and contrast; v1.2.0 the small panel (`compact`, Full screen); v1.3.0 `ChatHelpView`
(Get help with the app's own header).

How it was done the first time:

1. Tag the package versions once, after their latest changes are pushed. Tag `efunda_docs` first,
   because `efunda_chat` now asks for `efunda_docs` v1.0.0:
   ```bash
   cd /c/eFundaSA/packages/efunda_docs && git tag v1.0.0 && git push origin v1.0.0
   cd /c/eFundaSA/packages/efunda_chat && git tag v1.0.0 && git push origin v1.0.0
   cd /c/eFundaSA/packages/efunda_chat_functions && git tag v1.0.0 && git push origin v1.0.0
   ```
2. In CatholicSA's `pubspec.yaml`, change `ref: main` to `ref: v1.0.0` for `efunda_chat`. CatholicSA
   doesn't list `efunda_docs` itself: it comes with `efunda_chat`, which pins it.
3. In `functions/package.json`, change the dependency to
   `"efunda_chat_functions": "git+https://github.com/TebohoTet/efunda_chat_functions.git#v1.0.0"`.
4. Then:
   ```bash
   cd /c/CatholicSA/catholicsa && flutter pub get && flutter analyze && flutter test
   cd functions && npm install && cd ..
   git add pubspec.yaml pubspec.lock functions/package.json functions/package-lock.json
   git commit -m "Chat: pin efunda_chat v1.0.0" && git push
   ```

**Moving to a newer package version later:** the package gets a new tag (say `v1.1.0`) with a note of
what changed. Change the tag in the same two places, re-paste the rules and indexes if the note says
so, run step 4, test on staging (`develop`), then merge to `main`.

---

## 3. Replace the old Messages with Chat

The aim is one place for conversations: `/chat`. Everything that says "Messages" goes there.

1. **Buttons.** In `lib/screens/account_screen.dart`, change the "Messages" button to
   `context.push('/chat')` and label it "Chats". In `lib/widgets/profile_menu_button.dart`, remove the
   `messages` item (the `chat` item already opens `/chat`), and point `messagesRouteName` at `/chat`
   if other code still uses it.
2. **Old links keep working.** In `lib/app.dart`:
   - make `/messages` redirect to `/chat`;
   - make `/messages/:otherUid` start the new chat with that person and open it. Use a small page that
     calls `ChatButton.start(context, to: otherUid, onOpen: (c, id) => c.go('/chat/$id'))` when it opens.
3. **Old conversations.** Pick one and write it down here:
   - **Copy them over (recommended).** A one-off admin script in `functions/scripts/` reads each
     `conversations/{id}` and creates the matching new chat, then copies the messages as plain text:
     - the chat id is `directConversationId(a, b, null)` from `efunda_chat_functions`;
     - the chat doc has `kind: 'direct'`, `members`, `names`, `roles` (both `member`), and `lastAt`/`lastText`
       from the last message;
     - each member gets `chats/{id}/members/{uid}` with `{ chat: true, uid, joinedAt, lastReadAt: null, muted: false, unread: 0 }`;
     - each message becomes `{ from: senderId, kind: 'text', text, media: null, replyTo: null, sentAt: createdAt, expiresAt: sentAt + 90 days, removed: false }`.

     Old messages have no sealed location; that is expected. Run it on staging (`catholicsa-dev`) first.
   - **Or keep them read-only** for 90 days on the old page, then remove it.
4. **Then delete the old code:** `messages_inbox_screen.dart`, `chat_screen.dart`, `messaging_service.dart`
   and the two old routes. In `firestore.rules`, change `match /conversations/{conversationId}` to
   `allow read, write: if false;`. Once the old data is no longer needed, delete the collection.
5. Run `flutter analyze` and `flutter test`. Check that nothing still imports the deleted files.

---

## 4. Make it look like CatholicSA

**Today:** the look is set once, in `lib/main.dart`, in `EfundaChat.init(ChatConfig(theme: ChatTheme(...)))`:
stone header with white text, paper background, ink text, Times New Roman headings, brass accent, the other
person's messages on white, and `maxContentWidth: 1200` so chat pages are as wide as the rest of CatholicSA.
Change colours there, never in the package. The rest of this section is the older way (a `ChatStyle` in
the app's `ThemeData`); it still works, and `ChatTheme(style: ...)` takes the same fields.

**Pages with CatholicSA's header.** The Chat page, Get help, Helpdesk, Reports and Legal use `AppPageHeader`
through `PageHeaderRegistrar`, so the header sits above the side rails. A conversation, Saved replies and
chat settings keep the package's own header; on those pages HomeShell starts the Help rail below it
(`chatDrawsOwnHeader` in `lib/screens/home_screen.dart`). A new chat page with CatholicSA's header must be
added to `chatPagesWithAppHeader` there.

**The chat panel.** The panel on the right shows a small conversation: `ChatThread(compact: true,
onFullScreen: ...)`. It has no voice note or video buttons; voice notes and videos show "Open full screen
to play it", and a line above the text box says so. Text, photos and files work there.

The older way:

```dart
import 'package:efunda_chat/efunda_chat.dart' show ChatStyle;

theme: ThemeData(
  // ... the existing colorScheme, scaffoldBackgroundColor, cardTheme, filledButtonTheme ...
  extensions: const [
    ChatStyle(
      myBubble: AppColors.stone,          // my messages: stone, white text
      myText: Colors.white,
      theirBubble: Colors.white,          // theirs: white on paper
      theirText: AppColors.ink,
      background: AppColors.paper,
      appCard: AppColors.paperDark,       // bookings, orders, reports posted by the app
      appCardText: AppColors.stoneDark,
      accent: AppColors.brass,            // names, tags, unread badge
      titleFont: appSerif,                // chat titles and names in Times New Roman, like section headers
      radius: 14,
      contextIcons: {
        'group': Icons.groups_outlined,
        'support': Icons.support_agent,
        'parish': Icons.church_outlined,
        'event': Icons.event_outlined,
        'order': Icons.shopping_bag_outlined,
        'product': Icons.sell_outlined,
        'booking': Icons.event_available_outlined,
        'intention': Icons.local_florist_outlined,
        'donation': Icons.volunteer_activism_outlined,
        'application': Icons.verified_outlined,
        'report': Icons.flag_outlined,
      },
    ),
  ],
),
```

- `Colors.white` needs `package:flutter/material.dart`; `AppColors` and `appSerif` come from
  `lib/theme/app_theme.dart`.
- If anything above doesn't match the app exactly, change the colours here, never in the package.
- The thread's top bar uses the app's `AppBarTheme`. The Chat page keeps CatholicSA's own
  `AppPageHeader` (see `chat_home_screen.dart`).
- Icons: use outlined Material icons, as the rest of CatholicSA does. A kind of chat without an icon
  shows the first letter of its name.

**Tappable cards.** Messages posted by the app can carry a card with a link (step 5). To make cards
open pages in CatholicSA, add `onLink` in `lib/main.dart`:

```dart
EfundaChat.init(const ChatConfig(
  app: 'catholicsa',
  location: LocationRule.optional,
  features: ChatFeatures(photos: true, voice: true, video: true, files: true),
  isStaff: isChatStaff,
  onLink: openChatLink,
));

/// Opens a link from a chat card (a booking, an order) in the app. Must be top-level (the config is const).
void openChatLink(BuildContext context, String link) => context.push(link);
```

---

## 4b. Help on every chat page, and what chat cannot do yet

Every chat page has its text in the Help rail on the left (`PageHelpMenuRegistrar`). The text lives in
`lib/widgets/page_help_content.dart`; the docs link is `chatHelpDocsUrl`
(https://docs.catholicsa.co.za/features/chat). Change the help there and keep the docs page saying the same.

| Page | Text | Links in the rail |
|---|---|---|
| Chat (`/chat`) | `chatHelpSummary` | Get help, Helpdesk (helpdesk people), Reports (staff), Chat settings |
| A conversation (`/chat/:id`) | `chatThreadHelpSummary` | My conversations, Chat settings |
| Get help | `getHelpHelpSummary` | My conversations, Chat settings |
| Helpdesk | `helpdeskHelpSummary` | My conversations, Saved replies, Chat settings |
| Saved replies | `savedRepliesHelpSummary` | My conversations, Chat settings |
| Reports | `reportsHelpSummary` | My conversations, Chat settings |
| Legal | `legalHelpSummary` | My conversations, Chat settings |

**What people can do in a conversation:** text; photos, videos (up to 90 seconds) and documents with +;
voice notes up to 5 minutes; reply, copy and report with a long-press (right-click on a computer); mute,
block, members, leave a group and delete the chat (from their own list only) in the top menu. Messages
written offline send when the phone is back online. Where a message was sent from is sealed on the server
and never shown to the other person.

**Not possible yet** (the help says so; update it when one arrives):
- voice and video calls (phase 7, on hold: how calls are carried is not decided);
- editing or unsending a message, and forwarding;
- playing videos in the Windows app (they can be saved);
- voice notes and videos in the side panel (open full screen).

---

## 5. Bookings, orders, reports: conversations in Chats

The idea: anything between a person and their parish (or CatholicSA) has **one chat**. The app posts
updates into it, and both sides can write there. The person opens Chats and sees the whole story:
"Request received", "Confirmed for 14 Feb", a question from the office, their answer.

### How it works

- Each thing gets one chat, found by its **context**: `kind` + `id`. The kind is a short lower-case
  word (`booking`, `order`, `intention`, `donation`, `application`, `report`). The id is the Firestore
  path of the thing (`parishes/abc/bookings/xyz`). The same context always gives the same chat:
  `app_` + a hash.
- CatholicSA's **Cloud Functions** open the chat and post into it, through `chatAppApi`. The phone
  never does this.
- Messages from the app show as a card (title, small line, status tag, "Open"). Members reply
  underneath like in any chat.
- The person gets a notification for each update. Muted chats and "notifications off" are respected.

### Server: add to `functions/index.js`

```js
const { chatAppApi } = require("efunda_chat_functions");
const chatApp = chatAppApi(require("./chat"));

// The people who answer for a parish: its office (parishes/{id}/admins).
async function parishOffice(parishId) {
  const snap = await admin.firestore().collection(`parishes/${parishId}/admins`).limit(20).get();
  return snap.docs.map((d) => d.id);
}
```

**Example: an order.** Change the existing `notifyOnOrderStatusChange`. Today it sends a push with
`notifyUser`; instead, the update goes into the order's chat, which also notifies the buyer:

```js
const id = await chatApp.openAppChat({
  context: { kind: "order", id: change.after.ref.path, title: after.productTitle },
  members: [after.buyerId, after.sellerId].filter(Boolean),
});
await chatApp.postAppMessage(id, {
  text: body, // the same sentence notifyUser used
  card: { title: after.productTitle, status: after.status === "approved" ? "Approved" : "Problem",
          link: `/my-orders` }, // a page that exists in lib/app.dart
});
// Remove the notifyUser(...) call for this case, or the buyer gets two notifications.
```

**Example: a booking (a sacrament, a Mass intention).** When it is created, open the chat with the
person and the parish office and say it arrived. On each status change, post the new status.

```js
exports.chatOnBookingCreated = functions.firestore
  .document("parishes/{parishId}/bookings/{bookingId}")
  .onCreate(async (snap, context) => {
    const b = snap.data();
    const id = await chatApp.openAppChat({
      context: { kind: "booking", id: snap.ref.path, title: `${b.type} · ${b.dateLabel}` },
      members: [b.userId, ...(await parishOffice(context.params.parishId))],
    });
    await chatApp.postAppMessage(id, {
      text: "We received your request. The parish office will reply here.",
      card: { title: b.type, subtitle: b.dateLabel, status: "Received", link: `/bookings/${context.params.bookingId}` },
    });
  });
```

The paths and field names above are examples: use the real ones of each feature. Opening the chat when
the thing is **created** matters: it means the chat always exists, so a button on the page can open it.

**Other ideas that fit the same pattern:** donation receipts (`kind: 'donation'`, from
`notifyOnDonationStatusChange`); catechist and trusted-seller applications (`kind: 'application'`, from
`notifyOnCatechistApplicationStatusChange`); reports about a notice, listing or comment
(`kind: 'report'`, with the reporter and the parish office or staff).

**Reports in general:** "Get help" already opens a helpdesk request that goes to the parish office
first, then CatholicSA support. Its categories are in `functions/chat.js` under `support.categories`.
Use an app chat for a report about one specific thing, and the helpdesk for "something is wrong".

### Phone: a button on the page

```dart
import 'package:efunda_chat/efunda_chat.dart' show ChatContext, appChatId;

OutlinedButton.icon(
  icon: const Icon(Icons.chat_bubble_outline),
  label: const Text('Chat about this booking'),
  onPressed: () => context.push('/chat/${appChatId(ChatContext('booking', bookingPath))}'),
),
```

`appChatId` gives the same id as the server, so no lookup is needed.

### A list of one kind

To show, for example, "My bookings" as chats:
`ChatInbox(filter: (c) => c.context?.kind == 'booking', onOpen: (c, id) => c.push('/chat/$id'))`.

### Before adding a new kind of chat

- Add its icon to `contextIcons` (step 4).
- The kind may only use lower-case letters and `_`, 2–30 characters.
- Card links must be pages inside the app (starting with `/`) that exist in `lib/app.dart`.
- Decide who the members are. Members can read everything in the chat, including earlier messages.

---

## 6. Deleting a chat (from the person's side)

**What the person does:** long-press a chat in the list (right-click on the web), or open the chat and
choose **⋮ → Delete chat**. They confirm, and the chat disappears from their list.

**What happens in the database:** one field is set on the person's own member entry:

```
chats/{conversationId}/members/{uid}
  clearedAt: <the time they deleted it>
```

It is a **time, not a 1**, because the time does two jobs a 1 can't:
- If someone writes again, the chat comes back in their list, showing **only the messages after**
  `clearedAt`. With a plain 1 it would either stay hidden for ever (missing new messages) or come back
  with all the old messages they deleted.
- The phone hides every message from before that time, for that person only.

To check it in the console: if `clearedAt` exists, the person deleted the chat at that time.

**What is not deleted, on purpose:**
- The other people in the chat keep it as it is.
- The messages stay until the normal 90-day retention removes them (`retentionDays` in `functions/chat.js`).
- Legal holds and the location vault are unchanged. A person can't remove evidence by deleting a chat.

Only that person can read or write their own member entry (rules). Nobody else, including the other
people in the chat, can see that they deleted it.

**What CatholicSA needs for this to work:**
1. **Rules.** Paste the new efunda_chat rules snippet into `firestore.rules`, replacing everything
   between `efunda_chat:begin` and `efunda_chat:end`. Copy it from
   `C:\eFundaSA\packages\efunda_chat_functions\rules\firestore.rules.snippet`. The member rule now
   also allows `clearedAt`.
2. **Index.** Add this index to `firestore.indexes.json` (it is also in the package's
   `rules/firestore.indexes.snippet.json`):
   ```json
   { "collectionGroup": "members", "queryScope": "COLLECTION_GROUP",
     "fields": [ { "fieldPath": "chat", "order": "ASCENDING" },
                 { "fieldPath": "uid", "order": "ASCENDING" },
                 { "fieldPath": "clearedAt", "order": "ASCENDING" } ] }
   ```
   Until the index has finished building, deleted chats still show in the list. Nothing breaks.
3. Deploy the rules and indexes (step 8).

**Deleting the whole account** (`deleteUserAccount`) is a different matter: what happens to that
person's chat messages is one of the January questions for the lawyer. Don't change it before then.

---

## 7. Switches CatholicSA controls

All in `functions/chat.js`, unless a parish setting is named:

| Switch | Now | What it does |
|---|---|---|
| `OPEN_CHAT` | `true` | Plain one-to-one chats between any two people |
| parish `featureFlags.openChat` | (not set) | `false` turns open chats off for that parish's people; the parish office can still be messaged |
| parish `featureFlags.helpdesk` | (not set) | `false` sends that parish's help requests straight to CatholicSA support |
| `retentionDays` | 90 | Messages are deleted after this many days, unless on legal hold |
| `limits` | 20/min, 500/day, 60 media/day | Sending limits per person |
| `releaseNeedsBothOffices` | `true` | A location release needs security **and** CEO office (two people) |
| `exportOwnLocation`, `exportReceivedText` | `false` | What "Download my chat data" leaves out |
| `support.categories`, `autoSolveDays` | see file | Helpdesk choices; requests waiting 7 days are solved |

The legal switches wait for the lawyer's January answers. Change them only after that.

---

## 8. Deploy and test

- **Staging:** push to `develop`. GitHub deploys to `catholicsa-dev`. Before the first chat deploy
  there, that project needs its own location key, set once:
  ```bash
  node -e "process.stdout.write(require('crypto').randomBytes(32).toString('base64'))" | firebase functions:secrets:set CHAT_LOCATION_KEY --data-file=- --project catholicsa-dev
  ```
- **Live:** merge into `main`. GitHub deploys to `catholicsa-61b87` (hosting, functions, rules,
  indexes, storage). **Never set `CHAT_LOCATION_KEY` again on `catholicsa-61b87`:** a new key makes
  every location sealed so far unreadable.
- **Android:** `flutter build appbundle --release`, then upload to Play.

**Test before merging to `main`** (two accounts, on staging):
1. Message from a profile; it arrives with a notification; reply.
2. Photo, voice note, video, PDF.
3. Delete the chat on one side: it goes from that list only. The other person writes again: it comes
   back with just the new message.
4. A booking or order: the chat opens by itself with a card. "Open" goes to the right page, and
   "Chat about this" on the page opens the same chat.
5. Get help: the request reaches the parish office.
6. Report a message. As staff, the report shows under Reports.

---

## 9. When CatholicSA needs something from the package

Write it down in the package work with the following, and it is built there, tagged, and then
CatholicSA moves to the new tag (step 2):
- what the person should be able to do, in one sentence;
- which screen, and whether it is for everyone or only for staff or the office;
- whether Ilapha or the LMS would want it too.

Things that are CatholicSA's own and **don't** need the package: who may talk to whom, routing,
switches (`chat.js`); colours and icons (`ChatStyle`); which pages have chat buttons; what the app
posts into chats (`chatAppApi` in `functions/index.js`).
