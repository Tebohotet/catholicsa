# Account

Version **0.0.0.1**

`/account` - sign-in, the signed-in person's own profile, their favourites, their marketplace/Bible activity, and the entry points into Chat, Settings, and (for the right roles) the Admin Panel or Super Admin. No parish-admin or Super Admin check gates the route itself - anyone can open `/account`; what renders inside changes entirely based on who's signed in.

## A correction to an earlier audit

An earlier page-by-page audit (dated 2026-12-23) recorded this screen as using a hand-rolled header, not the shared `AppPageHeader` widget. That was accurate on 2026-12-23, but the code changed again the very next day: a 2026-12-24 fix (root-causing the separate "the top bar gets stuck on whatever page I was on before" report) migrated Account onto `AppPageHeader` + `PageHeaderRegistrar`, the same hoisted-header mechanism Map/Browse/Readings/Hymns and the Church/Parish/Diocese/Province detail screens already use - confirmed directly from the live file, not from that audit. Worth flagging plainly: a dated audit entry is a snapshot, not a standing guarantee - re-check the live file before relying on an old one, the same way this correction just did.

With that fix: title "Account", subtitle `'Sign in to save favourites and send messages.'` (signed out) or `'Your profile, messages, and settings.'` (signed in) - both real, dynamic, and pinned outside the scrolling body like every other migrated screen. `showProfileMenu: false` on its own header, since this screen already *is* the profile menu's destination - showing another one here would just open back onto itself.

## Signed out

Google sign-in, with a genuine platform split: the `google_sign_in` package has no Windows implementation at all (confirmed directly from the Flutter team, per this file's own comment), so a Windows desktop build routes through `AuthService().signInWithGoogleWindows()` (backed by `google_sign_in_all_platforms`) instead of the ordinary path - detected via `kIsWeb`/`defaultTargetPlatform`, the same safe, no-`dart:io` platform check already used for the Hymns conversion pipeline (see [Hymns](/features/hymns)). Falls back to plain email/password with its own "Forgot password?" flow, which asks for an email address directly if the field is still empty rather than just complaining it's blank.

## Signed in

In order, top to bottom:

- **Profile row** - avatar (Google photo, with a swallowed-error fallback to an initial letter for the same CDN rate-limit issue documented on the Super Admin Users and public profile screens), display name, email.
- **`_MyProgressCard`** - gamification stats from `EngagementService().getMyStats()` (XP, a day-streak, badges) tied to the Know Your Stuff lessons/quizzes - only renders once the person has actually earned some XP, not a zero-value card for a brand-new signed-in user.
- **Parish-admin banner(s)** - one real banner *per parish this account is actually registered as an admin of*, from `FirestoreService().getParishesUserAdministers(uid)` - not hardcoded to a single parish. Each has its own "Admin Panel" button straight into that parish's `AdminPanelScreen`.
- **Super Admin banner** - shown when `isSuperAdmin` is true on the user's own doc, with a real `context.push('/super-admin')` (fixed from a plain `Navigator.push` that bypassed both the real route and `SuperAdminGate` - the actual security boundary is `firestore.rules` either way, but the uniform, URL-backed way in matters for the back button and refresh behavior).
- **Quick links** - "Chats" (`context.push('/chat')`, the shared Chat feature - see [Chat](/features/chat)) and "Hymns" (`context.go('/hymns')`, deliberately `go` not `push` - see "context.go vs context.push" below).
- **Favourites-privacy toggle** - whether this person's favourites list is visible on their own public profile (`getFavouritesPublic`/`setFavouritesPublic`); hidden entirely until its current value has actually loaded, rather than flashing a default.
- **Catechist / Trusted Seller application dialogs** - two separate "apply" flows, each its own dialog.
- **Custom (server-driven) pages** - any Super-Admin-created page with `visible: true`, opened through `ServerDrivenPageScreen` - the identical screen that also serves the real `/page/:pageId` route. Shows a small spinner while loading rather than nothing, since a blank gap during a fetch had already been mistaken for a frozen app once on this same screen (the custom-pages list itself).
- **My Favourites** - favourited churches, each opened via `ChurchDetailScreen.open(..., backLabel: 'Account', backTo: '/account')` - the same church-detail screen every other entry point uses, just parameterized so Back correctly returns here instead of falling through to that church's own parish (the screen's own default) or the Map.
- **`_MyActivityButtons`** - up to six buttons (My Orders / My Sales / My Listings / My Donations / My Bible Bookmarks / My Bible Notes), each individually checked against real data first and simply omitted if empty - previously all five (now six) always showed, including dead-end buttons for marketplace activity a person had never had.
- **Settings** and **Sign out**.

