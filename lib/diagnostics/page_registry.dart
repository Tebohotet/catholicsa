import '../services/firestore_service.dart';
import '../services/auth_service.dart';
import '../providers/page_diagnostics_provider.dart';

/// The single, central catalog of every real screen in the app - built
/// 2026-12-14, the project owner's own ask: "Page management, app
/// navigation routes... with this, I can just run them all to see what
/// page is failing," plus "ensure that we don't go around fixing what
/// the designers will have to fix... if the app is uniform, they just
/// change one main."
///
/// Two real, separate problems this fixes:
///
/// 1. Diagnostics used to be duplicated: the exact same TestCase list for
///    Map/Browse/Readings/Hymns lived in BOTH `home_screen.dart`'s own
///    `_syncDiagnosticsForTab` AND (for Map) `map_screen.dart`'s own
///    `initState` - two copies of the same truth, the exact kind of
///    drift risk this project has hit more than once already this week
///    (the "and"/multi-letter-suffix Bible-verse parsing fix needed TWICE
///    in two different files is the clearest example). Every page's
///    diagnostics now live here, ONCE, and every screen that registers
///    diagnostics calls into this file instead of inlining its own list.
///
/// 2. The Diagnostics page (`OurItemPage`) could only ever show whichever
///    ONE page last registered - confirmed from the project owner's own
///    words, "for now it is the same on every page": most screens in
///    this app (Admin Panel, Account, every Super Admin screen, Church/
///    Parish/Diocese/Province/Course detail, Messages, and more) have
///    never registered anything at all, so opening the bug icon from any
///    of them just showed whatever the last REGISTERING screen left
///    behind, or `OurItemPage`'s own generic fallback - genuinely the
///    same thing regardless of which of those pages you were actually
///    on. This registry is also what the new Page Management screen
///    (`page_management_screen.dart`) reads to run EVERY wired page's
///    diagnostics in one sweep, without needing to visit each page first.
///
/// Honest, not padded: only pages with a `diagnostics` builder below
/// actually have real checks. Every other page in [appPages] is real and
/// genuinely in the app, but its `diagnostics` is left `null` on purpose
/// rather than faked with a shallow or guessed check - a real, separate,
/// ongoing job to work through page by page, not claimed finished here.
class PageRegistryEntry {
  final String name;
  // The real web URL path this page answers to, e.g. '/map' - null means
  // genuinely no URL today (reached only by Navigator.push from inside
  // the app), which is the "the links are not working" gap the project
  // owner flagged separately - this field is what makes that gap visible
  // and countable, not guessed at.
  final String? route;
  // Relative to lib/ - where to actually go fix this page.
  final String sourceFile;
  final List<TestCase> Function()? diagnostics;
  // 2026-12-17, project owner's own ask - "my navigation routes, I need
  // to see if the app is universal, what is missing and why." A `route`
  // of null only ever said THAT a page has no real URL today, not why -
  // this says why, confirmed 2026-12-17 by actually reading each
  // unrouted screen's own constructor (what real data it requires), not
  // guessed. Left null for a page that already has a route - nothing to
  // explain there.
  final String? noRouteReason;
  // 2026-12-20, project owner's own ask - "add a basics label, I want to
  // see if every page has the basics, nav on center, URL, Access Roles
  // (who can access it)." Same honesty rule as noRouteReason above: null
  // means genuinely not yet audited, not "assumed fine." Filled in below
  // only where actually confirmed by reading that screen's own header
  // code and access checks - not guessed at from the page's name.
  //
  // navBasics: a short plain-English note on whether this page's header
  // matches the app's established pattern (centered/capped width, a
  // subtitle under the title, a working way back to Account/sign out -
  // either the shared AppPageHeader widget or a hand-rolled copy that
  // does the same things). null = not yet checked.
  final String? navBasics;
  // accessRoles: who can actually open this page and see real data on
  // it, confirmed from the real enforcing code (a route-level gate like
  // SuperAdminGate, a screen's own AuthService check, or genuinely public
  // with no gate at all) - not the UI alone, since a few screens only
  // hide a button rather than guard the page. null = not yet audited.
  final String? accessRoles;
  // Round 10, project owner's own ask - "Description and URL please,
  // Menu fixed on top on every page, please add that to be check on
  // page Management." URL is already covered by route/noRouteReason
  // above, so just the other two are new fields here. Same honesty
  // convention as navBasics/accessRoles: null means genuinely not yet
  // checked, filled in only where actually confirmed by reading that
  // screen's own code this session, not guessed from its name.
  //
  // hasDescription: does this page actually show the person a one-line
  // explanation of what it's for (a subtitle under its title, same idea
  // as Hymns' "Lyrics, sheet music, and audio for every hymn.") - not
  // whether the CODE has a doc comment, whether a real PERSON opening
  // the page sees one.
  final String? hasDescription;
  // menuFixed: does the top nav bar (back/search/profile) stay pinned
  // on screen while scrolling down this page, or does it scroll away
  // with everything else. Confirmed 2026-12-20 that every screen using
  // the shared AppPageHeader widget already gets this for free (the
  // header sits outside the scrolling body in a plain Column, not
  // inside a shared SingleChildScrollView - see shop_screen.dart's own
  // structure) - the 5 screens that still hand-roll their own header
  // (Church/Parish/Diocese/Province/Readings) put EVERYTHING, header
  // included, inside one SingleChildScrollView, so their header scrolls
  // away too. Migrating those 5 onto the real shared header (task #52/
  // #69) fixes this at the same time as the "Our Template" ask - not
  // done yet, scoped as its own round.
  final String? menuFixed;
  const PageRegistryEntry({
    required this.name,
    this.route,
    required this.sourceFile,
    this.diagnostics,
    this.noRouteReason,
    this.navBasics,
    this.accessRoles,
    this.hasDescription,
    this.menuFixed,
  });
}

