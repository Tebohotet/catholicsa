# The eFundaSA Group page standard

This is the one contract every page, in every app the project owner runs (CatholicSA, iLapha, eFundaSA/LMS, and whatever comes after), is meant to follow. Colors, fonts, and domain (parishes vs rides vs courses) differ per app - that's expected and fine. Structure and behaviour don't: a person who's used one of these apps should recognise how any of the others works, and a developer (or bot) who's worked on one shouldn't need the same explanation repeated for the next.

CatholicSA is the reference implementation below, not because it's special, but because it's the one that has actually built this contract out fully so far. Where iLapha or eFundaSA already differ, that's written down plainly as a gap, not glossed over - see "Current state across the three apps" near the end.

## The contract

Every real page (not a transient dialog/sheet) should have all of the following. A page missing one of these isn't broken, but it isn't finished either:

| Requirement | What it means |
|---|---|
| Its own URL | Reachable by a real address (`/map`, `/chat/settings`, `/super-admin/users`...), not just by pushing a widget with no address of its own. Shareable, bookmarkable, back-button-safe. |
| A title | Short, shown in the page's own header. |
| A one-line description | A plain-language subtitle under the title - what this page is for, in one sentence. |
| An icon | Used consistently for that page wherever it's linked from (a menu tile, a help item, a nav icon). |
| Help content | A short plain-language summary of the page and/or a list of jump-to links, shown in a dedicated Help panel - not a tooltip, not a separate help page with no path back. |
| A chat/assist path | Signed-in users can reach support chat from the page without losing their place on it. |
| Documentation | A real article on that app's own developer-site (architecture/behaviour, for whoever builds on it next) - and, where the page is end-user-facing, on its docs-site too (plain-language, for the person using it). |

## The reference implementation (CatholicSA)

Concretely, in the CatholicSA codebase today:

- **Routing**: `go_router`, with the 4 main tabs as a `StatefulShellRoute` (Map/Browse/Readings/Hymns) and every other real page as its own `GoRoute` in `lib/app.dart`. This is what makes "own URL" possible at all - see "Current state across the three apps" below for why this is the biggest single gap elsewhere.
- **Header**: `AppPageHeader` (`lib/widgets/app_page_header.dart`) for every screen below a bottom-nav tab - title, optional subtitle, optional action icons, auto back button, profile menu. The 4 tab roots build their own near-identical header inline instead (same look, plus a few tab-specific icons like Hymns' "Browse all hymns" picker) because they also need `PageHeaderRegistrar` wiring (next point) that a plain shared widget can't do alone.
- **Header registration**: `PageHeaderRegistrar`/`registerPageHeader` (`lib/providers/page_header.dart`) - HomeShell renders the registered header full-width, above the Help/Chat rails, instead of each page's own header getting squeezed into the same narrow column as its body content.
- **Help panel**: `PageHelpMenuRegistrar`/`registerPageHelpMenu` (`lib/providers/page_help_menu.dart`) registers a `PageHelpMenu` (pageName, summary, items, docsUrl); `HelpRailContent` (`lib/widgets/rail_panels.dart`) renders it - summary paragraph, then jump-to items, then a universal "My Account" link, then an "About this page (docs)" link to the real docs-site article. Shown in a permanent left rail on wide screens (`CollapsibleSideRail`) and an on-demand bottom sheet on narrow ones (`RailQuickButtons`), same content, two shells - see `side_rails.dart`.
- **Chat panel**: same rail/sheet shell, showing `ChatRailContent` on the right instead - the signed-in person's conversations, inline, without leaving the page. Wrapped in `efunda_chat`'s own `ChatShortcut` so it hides itself the moment a full chat page is open elsewhere, rather than showing the same conversation twice.
- **Width/centering**: `CenteredContent` (`lib/theme/app_theme.dart`) - one max-width cap (1200px by default; every call site seen so far uses that default rather than overriding it) applied via the same wrapper everywhere, so a page's content and its header line up to the same centered column on a wide screen. `FullScreenToggleButton` lets a content-heavy page (Hymns, Readings) drop that cap on request. Note: the existing `colors-and-type.md` doc in this same folder states 960px as the default - that figure didn't match the actual constructor or any call site read while writing this doc, so it looks stale; worth reconciling the two rather than trusting either blindly.
- **Theme tokens**: `AppColors` (`lib/theme/app_theme.dart`) - `ink`/`paper`/`stone`/`brass`/`sage`, plus `appSerif`. One file, reused everywhere, nothing hardcoded per screen.
- **Documentation**: `developer-site/` (VitePress, technical/architecture, for whoever builds on this next) and `docs-site/` (VitePress, plain-language, for the person using the app) - both live, both already wired to CI. Per-page Help-rail docs links point at real `docs-site` articles for 6 pages so far (Map, Browse, Readings, Hymns, Chat, Account); the rest still fall back to the docs-site home page until their own article is written - that fallback is deliberate (never a dead link), not a bug.

### The admin-tile pattern

Super Admin's own menu screens (Users, Roles, System, Store, Development, Designer, Directory, Parishes, Audit Log, Logs, Security, Developer Hub - see the screenshots this doc was written from) use one shared tile: `AdminMenuCard` (`lib/widgets/super_admin_menu_widgets.dart`) - icon in brass, serif title, one-line grey subtitle, trailing chevron. Reuse this tile for any new admin menu entry rather than hand-rolling another `ListTile` variant.

**Gap closed, 2026-12-27**: the four reached through `AdminSectionHost` (Audit Log, Logs, Security, Developer Hub) used to be pushed with a plain `Navigator.push(MaterialPageRoute(...))`, with no URL of their own, and `AdminSectionHost` hand-rolled its own small header instead of using `AppPageHeader` or registering Help content - flagged here on first write-up as the one gap even in CatholicSA itself. Now real `GoRoute`s (`/super-admin/audit-log`, `/super-admin/logs`, `/super-admin/security`, `/super-admin/developer-hub`), and `AdminSectionHost` uses `AppPageHeader` + registers a Help-rail summary (the same sentence already written for each one's `AdminMenuCard` tile, not new copy) - the same fix pattern as every other page in this document.

**Second gap found and closed the same day**: the other 8 tiles on the Super Admin hub (Users, Roles, System, Store, Development, Designer, Directory, Parishes) had the exact same real-`GoRoute`-already-exists-but-never-used problem - each already had a working `/super-admin/...` route in `app.dart`, but the hub's own tiles still reached them with `Navigator.push(MaterialPageRoute(...))`, so the address bar/browser history never updated no matter which one you opened. All 8 now use `context.push('/super-admin/...')`, matching the 4 above. Each of those 8 sub-menu screens also got a `PageHelpMenuRegistrar` added (one-line plain-language summary per screen, reusing each tile's own existing subtitle rather than inventing new copy), plus the Roles screen (`super_admin_panel_screen.dart`, the one screen in this group still using a hand-rolled header) was switched over to `AppPageHeader`.

**Third finding, same day**: Map (`map_screen.dart`) had Help-rail content (`mapHelpItems`/`mapHelpSummary`/`mapHelpDocsUrl`) already written in `lib/widgets/page_help_content.dart` back in the 2026-12-25 "help on every page" round, but it was never actually wired into the Map screen itself - the Help rail showed nothing on Map this whole time. Now wired in; no new copy needed, the content already existed.

**Fourth finding, same day, not fixed - flagged for a decision**: `payment_gateway_settings_screen.dart` already uses `AppPageHeader`, and now registers Help content too, but it has no `GoRoute`/URL of its own and no access check inside the screen itself - it's currently only reachable by tapping through from inside Admin Panel (`/admin/:parishId`), which already gates on parish-admin/Super Admin access before you can get that far. Giving it a direct URL without first adding that same access check to the screen itself would open parish payment settings to anyone who guesses or is sent the link, so that part was deliberately left alone rather than fixed quietly - it needs its own access gate (mirroring Admin Panel's own `isParishAdmin`/Super-Admin check) before a URL would be safe, not just a route added.

## The theming contract

The proof this is possible without flattening every app into looking the same: `efunda_chat`'s own `ChatConfig`/`ChatTheme` (shared package, used by all three apps). Each app passes its own colors and font (CatholicSA: `ChatTheme(primary: AppColors.stone, background: AppColors.paper, headingFont: appSerif, ...)`); the package applies them consistently across every chat screen it draws, and even auto-corrects a color combination that fails WCAG AA text contrast rather than silently shipping it unreadable (confirmed live: CatholicSA's own brass-on-paper measured 2.75:1, needed 4.5:1 - the package darkens the text color itself, the app doesn't have to know or care). That's the model for the rest of this standard too: one shared implementation, an injectable theme object per app, never a copy-pasted screen per app that quietly drifts.

## Current state across the three apps

| | CatholicSA | iLapha (elapha_app) | eFundaSA (LMS app) |
|---|---|---|---|
| Router | `go_router` + `StatefulShellRoute` | Plain `MaterialApp(home: ...)`, `Navigator`/`MaterialPageRoute` | Plain `MaterialApp(home: ...)`, `Navigator`/`MaterialPageRoute` |
| Pages have real URLs | Yes (admin-tile gap above closed 2026-12-27) | No | No |
| Per-page Help panel | Yes (`HelpRailContent`, summary + items + docs link) | No - one global "?" button opens a single app-wide help sheet (WhatsApp/Call/Chat support/Messages/Emergency/language/text size/terms/privacy), not page-aware | No dedicated help system found at all yet |
| Chat | `efunda_chat`, inline rail (`ChatRailContent` + `ChatShortcut`) | `efunda_chat`, reached via the global help sheet's "Chat support"/"Messages" items | `efunda_chat`, under `features/chat/` - not yet surveyed in the same depth |
| Theme tokens | `AppColors` (`lib/theme/app_theme.dart`) | Not yet located in this survey | `Brand` (`lib/brand.dart`) - blue/green/grey, same "one file of constants" shape as `AppColors` |
| Own developer-site + docs-site | Yes | Yes (`docs.ilapha.co.za` linked from the help sheet) | Yes (folders present, content not surveyed) |