## Reuse: the mechanisms this screen leans on rather than reinvents

- **`AppPageHeader` + `PageHeaderRegistrar`** - as corrected above, the same shared header/hoisted-header pair as every other migrated screen.
- **`isRealSuperAdminProvider`** (and its sibling `isRealDeveloperProvider`) are both defined in `lib/providers/view_as_role_provider.dart` - the exact same provider [Readings](/features/readings) and [Hymns](/features/hymns) use to gate their own edit icons. One definition, three unrelated screens trusting it.
- **`DeveloperDebugOverlay`** - wraps the *whole app's* navigator content exactly once (in `app.dart`), rather than being added screen by screen. This single widget is what makes its floating icon appear on every page automatically, for a real Developer only (`isRealDeveloperProvider`); everyone else sees exactly what they'd see without it existing. It opens three things: a role-switcher sheet ("View As Role" - see below), and shortcuts into Diagnostics (`our_item_page.dart`) and Page Management (`page_management_screen.dart`). A real, fixed bug worth knowing: its collapse toggle exists specifically because the overlay's fixed position used to sit directly on top of Chat's own compose bar (Chat has no bottom nav reserving space the way Map/Browse/Readings/Hymns do) - collapsing it is not persisted across restarts, a deliberate, simple fix rather than guessing a position that dodges every current and future screen.
- **`context.go` vs `context.push`, as a house rule, not a one-off choice** - a tab root reached via `StatefulShellRoute` (Hymns, Map, Browse, Readings) must be navigated to with `context.go` (a lateral tab switch); anything else uses `context.push` (a real stacked page, with a working back button). Account's own "Hymns" button getting this wrong was the confirmed, live cause of a real bug ("Hymns showing under the Readings URL with Readings still highlighted") - `Navigator.push`/the wrong go_router call never touched the router's own notion of which tab was active. The same distinction governs Readings' "View Hymns" icon and Hymns' "View Readings" icon (see [Readings](/features/readings)/[Hymns](/features/hymns)) - one rule, applied consistently, not rediscovered per screen.
- **`_MyActivityButtons`** is one shared, data-aware widget instead of six independent always-visible buttons - the fix for "a dead-end button... is just clutter" was made once, here, rather than once per button.

## "View As Role" - a Developer-only QA tool, not a real role

`viewAsRoleProvider` (same file as `isRealSuperAdminProvider` above) lets a real Developer preview the UI as any of `loggedOut`, `regularUser`, `secretary`, `priest`, `superAdmin`, `designer`, or `auditor` - entirely a UI-level simulation. Every actual Firestore read/write still happens as the real, authenticated Developer underneath; it can never make `firestore.rules` itself treat the account as anything other than what it genuinely is, and isn't a substitute for testing permissions for real. Deliberately excludes a `'blocked'` option, since there's no real blocked-user feature in the app yet to simulate honestly. Note the simulated parish-admin banner is hardcoded to a fixed `'st-jude-parish'` id (`_knownParishId`) purely for this fake case - fine for a dev-only preview, but worth knowing it isn't derived the dynamic way the real banner list is.

## Known limitations (v0.0.0.1)

- Treat any dated note in an older audit (including this app's own page-by-page registry) as a snapshot, not a standing fact - the Account header correction above is a direct example of one going stale within 24 hours of being written.
- "View As Role" can't simulate being blocked, since that feature doesn't exist for real yet.
- The six `_MyActivityButtons` checks each re-fetch their own list just to test emptiness - fine today at this scale, but there's no lighter "count only" query backing this, worth knowing if any of those six collections grow large enough for that to matter.

## See also

- [Chat](/features/chat), [Readings](/features/readings), [Hymns](/features/hymns) - the other screens sharing `isRealSuperAdminProvider`/`isRealDeveloperProvider`, and (for Readings/Hymns) the same `context.go` tab-switch rule.
- [Browse](/features/browse) - the separate Super Admin/Parish Admin role system this screen's banners surface.