// --- Shared diagnostics builders -------------------------------------
// Context-free on purpose (no BuildContext, no screen-local state) so
// they can run from ANY page, including a page you're not currently on -
// that's what lets the Page Management screen's "Run All" work at all.
// A screen with genuinely page-local state it wants tested instead (for
// example readings_screen.dart testing its own _selectedDate rather than
// today) is free to keep its own separate registerPageDiagnostics call
// alongside pulling from here - see readings_screen.dart's own initState
// for exactly that case, deliberately NOT migrated to a context-free
// builder here since "whatever date is actually on screen" can't be
// known from outside that screen.

List<TestCase> mapDiagnostics() => [
  TestCase('getAllChurches', () => FirestoreService().getAllChurches()),
  TestCase('getLiturgicalDay (today)', () => FirestoreService().getLiturgicalDay(DateTime.now())),
];

List<TestCase> browseDiagnostics() => [
  TestCase('getProvinces', () => FirestoreService().getProvinces()),
  TestCase('getActiveParishes', () => FirestoreService().getActiveParishes()),
];

List<TestCase> readingsDiagnostics() => [
  TestCase('getLiturgicalDay (today)', () => FirestoreService().getLiturgicalDay(DateTime.now())),
  TestCase('getFeastForDate (today)', () => FirestoreService().getFeastForDate(DateTime.now())),
];

List<TestCase> hymnsDiagnostics() => [
  TestCase('getHymns', () => FirestoreService().getHymns()),
];

List<TestCase> bibleDiagnostics() => [
  TestCase('getBibleTranslations', () => FirestoreService().getBibleTranslations()),
  TestCase('searchBibleVerses (test query)', () async {
    final translations = await FirestoreService().getBibleTranslations();
    if (translations.isEmpty) return 'No translations exist yet - nothing to search';
    return FirestoreService().searchBibleVerses(translationCode: translations.first['id'], query: 'god');
  }),
];

// 2026-12-14: first batch of diagnostics for screens beyond the original
// 5 - each one here calls an existing, already-used-elsewhere, read-only,
// zero-required-argument service method (confirmed by reading the real
// screen's own existing code, not guessed at), so none of these can ever
// write/change real data just by being run. Screens whose own real data
// calls all need a specific parish/church/diocese id (most of the app -
// Church/Parish/Diocese/Province/Course detail, Admin Panel, Messages,
// and more) are intentionally left with `diagnostics: null` in the
// catalog below rather than faked with a made-up id - a real, honest,
// still-open follow-up (see PROJECT_STATUS.md), not finished here.

List<TestCase> knowYourStuffDiagnostics() => [
  TestCase('getKnowYourStuffSections', () => FirestoreService().getKnowYourStuffSections()),
];

List<TestCase> eventsDiagnostics() => [
  TestCase('getAllUpcomingEvents', () => FirestoreService().getAllUpcomingEvents()),
];

List<TestCase> shopDiagnostics() => [
  TestCase('getNationalProducts', () => FirestoreService().getNationalProducts()),
];

List<TestCase> myBibleBookmarksDiagnostics() => [
  TestCase('getMyBibleBookmarks', () => FirestoreService().getMyBibleBookmarks()),
];

List<TestCase> myBibleNotesDiagnostics() => [
  TestCase('getMyBibleVerseNotes', () => FirestoreService().getMyBibleVerseNotes()),
];

// These three mirror their screen's own real call exactly (same
// AuthService().currentUser?.uid ?? '' guard the screen itself uses) -
// run while signed out, they're expected to come back with an empty
// list, not a failure, so that's still a genuine pass.
List<TestCase> myDonationsDiagnostics() => [
  TestCase('getMyDonations', () => FirestoreService().getMyDonations(AuthService().currentUser?.uid ?? '')),
];

List<TestCase> myOrdersDiagnostics() => [
  TestCase('getMyOrders', () => FirestoreService().getMyOrders(AuthService().currentUser?.uid ?? '')),
];

List<TestCase> mySalesDiagnostics() => [
  TestCase('getMySales', () => FirestoreService().getMySales(AuthService().currentUser?.uid ?? '')),
];

List<TestCase> accountDiagnostics() => [
  TestCase('AuthService().currentUser (sync check)', () async => AuthService().currentUser?.uid ?? 'not signed in'),
  TestCase('isSuperAdminOrDeveloper', () => AuthService().isSuperAdminOrDeveloper()),
];

// 2026-12-20: shared text for every /super-admin/* route - confirmed by
// reading widgets/super_admin_gate.dart, which every one of these routes
// is wrapped in (see app.dart). One string so all 8 pages stay consistent
// if this ever needs wording changed, rather than 8 separate copies.
const _superAdminAccess = 'Super Admin or Developer only - enforced by SuperAdminGate '
    "wrapping the route in app.dart (checks AuthService().isSuperAdminOrDeveloper()). That "
    "widget's own comment is explicit this is a UI-only gate, not the real security boundary - "
    "firestore.rules' own isSuperAdmin()/isDeveloper() checks protect the actual data regardless.";