The router gap is the one to understand before anything else: "every page has its own URL" cannot be true for iLapha or eFundaSA until each adopts a router that supports it (`go_router`, most likely, for consistency with CatholicSA) - that's a bigger first step for those two apps than wiring in a Help rail, and should be planned as its own phase rather than assumed alongside everything else.

## Recommended direction: a shared package, not three copies

Right now the rails/Help/header system described above lives only inside CatholicSA's own `lib/`. Asking for "the same functionality, paste a directory and make it match" to work by hand-copying files into iLapha and eFundaSA would recreate the exact problem `efunda_chat`/`efunda_maps` already solved for chat and maps: three copies that quietly drift apart the next time one of them changes.

The more durable shape, mirroring `efunda_chat`'s own `ChatConfig`/`ChatTheme` pattern: a new shared package (tentatively `efunda_shell`, alongside `efunda_chat`/`efunda_maps` in the same GitHub org) holding `AppPageHeader`, the Help/Chat rail shells (`CollapsibleSideRail`/`RailQuickButtons`), the registration plumbing (`PageHeaderRegistrar`/`PageHelpMenuRegistrar` equivalents), `CenteredContent`, and `FullScreenToggleButton` - each taking an injectable theme object the same way `ChatTheme` does, so CatholicSA keeps its stone/paper/brass look, iLapha and eFundaSA keep theirs, and all three get identical behaviour and bugfixes for free from then on.

This is a genuinely larger undertaking than writing this document - not proposed as something to start today. A reasonable phased approach, for whenever the project owner wants to schedule it:

1. Extract the system out of CatholicSA into the new package, matching `efunda_chat`'s own shape (git dependency, injectable theme, a README with a worked example).
2. Switch CatholicSA itself over to consuming its own extracted package (so any gap between "what the package does" and "what CatholicSA actually needs" shows up immediately, on the app that already has every page built out).
3. Wire iLapha onto it (after it adopts `go_router`, per the gap above).
4. Wire eFundaSA/LMS onto it (same prerequisite).

## Sketch: a cross-app status dashboard

Not built - a plan only, for a future Super Admin / Developer Hub tile (reusing the existing `AdminMenuCard` pattern from this same document), once there's more than one app actually on this standard to track.

The idea: one screen, reachable from each app's own Super Admin hub (or from a dedicated internal tool, if the project owner ends up wanting one place that watches all three apps rather than three separate screens each watching only itself), showing something like:

| App | Branch/ref | Standard version | Pages total | Pages compliant | `efunda_chat` version | Last audited |
|---|---|---|---|---|---|---|
| CatholicSA | `main` | v1 (this doc) | ~40 | most (admin-tile gap closed 2026-12-27) | `look-0.2` (testing) | 2026-12-27 |
| iLapha | - | not yet | - | - | `main` | not yet |
| eFundaSA/LMS | - | not yet | - | - | - | not yet |

Where the data would come from is the open question worth deciding before building this: a small shared Firestore collection each app writes to (simplest, matches how these apps already share `efunda_chat`'s own Firestore-backed data), or a static file per app's repo that a GitHub Action updates on push and this screen reads at build/runtime. Either is reasonable; worth a short decision on its own rather than guessing into the dashboard's first version.

## Applying this to a new app or page

A short checklist for whoever (human or bot) is bringing a page, or a whole app, in line with this standard:

1. Confirm the app's router supports a real URL per page (`go_router` is the house choice - see the gap table above for the two apps that need this as a prerequisite step).
2. Confirm the app has its own single file of theme tokens (`AppColors`/`Brand`/equivalent) - reuse it, don't hardcode colors on the page.
3. Give the page a header: title, one-line description, icon, consistent with how every other page in that app presents itself (`AppPageHeader` in CatholicSA, or that app's own equivalent).
4. Register Help content: a short plain-language summary and/or jump-to items, shown in that app's Help panel (not a one-off dialog).
5. Make sure the page doesn't block the signed-in chat/assist path - either the persistent rail (wide) or the on-demand sheet (narrow) should still reach it, the way CatholicSA's `ChatShortcut` wrapping does.
6. Write the page up: a developer-site article (what it does, how it's wired - for whoever touches this code next) and, if it's end-user-facing, a docs-site article (plain language, linked from the page's own Help panel).
