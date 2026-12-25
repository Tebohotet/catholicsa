# Chat

Version **0.0.0.1**

This page is about how Chat is wired into *this app's own screens and roles* - who sees which inbox, and where each entry point lives. For the underlying package itself (concepts, Cloud Functions, deploying chat to a new project, `CHAT_LOCATION_KEY`), see [Chat (efunda_chat)](/integrations/chat) and the repo's own `CHAT.md` - that's the authoritative source; this page doesn't repeat it.

## What's live today

Real, URL-backed routes, all in `app.dart`:

- **`/chat`** - `ChatHomeScreen`: the signed-in user's own inbox.
- **`/chat/:conversationId`** - one conversation thread (also where a tapped chat notification lands).
- **`/chat/reports`** - reported messages, for moderators.
- **`/chat/legal`** - lawful requests (two-person location releases), legal holds, and the audit trail.
- **`/chat/helpdesk`** - support requests, for parish offices and CatholicSA support.
- **`/messages/:otherUid`** - the *old* pre-chat one-to-one link format, kept working: it redirects through `OpenChatWithUserScreen`, which starts (or finds) the real `/chat/{id}` conversation with that person and hands off - nobody actually sees this screen, just a brief spinner.
- **`/messages`** (no id) - a plain redirect straight to `/chat`.

## Reuse: this app's own screens are thin wrappers, not a second chat UI

Every one of the four `/chat...` screens above is `AppPageHeader` (the same shared header every other screen uses) wrapped around a widget the `efunda_chat` package itself provides - `ChatInbox`, `ChatThread`, `ChatReportsView`, `ChatLegalView`, `ChatHelpdeskView`, `ChatSettingsSection`, `ChatButton.start`. None of the actual chat UI - message bubbles, the reports list, the legal audit trail - is rebuilt in this app; `lib/screens/messaging/*.dart` only supplies the page chrome and routing around the package's own widgets.

**`ContextChatButton`** (`lib/widgets/context_chat_button.dart`) is the single shared "Chat about this X" button for anything that gets its own chat by context - a booking, order, Mass intention, donation, application, or report. Its own doc comment states the reasoning plainly: with 50+ screens in the app, hand-adding a button plus the matching `appChatId` call to every booking/order/etc. screen "wastes time and stops being uniform the moment one screen's version drifts from another's." Any new feature that needs its own context-linked chat thread should use this widget - adding a new `kind` means adding one row to its `kindLabels` map (and a matching icon in `ChatStyle.contextIcons`), never hand-building a second version of the button at the call site.

## A real, deliberate duplicate - mid-migration, not a bug

`lib/screens/messaging/chat_screen.dart` and `messages_inbox_screen.dart` are a complete, separate, hand-rolled one-to-one messaging implementation (their own `getOrCreateConversation`/`sendMessage`/`streamMessages` calls on `FirestoreService`, their own message-bubble UI) - genuinely a second system next to the `efunda_chat`-backed one above. This is not an oversight: `ChatHomeScreen`'s own doc comment says it plainly - "Lives beside the old `/messages` screen until phase 1 is tested; then old conversations are copied over and `/messages` points here." Neither file is referenced by any route any more (`/messages` redirects straight to `/chat`) - they're kept only because `CHAT.md`'s own migration script needs the old data shape to copy conversations across. **Don't build on these two files** - any new one-to-one messaging work belongs in the `efunda_chat`-backed screens above, not here.

## Roles here are a separate system from Browse's

Chat's own role checks - `EfundaChat.service.supportMe().isAgent` (Helpdesk), `legalMe().any` (Legal), `amStaff()` (Reports) - come from the `efunda_chat` package and its own `functions/chat.js`, entirely separate from `isSuperAdminOrDeveloper()`/`isRealSuperAdminProvider`/parish-admin roles used everywhere in [Browse](/features/browse), [Readings](/features/readings), and [Hymns](/features/hymns). Being a Super Admin in this app's own sense does **not** by itself make someone a chat agent, legal reviewer, or staff moderator - those are granted separately, inside the chat package's own system. Worth knowing before assuming one role system implies the other.

"Get help" (any signed-in user, via the header's help icon) opens a support request that goes to that person's own parish office first - everyone gets this button; Helpdesk/Legal/Reports only show for the roles above, and the server re-checks every one of these on every call regardless of what the client shows.

## Known limitations (v0.0.0.1)

- The old-to-new conversation migration script (referenced in `CHAT.md`, keeping `messages_inbox_screen.dart`/`chat_screen.dart` alive as a data-shape reference) - this page doesn't confirm whether that migration has actually been run yet; treat the old files as still needed until that's confirmed one way or the other.
- Finding someone to start a new chat with searches `publicProfiles` by name only (`searchName`, a lower-cased prefix match) - there's no search by parish, phone number, or anything else.
- This page covers routing and role-gating only; the moderation/report/legal-hold mechanics themselves live in `CHAT.md` and the `efunda_chat` package, not here.

## See also

- [Chat (efunda_chat)](/integrations/chat) - deploy steps, `CHAT_LOCATION_KEY`, Cloud Function regions.
- [Browse](/features/browse) - the separate Super Admin/Developer/Parish Admin role system, not used by Chat.