// --- The catalog --------------------------------------------------------
// Routes taken directly from app.dart's own GoRouter config - the only
// source of truth for what actually has a real URL today. Everything
// else listed here is a real screen (confirmed present in lib/screens/
// 2026-12-14) reached only by Navigator.push, so `route` is left null
// rather than guessed at.
final List<PageRegistryEntry> appPages = [
  const PageRegistryEntry(name: 'About Us (landing)', route: '/', sourceFile: 'screens/landing_screen.dart',
      navBasics: "2026-12-22 (centering audit): hand-rolled header, body already centered via "
          'Center+ConstrainedBox(960) - confirmed compliant, just undocumented until now. Checked 2026-12-23: '
          'this one is NOT like the other detail screens - there is no separate stone-background title bar '
          'at all, the whole thing (logo, "About Us" heading, intro text, "Continue" button) is one single '
          'SingleChildScrollView. Flagging honestly rather than guessing: this may well be by design, since '
          "it's the app's own entry/welcome screen with no back arrow and nothing to navigate away from "
          'until the reader taps Continue - not clearly the same bug as a detail page whose header scrolls '
          'away mid-use. Left unchanged pending the project owner\'s own call.',
      hasDescription: 'Yes, in effect - the whole page IS an explanation of what the app does ("About Us" '
          'heading plus the intro paragraph), just not as a short fixed-header subtitle the way other pages '
          'have one.'),
  // 'Onboarding' removed from this list 2026-12-21 - this entry's own
  // noRouteReason had already confirmed it as dead code (nothing in
  // app.dart reached it since the carousel was removed 2026-11-28); the
  // file itself (screens/onboarding_screen.dart) has now been deleted
  // along with this entry, rather than leaving confirmed-dead code and
  // its own tracking row sitting around indefinitely.
  const PageRegistryEntry(name: 'Map', route: '/map', sourceFile: 'screens/map_screen.dart', diagnostics: mapDiagnostics,
      navBasics: 'Uses the shared AppPageHeader widget. 2026-12-22 (centering audit): the project owner\'s own '
          'rule is "everything centered except maps" - the FlutterMap canvas itself (a fixed-height '
          "320px SizedBox, not stretched) correctly stays full-bleed, left untouched. But this screen's "
          'separate list-view mode (a scrollable list of nearby churches shown alongside/below the map, not '
          'part of it) was a genuine gap - that list is now wrapped in CenteredContent, matching every other '
          'list in the app.',
      accessRoles: 'Public - no sign-in needed.',
      hasDescription: 'Yes - "Real coordinates, live distance from wherever you are." subtitle, confirmed '
          '2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23: uses PageHeaderRegistrar (tabIndex 0), header sits outside '
          'the scrolling body.'),
  const PageRegistryEntry(name: 'Browse', route: '/browse', sourceFile: 'screens/browse_screen.dart', diagnostics: browseDiagnostics,
      navBasics: "Hand-rolled header (_StoneHeader, matches AppPageHeader's look) - body content "
          'centered via CenteredContent.',
      accessRoles: 'Public - no sign-in needed. Admin controls (add church, manage parish) only show for an '
          'account that is this parish\'s own admin, or Super Admin/Developer.',
      hasDescription: 'Yes - "Every province, diocese, and parish in one place." subtitle under the title '
          '(confirmed live, 2026-12-20).',
      menuFixed: 'Mixed - confirmed 2026-12-23. The top-level country list (_CountryListScreen) uses the '
          'real AppPageHeader via PageHeaderRegistrar and is pinned. Two deeper, separately-pushed screens '
          'further down this same hierarchy - DioceseListScreen (province picked, >1 diocese) and '
          'ParishListScreen (diocese picked, >1 parish) - still put their own _StoneHeader inside their own '
          'SingleChildScrollView each, so those two are NOT pinned yet. Not folded into this one Browse row '
          'as separate registry entries since neither has its own real route (both are Navigator.push-only '
          'steps inside Browse\'s hierarchy, same as Province/Diocese/Parish detail\'s own single-item skip).'),
  const PageRegistryEntry(name: 'Readings', route: '/readings', sourceFile: 'screens/readings_screen.dart', diagnostics: readingsDiagnostics,
      navBasics: '2026-12-20 (round 8): hand-rolled header, not yet migrated to the shared AppPageHeader - '
          'both the title row and the date-nav row below it are now centered to match (previously the '
          'date-nav row reached the true window edges, a confirmed bug).',
      accessRoles: 'Public - no sign-in needed. The pencil "edit this page" icon only shows for a real '
          'Super Admin (isRealSuperAdminProvider).',
      hasDescription: 'Yes - "Today\'s Mass readings and reflection." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - ** FIXED, confirmed 2026-12-23 ** now uses PageHeaderRegistrar (tabIndex 2), header '
          'sits outside the scrolling body.'),
  const PageRegistryEntry(name: 'Hymns', route: '/hymns', sourceFile: 'screens/hymns_screen.dart', diagnostics: hymnsDiagnostics,
      navBasics: '2026-12-20 (round 8): hand-rolled header, not yet migrated to the shared AppPageHeader - '
          'the header was already centered, but the search box and hymn list below it were not (confirmed '
          'from the project owner\'s own screenshot) - fixed this round to match.',
      accessRoles: 'Public - no sign-in needed. Edit mode (hide/show, add/edit a hymn) only shows for an admin.',
      hasDescription: 'Yes - "Lyrics, sheet music, and audio for every hymn." subtitle under the title '
          '(confirmed live, 2026-12-20).',
      menuFixed: 'Yes - confirmed 2026-12-23: uses PageHeaderRegistrar (tabIndex 3), header sits outside '
          'the scrolling body.'),
  const PageRegistryEntry(name: 'Hymn PDF viewer', route: '/hymns/pdf', sourceFile: 'screens/pdf_viewer_screen.dart',
      navBasics: '2026-12-22 (centering audit): deliberately left full-bleed, same reasoning as Map\'s own '
          'exception - this is a full-page document viewer that already auto-fits the PDF to the screen, so '
          'capping its width would just shrink the useful viewing area with no real benefit, not an oversight. '
          'Confirmed 2026-12-23: uses the real AppPageHeader widget (hidden only in full-screen zoom mode, by '
          "design) as a sibling of the scrolling Expanded body - pinned.",
      hasDescription: 'Yes - "Hymn sheet music." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23 (hidden on purpose in full-screen mode, not a bug).'),
  const PageRegistryEntry(name: 'Church detail', route: '/church/:parishId/:churchId', sourceFile: 'screens/church_detail_screen.dart',
      navBasics: '** FIXED 2026-12-23 ** (project owner\'s own ask: "Center all the pages... add the title", '
          'and separately "no need to have the back text, just the top title") - this was the last of the '
          'originally-flagged 5 hand-rolled-header screens (Church/Parish/Diocese/Province/Readings) still '
          'putting its header inside the shared body scroll view; migrated onto PageHeaderRegistrar '
          '(tabIndex null - this screen has no tab-embedding case, unlike Parish/Province/Diocese), same as '
          'the other 4. "Churches" / "See all the details about this church." title+subtitle replaces the '
          'old bare back-arrow-plus-breadcrumb row. Still centered via CenteredContent underneath (unchanged '
          "from round 8/10's own Center+ConstrainedBox(960) fix, just re-homed).",
      accessRoles: 'Public - no sign-in needed. "Manage this church" button only shows for this parish\'s '
          'own admin, or Super Admin/Developer.',
      hasDescription: '** FIXED 2026-12-23 ** - yes, "See all the details about this church." subtitle '
          'under the title.',
      menuFixed: '** FIXED 2026-12-23 ** - yes, now uses PageHeaderRegistrar, header sits outside the '
          'scrolling body.'),
  const PageRegistryEntry(name: 'Parish detail', route: '/:parishSlug', sourceFile: 'screens/parish_detail_screen.dart',
      navBasics: '** FIXED 2026-12-23 ** (project owner\'s own ask: "Center all the pages... add the title") - '
          'rebuilt onto the same PageHeaderRegistrar mechanism Map/Browse/Readings/Hymns use (header moved '
          'outside the scrolling body, instead of the old hand-rolled Center+ConstrainedBox(960) copy), with '
          'a generic "Parishes" / "See all the details about this parish." title+subtitle and this parish\'s '
          'own name underneath - same pattern now shared by Province/Diocese below. A banner photo + darken '
          'overlay (optional, admin-set) was also added to this header, same as Church\'s own banner.',
      accessRoles: 'Public - no sign-in needed. "Manage this parish" button/admin controls only show for '
          "this parish's own admin, or Super Admin/Developer.",
      hasDescription: '** FIXED 2026-12-23 ** - yes, "See all the details about this parish." subtitle under '
          'the title (task #79).',
      menuFixed: '** FIXED 2026-12-23 ** - yes, now uses PageHeaderRegistrar (tabIndex null, or 1 when '
          'embedded as Browse\'s own tab root by the single-parish skip), header sits outside the scrolling body.'),
  const PageRegistryEntry(name: 'Admin Panel', route: '/admin/:parishId', sourceFile: 'screens/admin_panel_screen.dart',
      navBasics: '2026-12-22 (centering audit): already uses CenteredContent - confirmed compliant, just '
          'undocumented until now. Confirmed 2026-12-23: hand-rolled header (Container, stone background) '
          'is a sibling of the scrolling Expanded body - pinned, same shape as every other page\'s header.',
      hasDescription: '** FIXED 2026-12-23 ** - added "Add churches, set Mass times, and manage this '
          'parish\'s notices and settings." subtitle; previously just the bare words "Admin Panel" plus '
          'a conditional "Signed in as Priest/Secretary" line (real information, kept, now underneath).',
      menuFixed: 'Yes - confirmed 2026-12-23.',
      accessRoles: '** FIXED 2026-12-21 ** (flagged 2026-12-20) - reached directly by this URL, this '
          "screen used to have NO access check of its own: it fetched the signed-in account's role for "
          'this parish (_role, via AuthService().getAdminProfile) but only ever used that to toggle a '
          'couple of specific buttons (priest-only finance/approve controls); it never blocked the page, '
          'the church list, or most editing controls from rendering for an account with no real role here '
          "at all - the same gap Super Admin's own routes had before SuperAdminGate (widgets/"
          'super_admin_gate.dart) was added 2026-12-14 to close it there. Now gated the same way: '
          'AuthService().canManageParish(parishId) (a registered admin for this parish, of any role, or a '
          'Super Admin/Developer) must return true before the real panel renders at all - everyone else '
          'sees "Admin access needed," same pattern as SuperAdminGate, including its reactive '
          'authStateChanges-based check so a genuine admin landing here mid-auth-restore isn\'t '
          'incorrectly locked out either (see that same fix on Super Admin\'s own gate, same round). '
          'Firestore rules remain the real security boundary underneath regardless.'),
  const PageRegistryEntry(name: 'Bible', route: '/bible', sourceFile: 'screens/bible_screen.dart', diagnostics: bibleDiagnostics,
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - this page had been wrongly assumed compliant '
          "earlier (its only ConstrainedBox usages are maxHeight caps for dropdown/search-result popups, not "
          'a body-width cap) - on a wide screen the actual verse text ran edge-to-edge. All four real states '
          '(no book/chapter selected yet, chapter not available for this translation, and the main '
          'chapter-reading view) are now wrapped in CenteredContent. Confirmed 2026-12-23: hand-rolled header '
          '(Container, stone background) is a sibling of the scrolling body - pinned.',
      hasDescription: 'Not a fixed subtitle, but a small-caps "headerLabel" line (e.g. the translation/'
          'testament) always shows above the book/chapter title (headerTitle) - dynamic, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Account / Sign in', route: '/account', sourceFile: 'screens/account_screen.dart', diagnostics: accountDiagnostics,
      navBasics: 'Corrected 2026-12-23: NOT the shared AppPageHeader widget, as this entry previously (and '
          "wrongly) claimed - it's a hand-rolled header (Container, stone background) matching that widget's "
          'look, same pattern as Settings/Admin Panel/Quiz/etc. Confirmed a sibling of the scrolling Expanded '
          'body - pinned.',
      hasDescription: 'Yes - "Sign in to save favourites and send messages." (signed out) or "Your profile, '
          'messages, and settings." (signed in) - confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  // 2026-12-22: Messages replaced by Chat everywhere in the UI (CHAT.md
  // section 3) - /messages now just redirects to /chat in app.dart.
  // messages_inbox_screen.dart/chat_screen.dart stay on disk (CHAT.md's
  // own old-conversation migration script may still need them), just no
  // longer reachable as their own pages.
  const PageRegistryEntry(name: 'Messages inbox (redirects to Chat)', route: '/messages', sourceFile: 'screens/messaging/messages_inbox_screen.dart',
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the signed-in ListView.separated is now wrapped '
          'in CenteredContent. The signed-out state (a compact centered message) needed no change.'),
  const PageRegistryEntry(name: 'Chat thread (old link, opens real Chat)', route: '/messages/:otherUid', sourceFile: 'screens/messaging/open_chat_screen.dart'),
  // 2026-12-23: these 4 real, routed Chat screens (app.dart's own '/chat',
  // '/chat/reports', '/chat/legal', '/chat/helpdesk') were missing from this
  // catalog entirely - genuinely in the app, with real URLs, and never
  // audited at all until now, not a gap the project owner's own pasted
  // table could have caught either since it's an export of this same file.
  const PageRegistryEntry(name: 'Chat', route: '/chat', sourceFile: 'screens/messaging/chat_home_screen.dart',
      navBasics: 'Confirmed 2026-12-23: uses the real AppPageHeader widget as a sibling of the scrolling body.',
      hasDescription: 'Yes - "Your conversations" when signed in, "Sign in to see your conversations." '
          'when not - confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.',
      accessRoles: 'Public page - anyone can open it, but the real conversation list only shows once '
          'signed in (signedIn = FirebaseAuth.instance.currentUser != null, checked directly in this '
          'screen, confirmed 2026-12-23). "Get help"/"Helpdesk" icons only show when signed in.'),
  const PageRegistryEntry(name: 'Chat reports', route: '/chat/reports', sourceFile: 'screens/messaging/chat_home_screen.dart',
      navBasics: 'Confirmed 2026-12-23: uses the real AppPageHeader widget as a sibling of the scrolling body.',
      hasDescription: 'Yes - "Reported messages, with the messages around them" subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.',
      accessRoles: 'Moderators (reported-message review) - this screen\'s own code (ChatReportsScreen) has '
          'NO access check of its own; it hands off entirely to ChatReportsView, which lives in the separate '
          'efunda_chat package (out of scope - see this engagement\'s own standing rule on that package), so '
          'the real gate, if any, is inside that package, not confirmed from here. main.dart\'s isChatStaff() '
          '(Super Admin/Developer) is the one app-level definition of "chat staff" that exists, but nothing '
          'confirms ChatReportsView actually uses it.'),
  const PageRegistryEntry(name: 'Chat legal', route: '/chat/legal', sourceFile: 'screens/messaging/chat_home_screen.dart',
      navBasics: 'Confirmed 2026-12-23: uses the real AppPageHeader widget as a sibling of the scrolling body.',
      hasDescription: 'Yes - "Lawful requests, legal holds and the audit trail" subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.',
      accessRoles: 'This screen\'s own doc comment says "Only security, the CEO office and auditors see '
          'anything here" - but, same as Chat reports above, ChatLegalScreen itself has no access check; '
          'that would have to be enforced inside ChatLegalView (efunda_chat package, out of scope), not '
          'confirmed from here.'),
  const PageRegistryEntry(name: 'Chat helpdesk', route: '/chat/helpdesk', sourceFile: 'screens/messaging/chat_home_screen.dart',
      navBasics: 'Confirmed 2026-12-23: uses the real AppPageHeader widget as a sibling of the scrolling body.',
      hasDescription: 'Yes - "Support requests for your parish and CatholicSA" subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Province detail', route: '/province/:provinceId', sourceFile: 'screens/province_detail_screen.dart',
      navBasics: '** FIXED 2026-12-23 ** (project owner\'s own ask: "Center all the pages... add the title") - '
          'same rebuild as Parish detail above: PageHeaderRegistrar (replacing the old hand-rolled '
          'Center+ConstrainedBox(960) copy), "Provinces" / "See all the details about this province." title+'
          'subtitle with this province\'s own name underneath, and the same optional banner photo + darken '
          'overlay. An "Edit this province" button (name + banner, reachable right from this page) was added '
          'next to the existing "Manage shared content" one - country reassignment deliberately stays '
          'Super Admin -> Directory\'s own job, not duplicated here.',
      accessRoles: 'Public - no sign-in needed.',
      hasDescription: '** FIXED 2026-12-23 ** - yes, "See all the details about this province." subtitle '
          'under the title (task #79).',
      menuFixed: '** FIXED 2026-12-23 ** - yes, now uses PageHeaderRegistrar (tabIndex null, or 1 when '
          'embedded as Browse\'s own tab root by the single-province skip), header sits outside the '
          'scrolling body.'),
  const PageRegistryEntry(name: 'Diocese detail', route: '/diocese/:dioceseId', sourceFile: 'screens/diocese_detail_screen.dart',
      navBasics: '** FIXED 2026-12-23 ** (project owner\'s own ask: "Center all the pages... add the title", '
          'and separately "Diocese, provinces, Banner please") - same rebuild as Province detail above: '
          'PageHeaderRegistrar, "Dioceses" / "See all the details about this diocese." title+subtitle, this '
          "diocese's own Archdiocese/Diocese type badge and name kept underneath (real information, not just "
          'decoration), and the same optional banner photo + darken overlay. An "Edit this diocese" button '
          '(name + banner) was added next to the existing "Manage shared content" one - dioceseType/'
          "metropolitanSeeId/province reassignment deliberately stay Super Admin -> Directory's own job.",
      accessRoles: 'Public - no sign-in needed.',
      hasDescription: '** FIXED 2026-12-23 ** - yes, "See all the details about this diocese." subtitle '
          'under the title (task #79).',
      menuFixed: '** FIXED 2026-12-23 ** - yes, now uses PageHeaderRegistrar (tabIndex null, or 1 when '
          'embedded as Browse\'s own tab root by the single-diocese skip), header sits outside the '
          'scrolling body.'),
  const PageRegistryEntry(
    name: 'Association detail',
    sourceFile: 'screens/association_detail_screen.dart',
    noRouteReason: 'Needs the whole association record passed in, not just an id - a URL could '
        'carry parishId but has nowhere to carry the rest. Would need a small change to this '
        "screen so it fetches the association by id itself, the way Church detail's screen does, "
        'before it could get a real route.',
    navBasics: '** FIXED 2026-12-22 ** (centering audit) - body list now wrapped in CenteredContent. '
        'Confirmed 2026-12-23: hand-rolled header (Container, stone background) is a sibling of the '
        'scrolling Expanded body - pinned.',
    hasDescription: 'No fixed subtitle under the title, which is just the association\'s own name - '
        "but the association's own purpose text, when set, is the very first thing shown in the body "
        'right below the header, so the page\'s point is still not left unexplained.',
    menuFixed: 'Yes - confirmed 2026-12-23.',
  ),
  const PageRegistryEntry(name: 'Course list', route: '/courses/:parishId/:churchId', sourceFile: 'screens/course_list_screen.dart',
      navBasics: '2026-12-22 (centering audit): already uses CenteredContent - confirmed compliant, just '
          'undocumented until now. Confirmed 2026-12-23: hand-rolled header (Container, stone background) '
          'plus a separate sort-chip row are both siblings of the scrolling Expanded body - pinned.',
      hasDescription: 'Yes - the church\'s own name (widget.churchName) shows under the "Courses" title, '
          'confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Course detail', route: '/course/:parishId/:churchId/:courseId', sourceFile: 'screens/course_detail_screen.dart',
      navBasics: '2026-12-22 (centering audit): already uses CenteredContent - confirmed compliant, just '
          'undocumented until now. Confirmed 2026-12-23: hand-rolled header (Container, stone background) '
          'is a sibling of the scrolling Expanded body - pinned.',
      hasDescription: 'Yes - "with {catechist name}" shows under the course title (via VerifiedName), '
          'confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(
    name: 'Lesson editor',
    sourceFile: 'screens/lesson_editor_screen.dart',
    noRouteReason: 'Admin-only editing screen - needs an optional existing lesson object plus a '
        'computed nextOrder, not just an id. Deliberately reachable only by push, same as the '
        'other AdminSectionHost sub-pages (Dev Flags, Saints Database, and the rest) - a scope '
        "choice made when the Super Admin routes were added, see this file's own comment above "
        'and app.dart - not a bug.',
    navBasics: '** FIXED 2026-12-22 ** (centering audit) - body list now wrapped in CenteredContent. '
        'Confirmed 2026-12-23: hand-rolled header (Container, stone background) is a sibling of the '
        'scrolling Expanded body - pinned.',
    hasDescription: 'No subtitle - just "Edit Lesson" or "Add Lesson", which is self-evident for an '
        'admin editing form reached from a specific course\'s own lesson list.',
    menuFixed: 'Yes - confirmed 2026-12-23.',
  ),
  const PageRegistryEntry(name: 'Know Your Stuff', route: '/know-your-stuff', sourceFile: 'screens/know_your_stuff_screen.dart', diagnostics: knowYourStuffDiagnostics,
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - body list now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: uses the real AppPageHeader widget as a sibling of the scrolling body '
          '(not inside it), same as every other AppPageHeader page in this file.',
      hasDescription: 'Yes - "Short lessons and quizzes on the faith, at your own pace." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23: AppPageHeader sits outside the scrolling body (Expanded wraps '
          'just the list).'),
  const PageRegistryEntry(
    name: 'Quiz',
    sourceFile: 'screens/quiz_screen.dart',
    noRouteReason: 'Needs parishId + churchId + courseId + lessonId - four plain ids. Could get a '
        'route the same safe way as Course detail above, just a longer path. Not yet done.',
    navBasics: '** PARTIALLY FIXED 2026-12-22 ** (centering audit) - the question view (_buildQuestion) is '
        'now wrapped in CenteredContent; the result view (_ResultView) needed no change, since it already '
        'centers itself with Center + Column(mainAxisSize: min) and never stretches full-width. Confirmed '
        '2026-12-23: hand-rolled header (Container, stone background) is a sibling of the scrolling '
        'Expanded body - pinned.',
    hasDescription: 'No subtitle - just "Quiz", self-evident since this screen is always reached from a '
        'specific lesson the learner was just reading.',
    menuFixed: 'Yes - confirmed 2026-12-23.',
  ),
  const PageRegistryEntry(name: 'Events', route: '/events', sourceFile: 'screens/events_screen.dart', diagnostics: eventsDiagnostics,
      navBasics: 'Confirmed 2026-12-23: uses the real AppPageHeader widget as a sibling of the scrolling '
          'body (not inside it).',
      hasDescription: 'Yes - "Upcoming parish and diocese events, nearest first." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23: AppPageHeader sits outside the scrolling body.',
      accessRoles: 'Public - no sign-in needed.'),
  const PageRegistryEntry(name: 'Search', route: '/search', sourceFile: 'screens/search_screen.dart',
      navBasics: '** PARTIALLY FIXED 2026-12-22 ** (centering audit) - the results list is now wrapped in '
          'CenteredContent. The scope-chip row, tab-chip row, and filter fields above it are NOT yet '
          'centered - a deliberate, honest partial fix given the scope of this round, not hidden. Confirmed '
          '2026-12-23: the header (title + search field + those chip/filter rows) is a sibling of the '
          'scrolling Expanded results list - pinned.',
      hasDescription: 'No subtitle line under the title - deliberately left alone 2026-12-23: unlike other '
          'pages, the search field itself sits directly under "Search" and makes the page\'s purpose '
          'self-evident; a generic subtitle above a literal search box would just be redundant.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Settings', route: '/settings', sourceFile: 'screens/settings_screen.dart',
      navBasics: 'Confirmed 2026-12-23: hand-rolled header (Container, stone background) is a sibling of '
          "the scrolling Expanded body, same pinned shape as every other page's header - just not "
          'literally AppPageHeader/PageHeaderRegistrar.',
      hasDescription: '** FIXED 2026-12-23 ** - added "Language, notifications, privacy, and accessibility." '
          'subtitle under the title; previously just the bare word "Settings" with nothing underneath.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Priest profile', route: '/priest/:parishId/:priestId', sourceFile: 'screens/priest_profile_screen.dart',
      navBasics: '2026-12-22 (centering audit): already uses Center+ConstrainedBox - confirmed compliant, '
          'just undocumented until now. ** FIXED 2026-12-23 ** - the header (back arrow, avatar, name/role/'
          'Pill) used to be the first item inside the same SingleChildScrollView as the whole rest of the '
          'page, so it scrolled away - same bug, same fix, as Church/Parish/Province/Diocese detail: pulled '
          'out as its own `header` local, made a sibling of the scrolling Expanded body instead.',
      hasDescription: 'Yes - name, role, and a Private/Public Pill all show in the header, confirmed '
          '2026-12-23.',
      menuFixed: '** FIXED 2026-12-23 ** - yes, see navBasics.'),
  const PageRegistryEntry(name: 'User profile (public)', route: '/user/:uid', sourceFile: 'screens/user_profile_screen.dart',
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the body (returned from inside the FutureBuilder) '
          'is now wrapped in CenteredContent. ** FIXED 2026-12-23 ** - the header (back arrow, avatar, name, '
          'Message button) used to be the first item inside the same scrolling Column as the whole rest of '
          "the profile, so it scrolled away - same bug, same fix, as Church/Parish/Province/Diocese detail: "
          'pulled out as its own `header` local, made a sibling of the scrolling Expanded body instead.',
      hasDescription: 'Yes - the person\'s own name and email show in the header, confirmed 2026-12-23.',
      menuFixed: '** FIXED 2026-12-23 ** - yes, see navBasics.'),
  const PageRegistryEntry(name: 'My Bible Bookmarks', route: '/my-bible-bookmarks', sourceFile: 'screens/my_bible_bookmarks_screen.dart', diagnostics: myBibleBookmarksDiagnostics,
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - body list now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body.',
      hasDescription: 'Yes - "Verses you\'ve saved for later." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'My Bible Notes', route: '/my-bible-notes', sourceFile: 'screens/my_bible_notes_screen.dart', diagnostics: myBibleNotesDiagnostics,
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - body list now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body.',
      hasDescription: 'Yes - "Your own notes on verses you\'ve read." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'My Donations', route: '/my-donations', sourceFile: 'screens/my_donations_screen.dart', diagnostics: myDonationsDiagnostics,
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the AsyncSection body is now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body.',
      hasDescription: 'Yes - "Donations you\'ve made through the app." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'My Listings', route: '/my-listings', sourceFile: 'screens/my_listings_screen.dart',
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the AsyncSection body is now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body.',
      hasDescription: 'Yes - "Items you\'re selling in the marketplace." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'My Orders', route: '/my-orders', sourceFile: 'screens/my_orders_screen.dart', diagnostics: myOrdersDiagnostics,
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the AsyncSection body is now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body.',
      hasDescription: 'Yes - "Things you\'ve bought in the marketplace." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'My Sales', route: '/my-sales', sourceFile: 'screens/my_sales_screen.dart', diagnostics: mySalesDiagnostics,
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the AsyncSection body is now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body.',
      hasDescription: 'Yes - "Marketplace sales and buyer messages." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Shop', route: '/shop', sourceFile: 'screens/shop_screen.dart', diagnostics: shopDiagnostics,
      navBasics: 'Uses the shared AppPageHeader widget.', accessRoles: 'Public - no sign-in needed.',
      hasDescription: 'Yes - confirmed 2026-12-23 (see shop_screen.dart\'s own AppPageHeader subtitle).',
      menuFixed: 'Yes - this is the file page_registry.dart\'s own original reference example for the '
          'AppPageHeader-stays-pinned pattern.'),
  const PageRegistryEntry(
    name: 'Product detail',
    sourceFile: 'screens/product_detail_screen.dart',
    noRouteReason: 'Needs the whole product record passed in, not just an id - same situation as '
        'Association detail above. Needs a small screen change to fetch by id before it could get '
        'a real route.',
    navBasics: '** FIXED 2026-12-22 ** (centering audit) - body list now wrapped in CenteredContent. '
        'Confirmed 2026-12-23: hand-rolled header (Container, stone background) is a sibling of the '
        'scrolling Expanded body - pinned.',
    hasDescription: 'No subtitle under the title, which is just the product\'s own name - but price, '
        'description and seller details are all shown right at the top of the body, so the page\'s '
        'point is still not left unexplained.',
    menuFixed: 'Yes - confirmed 2026-12-23.',
  ),
  const PageRegistryEntry(
    name: 'Payment gateway settings',
    sourceFile: 'screens/payment_gateway_settings_screen.dart',
    noRouteReason: 'Needs only parishId - could get a route the same way Admin Panel did, but '
        "it's an AdminSectionHost sub-page and was deliberately left push-only, same scope choice "
        'as Lesson editor above. Worth revisiting if admins ever need to send a direct link to '
        'this one specifically; not a bug today.',
    navBasics: '** FIXED 2026-12-22 ** (centering audit) - body now wrapped in CenteredContent. Confirmed '
        '2026-12-23: AppPageHeader is a sibling of the scrolling body.',
    hasDescription: 'Yes - "How this parish gets paid for marketplace sales." subtitle, confirmed 2026-12-23.',
    menuFixed: 'Yes - confirmed 2026-12-23.',
  ),
  const PageRegistryEntry(name: 'Privacy policy', route: '/privacy-policy', sourceFile: 'screens/privacy_policy_screen.dart',
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - body now wrapped in CenteredContent. Confirmed '
          '2026-12-23: hand-rolled header (Container, stone background) is a sibling of the scrolling '
          'Expanded body - pinned.',
      hasDescription: 'No subtitle - just "Privacy Policy", self-evident for a legal document page.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Server-driven page', route: '/page/:pageId', sourceFile: 'screens/server_driven_page_screen.dart',
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the SingleChildScrollView branch is now wrapped '
          'in CenteredContent. Confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body, with '
          "this server-driven page's own title/subtitle fields passed straight through as its title/subtitle.",
      hasDescription: 'Depends on the page\'s own data - renders page[\'subtitle\'] if the Super Admin set one '
          'when creating this page, otherwise none. Not a fixed yes/no the way a hardcoded screen is.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin hub', route: '/super-admin', sourceFile: 'screens/super_admin_hub_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body list '
          'now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "Tools for managing the whole app." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23: AppPageHeader is a sibling of the scrolling body (this file\'s '
          'own first confirmed example of the pattern).'),
  const PageRegistryEntry(name: 'Super Admin: parishes', route: '/super-admin/parishes', sourceFile: 'screens/super_admin_parishes_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body list '
          'now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "Every parish and church in one list." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin: directory', route: '/super-admin/directory', sourceFile: 'screens/super_admin_directory_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body list '
          'now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "Countries, provinces, and the audit log." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin: users', route: '/super-admin/users', sourceFile: 'screens/super_admin_users_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body '
          '(SingleChildScrollView) now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "Every signed-up user and their roles." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin: store', route: '/super-admin/store', sourceFile: 'screens/super_admin_store_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body list '
          'now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "National marketplace fee and settings." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin: system', route: '/super-admin/system', sourceFile: 'screens/super_admin_system_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body list '
          '(ListView.separated) now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "App-wide settings and system tools." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin: designer', route: '/super-admin/designer', sourceFile: 'screens/super_admin_designer_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body list '
          'now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "Branding, colours, and app-wide design tokens." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin: development', route: '/super-admin/development', sourceFile: 'screens/super_admin_development_screen.dart',
      navBasics: 'Uses the shared AppPageHeader widget. ** FIXED 2026-12-22 ** (centering audit) - body list '
          'now also wrapped in CenteredContent.', accessRoles: _superAdminAccess,
      hasDescription: 'Yes - "Developer-only tools and flags." subtitle, confirmed 2026-12-23.',
      menuFixed: 'Yes - confirmed 2026-12-23.'),
  const PageRegistryEntry(name: 'Super Admin: full panel', route: '/super-admin/roles', sourceFile: 'screens/super_admin_panel_screen.dart',
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - the top-level SingleChildScrollView body is now '
          'wrapped in CenteredContent. Confirmed 2026-12-23: hand-rolled header (Container, stone background) '
          'is a sibling of the scrolling Expanded body - pinned.',
      hasDescription: 'No fixed subtitle under "Super Admin — Roles" - but the very first line of the body '
          'is instructional text telling the Super Admin how to search ("The person must have signed in '
          'with Google at least once already..."), so the page\'s purpose is not left unexplained.',
      menuFixed: 'Yes - confirmed 2026-12-23.',
      accessRoles: _superAdminAccess),
  const PageRegistryEntry(name: 'Page Management (this screen)', route: '/page-management', sourceFile: 'screens/page_management_screen.dart',
      navBasics: '** PARTIALLY FIXED 2026-12-22 ** (centering audit) - the main page list is now wrapped in '
          'CenteredContent. The amber banner and the run controls above it are NOT yet centered - a '
          'deliberate, honest partial fix given the scope of this round, not hidden. Confirmed 2026-12-23: '
          'uses a real Scaffold appBar (not a hand-rolled Container) - inherently pinned by Flutter itself, '
          'the body always scrolls underneath it.',
      hasDescription: 'No subtitle - just "Page Management" in the AppBar title. Lower priority to fix: this '
          'is the diagnostics tool itself, used by the project owner/developer, not by ordinary app users.',
      menuFixed: 'Yes - confirmed 2026-12-23 (real AppBar).'),
  const PageRegistryEntry(name: 'Diagnostics (Our Item Page)', route: '/diagnostics', sourceFile: 'screens/our_item_page.dart',
      navBasics: '** FIXED 2026-12-22 ** (centering audit) - body list now wrapped in CenteredContent. '
          'Confirmed 2026-12-23: uses a real Scaffold appBar (not a hand-rolled Container) - inherently '
          'pinned by Flutter itself.',
      hasDescription: 'Yes, dynamically - the AppBar title is "Diagnostics — {pageName}", naming whichever '
          'page\'s checks are currently loaded.',
      menuFixed: 'Yes - confirmed 2026-12-23 (real AppBar).'),
];
