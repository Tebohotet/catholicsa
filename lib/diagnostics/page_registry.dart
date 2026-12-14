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
  const PageRegistryEntry({required this.name, this.route, required this.sourceFile, this.diagnostics});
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

// --- The catalog --------------------------------------------------------
// Routes taken directly from app.dart's own GoRouter config - the only
// source of truth for what actually has a real URL today. Everything
// else listed here is a real screen (confirmed present in lib/screens/
// 2026-12-14) reached only by Navigator.push, so `route` is left null
// rather than guessed at.
final List<PageRegistryEntry> appPages = [
  const PageRegistryEntry(name: 'About Us (landing)', route: '/', sourceFile: 'screens/landing_screen.dart'),
  const PageRegistryEntry(name: 'Onboarding', sourceFile: 'screens/onboarding_screen.dart'),
  const PageRegistryEntry(name: 'Map', route: '/map', sourceFile: 'screens/map_screen.dart', diagnostics: mapDiagnostics),
  const PageRegistryEntry(name: 'Browse', route: '/browse', sourceFile: 'screens/browse_screen.dart', diagnostics: browseDiagnostics),
  const PageRegistryEntry(name: 'Readings', route: '/readings', sourceFile: 'screens/readings_screen.dart', diagnostics: readingsDiagnostics),
  const PageRegistryEntry(name: 'Hymns', route: '/hymns', sourceFile: 'screens/hymns_screen.dart', diagnostics: hymnsDiagnostics),
  const PageRegistryEntry(name: 'Hymn PDF viewer', route: '/hymns/pdf', sourceFile: 'screens/pdf_viewer_screen.dart'),
  const PageRegistryEntry(name: 'Church detail', route: '/church/:parishId/:churchId', sourceFile: 'screens/church_detail_screen.dart'),
  const PageRegistryEntry(name: 'Parish detail', route: '/:parishSlug', sourceFile: 'screens/parish_detail_screen.dart'),
  const PageRegistryEntry(name: 'Admin Panel', route: '/admin/:parishId', sourceFile: 'screens/admin_panel_screen.dart'),
  const PageRegistryEntry(name: 'Bible', route: '/bible', sourceFile: 'screens/bible_screen.dart', diagnostics: bibleDiagnostics),
  const PageRegistryEntry(name: 'Account / Sign in', route: '/account', sourceFile: 'screens/account_screen.dart', diagnostics: accountDiagnostics),
  const PageRegistryEntry(name: 'Messages inbox', route: '/messages', sourceFile: 'screens/messaging/messages_inbox_screen.dart'),
  const PageRegistryEntry(name: 'Chat thread', sourceFile: 'screens/messaging/chat_screen.dart'),
  const PageRegistryEntry(name: 'Province detail', route: '/province/:provinceId', sourceFile: 'screens/province_detail_screen.dart'),
  const PageRegistryEntry(name: 'Diocese detail', route: '/diocese/:dioceseId', sourceFile: 'screens/diocese_detail_screen.dart'),
  const PageRegistryEntry(name: 'Association detail', sourceFile: 'screens/association_detail_screen.dart'),
  const PageRegistryEntry(name: 'Course list', sourceFile: 'screens/course_list_screen.dart'),
  const PageRegistryEntry(name: 'Course detail', sourceFile: 'screens/course_detail_screen.dart'),
  const PageRegistryEntry(name: 'Lesson editor', sourceFile: 'screens/lesson_editor_screen.dart'),
  const PageRegistryEntry(name: 'Know Your Stuff', route: '/know-your-stuff', sourceFile: 'screens/know_your_stuff_screen.dart', diagnostics: knowYourStuffDiagnostics),
  const PageRegistryEntry(name: 'Quiz', sourceFile: 'screens/quiz_screen.dart'),
  const PageRegistryEntry(name: 'Events', route: '/events', sourceFile: 'screens/events_screen.dart', diagnostics: eventsDiagnostics),
  const PageRegistryEntry(name: 'Search', route: '/search', sourceFile: 'screens/search_screen.dart'),
  const PageRegistryEntry(name: 'Settings', route: '/settings', sourceFile: 'screens/settings_screen.dart'),
  const PageRegistryEntry(name: 'Priest profile', sourceFile: 'screens/priest_profile_screen.dart'),
  const PageRegistryEntry(name: 'User profile (public)', sourceFile: 'screens/user_profile_screen.dart'),
  const PageRegistryEntry(name: 'My Bible Bookmarks', route: '/my-bible-bookmarks', sourceFile: 'screens/my_bible_bookmarks_screen.dart', diagnostics: myBibleBookmarksDiagnostics),
  const PageRegistryEntry(name: 'My Bible Notes', route: '/my-bible-notes', sourceFile: 'screens/my_bible_notes_screen.dart', diagnostics: myBibleNotesDiagnostics),
  const PageRegistryEntry(name: 'My Donations', route: '/my-donations', sourceFile: 'screens/my_donations_screen.dart', diagnostics: myDonationsDiagnostics),
  const PageRegistryEntry(name: 'My Listings', route: '/my-listings', sourceFile: 'screens/my_listings_screen.dart'),
  const PageRegistryEntry(name: 'My Orders', route: '/my-orders', sourceFile: 'screens/my_orders_screen.dart', diagnostics: myOrdersDiagnostics),
  const PageRegistryEntry(name: 'My Sales', route: '/my-sales', sourceFile: 'screens/my_sales_screen.dart', diagnostics: mySalesDiagnostics),
  const PageRegistryEntry(name: 'Shop', route: '/shop', sourceFile: 'screens/shop_screen.dart', diagnostics: shopDiagnostics),
  const PageRegistryEntry(name: 'Product detail', sourceFile: 'screens/product_detail_screen.dart'),
  const PageRegistryEntry(name: 'Payment gateway settings', sourceFile: 'screens/payment_gateway_settings_screen.dart'),
  const PageRegistryEntry(name: 'Privacy policy', route: '/privacy-policy', sourceFile: 'screens/privacy_policy_screen.dart'),
  const PageRegistryEntry(name: 'Server-driven page', sourceFile: 'screens/server_driven_page_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin hub', route: '/super-admin', sourceFile: 'screens/super_admin_hub_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: parishes', route: '/super-admin/parishes', sourceFile: 'screens/super_admin_parishes_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: directory', route: '/super-admin/directory', sourceFile: 'screens/super_admin_directory_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: users', route: '/super-admin/users', sourceFile: 'screens/super_admin_users_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: store', route: '/super-admin/store', sourceFile: 'screens/super_admin_store_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: system', route: '/super-admin/system', sourceFile: 'screens/super_admin_system_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: designer', route: '/super-admin/designer', sourceFile: 'screens/super_admin_designer_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: development', route: '/super-admin/development', sourceFile: 'screens/super_admin_development_screen.dart'),
  const PageRegistryEntry(name: 'Super Admin: full panel', route: '/super-admin/roles', sourceFile: 'screens/super_admin_panel_screen.dart'),
  const PageRegistryEntry(name: 'Page Management (this screen)', sourceFile: 'screens/page_management_screen.dart'),
  const PageRegistryEntry(name: 'Diagnostics (Our Item Page)', sourceFile: 'screens/our_item_page.dart'),
];
