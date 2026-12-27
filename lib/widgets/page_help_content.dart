import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:efunda_chat/efunda_chat.dart';
import '../providers/page_help_menu.dart';

/// What the help/drill-down rail shows for each of the 4 bottom-nav tabs
/// - called from HomeShell's _syncHelpMenuForTab (home_screen.dart), same
/// place/pattern as readingsDiagnostics()/hymnsDiagnostics() in
/// diagnostics/page_registry.dart.
///
/// 2026-12-23 update - the project owner's own original ask was "1st
/// readings, second readings..." as real jump-to-section links, not just
/// navigation elsewhere; this now does that for Readings, via the four
/// optional jumpTo* callbacks below. They're optional (defaulting to
/// "leave this item out entirely") because this function is called from
/// TWO places that know different amounts: HomeShell's own
/// _syncHelpMenuForTab (home_screen.dart) calls it bare, on a tab switch,
/// before Readings' own data for that day has loaded - so it still shows
/// just the three navigation items below, exactly as before. Once
/// ReadingsScreen's own _load() finishes loading that day's readings (see
/// readings_screen.dart's _load()), it calls this function AGAIN, now
/// passing real scroll callbacks only for whichever sections that day
/// actually has (a weekday with no Second Reading simply doesn't get that
/// item) - overwriting the plain version with the richer one, same
/// "register once early, enrich once real data is in" pattern this file
/// already uses for the cold-start/tab-change double registration.
List<HelpMenuItem> readingsHelpItems(
  BuildContext context, {
  VoidCallback? jumpToFirstReading,
  VoidCallback? jumpToPsalm,
  VoidCallback? jumpToSecondReading,
  VoidCallback? jumpToGospel,
}) =>
    [
      if (jumpToFirstReading != null) HelpMenuItem(label: 'First Reading', icon: Icons.looks_one_outlined, onTap: jumpToFirstReading),
      if (jumpToPsalm != null) HelpMenuItem(label: 'Responsorial Psalm', icon: Icons.music_note_outlined, onTap: jumpToPsalm),
      if (jumpToSecondReading != null) HelpMenuItem(label: 'Second Reading', icon: Icons.looks_two_outlined, onTap: jumpToSecondReading),
      if (jumpToGospel != null) HelpMenuItem(label: 'Gospel', icon: Icons.auto_stories_outlined, onTap: jumpToGospel),
      HelpMenuItem(label: 'Know Your Stuff', icon: Icons.quiz_outlined, onTap: () => context.push('/know-your-stuff')),
      HelpMenuItem(label: 'Browse the Bible', icon: Icons.menu_book_outlined, onTap: () => context.push('/bible')),
      HelpMenuItem(label: 'View Hymns', icon: Icons.library_music_outlined, onTap: () => context.go('/hymns')),
    ];

/// Hymns itself is still the thinner, navigation-only version - the
/// project owner's other original ask here was "hymns per season", but
/// hymns don't actually have a maintained season/category field to browse
/// by yet (the one field that exists, categoryLabel, is only ever set to
/// the literal text "Manually Added" for anything entered through today's
/// admin screen - see hymns_admin_section.dart - so there's no clean,
/// trustworthy grouping to build a menu on top of without adding real
/// category editing to that admin screen first). Flagged to the project
/// owner rather than built on top of data that would mostly just say
/// "Manually Added".
List<HelpMenuItem> hymnsHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'View Readings', icon: Icons.today_outlined, onTap: () => context.go('/readings')),
    ];

/// 2026-12-25, part of the "help on every page but Map" round - Account's
/// own screen already has direct buttons for My Bible Notes/Chats/Hymns/
/// Settings (see account_screen.dart's _SignedInView), so repeating those
/// here would just be noise. Map and the Bible aren't one tap away from
/// Account though, so those are the two genuinely useful shortcuts left to
/// offer in the rail.
List<HelpMenuItem> accountHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'Find a Church', icon: Icons.map_outlined, onTap: () => context.go('/map')),
      HelpMenuItem(label: 'Browse the Bible', icon: Icons.menu_book_outlined, onTap: () => context.push('/bible')),
    ];

/// 2026-12-25, same round - Chat's own header already has its own "Get
/// help" icon (opens a real support request, see chat_home_screen.dart).
///
/// 2026-12-25 (second follow-up, same day) - the project owner pointed at
/// Chat's own header row ("Chat page should show, get help, helpdesk,
/// Reports and chat settings... on the left, under help than talk about
/// the bible and readings") - those 4 actions already exist as icons in
/// ChatHomeScreen's own AppPageHeader (get-help/support request, the
/// /chat/helpdesk and /chat/reports inboxes, and the chat-settings bottom
/// sheet), gated there the same way the header gates them: "Get help" and
/// "Chat settings" for anyone signed in, "Helpdesk" only for someone
/// supportMe() says is an agent, "Reports" only for someone amStaff()
/// says is staff. [isAgent]/[isStaff] let the caller (chat_home_screen.dart)
/// pass in whatever it already resolved for its own header icons, rather
/// than this function running its own duplicate server round-trip; see
/// that file's own FutureBuilder around its PageHelpMenuRegistrar for how
/// those get resolved. [signedIn] hides all 4 at once when nobody's signed
/// in.
///
/// 2026-12-25 (third follow-up, same day) - "Please remove Find a Church/
/// Browse all churches/View Readings/View Hymns on chat, put account on
/// every help screen, for easy access": those 4 plain navigation links
/// (added in the very first version of this function, above) are gone
/// now - Chat's own rail is just the 4 role-aware actions that are
/// actually specific to Chat. The "My Account" link they used to sit
/// beside moved out of here entirely: HelpRailContent (rail_panels.dart)
/// now appends it itself, on every page's rail, rather than this one
/// screen's own item list carrying it.
List<HelpMenuItem> chatHelpItems(
  BuildContext context, {
  bool signedIn = true,
  bool isAgent = false,
  bool isStaff = false,
}) =>
    [
      if (signedIn)
        HelpMenuItem(
          label: 'Get help',
          icon: Icons.help_outline,
          onTap: () async {
            final id = await openSupportRequest(context);
            if (id != null && context.mounted) context.push('/chat/$id');
          },
        ),
      if (signedIn && isAgent)
        HelpMenuItem(label: 'Helpdesk', icon: Icons.support_agent, onTap: () => context.push('/chat/helpdesk')),
      if (signedIn && isStaff)
        HelpMenuItem(label: 'Reports', icon: Icons.flag_outlined, onTap: () => context.push('/chat/reports')),
      if (signedIn)
        HelpMenuItem(
          label: 'Chat settings',
          icon: Icons.tune,
          onTap: () => showModalBottomSheet(
            context: context,
            builder: (_) => const SafeArea(child: ChatSettingsSection()),
          ),
        ),
    ];

/// 2026-12-26, project owner's own report ("Get help, help is missing...
/// Helpdesk is fine, just help is missing, Reports also") - the chat pages
/// under /chat (Get help, Helpdesk, Reports, Legal) had no rail content of
/// their own, so the rail kept "Nothing to drill into". One short list for
/// all of them: back to the conversations, and Saved replies on Helpdesk.
List<HelpMenuItem> chatSubPageHelpItems(BuildContext context, {bool savedReplies = false}) => [
      HelpMenuItem(label: 'My conversations', icon: Icons.chat_bubble_outline, onTap: () => context.go('/chat')),
      if (savedReplies)
        HelpMenuItem(label: 'Saved replies', icon: Icons.quickreply_outlined, onTap: () => context.push('/chat/helpdesk/replies')),
      HelpMenuItem(
        label: 'Chat settings',
        icon: Icons.tune,
        onTap: () => showModalBottomSheet(
          context: context,
          builder: (_) => const SafeArea(child: ChatSettingsSection()),
        ),
      ),
    ];

/// 2026-12-25, "every page should have real documentation on the side"
/// round (project owner's own voice note) - Map used to be the one
/// deliberate exception ("help on every page but Map"), but the project
/// owner's own follow-up walked that back: this is meant to be ONE
/// consistent structure, with no page left out, reused as the template
/// for future apps too. Kept thin (a single cross-link) since Map's own
/// floating chrome already offers "Use my location"/"Show map"/"Can I
/// make it?" directly - repeating those here would be noise, same
/// reasoning as accountHelpItems above.
List<HelpMenuItem> mapHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'Browse all churches', icon: Icons.explore_outlined, onTap: () => context.go('/browse')),
    ];

/// Same round. Browse has no direct link back to Map today - the mirror
/// of mapHelpItems' own "Browse all churches" item above.
List<HelpMenuItem> browseHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'Find a Church', icon: Icons.map_outlined, onTap: () => context.go('/map')),
    ];

/// 2026-12-25, same round - a short, plain-language paragraph for each of
/// the 6 screens this first pass covers, shown inline in the Help rail
/// itself (HelpRailContent, rail_panels.dart) above that page's own items
/// and its docs link. Deliberately NOT the developer-site prose (that's
/// written for contributors - permissions, Firestore fields, crash-guards)
/// - these are distilled from it, but rewritten for someone using the app
/// who isn't technical and, per the project owner's own words, "likes to
/// read." Keep these in sync with the matching docs-site article's own
/// wording (docs.catholicsa.co.za/features/...) if either one changes -
/// they're meant to agree, not just both happen to be true.
const mapHelpSummary =
    'This map shows real churches near you, using whichever address or '
    'GPS point that church\'s own parish office entered. Tap "Use my '
    'location" to see how far each one is, tap a pin or a card for its '
    'next service and directions, or hide the map for the same list as '
    'plain text.';
const browseHelpSummary =
    'Browse is the full directory - tap down through Province, then '
    'Diocese, then Parish, then Church, like folders inside folders. '
    'Anyone can look around; only that parish\'s own admins (or a Super '
    'Admin) can change what you see here.';
const readingsHelpSummary =
    'Today\'s Mass readings - the same for the whole country, not just '
    'your own parish. Use the arrows or the calendar icon to look at a '
    'different day. A few older Old Testament books leave out the quick '
    'preview on purpose (see "Why a few verse numbers are left out" in '
    'the full article) rather than risk showing the wrong line.';
const hymnsHelpSummary =
    'A searchable hymn book - over 200 Catholic hymns with real sheet '
    'music, and audio or lyrics where we have them. This is separate '
    'from a church\'s own numbered Song Book, which is that one parish\'s '
    'own list, not a national one.';
const chatHelpSummary =
    'Your conversations - with other people on the app, and with your '
    'own parish office. Tap the help icon any time to send your parish '
    'office a support request directly. Chat is for messages, photos, '
    'voice notes, videos and documents; voice and video calls are not '
    'available yet.';
const chatThreadHelpSummary =
    'Write a message, or tap + to add a photo, video or document, and the '
    'microphone for a voice note (up to 5 minutes). Videos can be up to '
    '90 seconds. Long-press a message (right-click on a computer) to reply, '
    'copy it or report it. The menu at the top mutes notifications, blocks '
    'someone, shows a group\'s members, or deletes the chat from your list '
    'only - the others keep it.\n\n'
    'Messages you write without internet wait on your phone and send when '
    'you are back online. Where you sent a message from is sealed on our '
    'server and never shown to the person you chat with.\n\n'
    'Not possible yet: voice or video calls, editing or unsending a '
    'message, and forwarding. On Windows, videos can be saved but not '
    'played in the app.';
const savedRepliesHelpSummary =
    'Answers your team gives often. Save one here, then put it in a '
    'support chat with one tap from the button beside the text box.';
const getHelpHelpSummary =
    'Ask for help with anything in the app. Pick what it is about and say '
    'what happened: your parish office sees it first and passes it on to '
    'CatholicSA support if needed. The answers come back to you as a chat.';
const helpdeskHelpSummary =
    'Support requests sent to the teams you are on. Mine is what you are '
    'looking after, My teams is everything for your teams. Open a request '
    'to answer it in chat, assign it, mark it solved or pass it up.';
const reportsHelpSummary =
    'Messages people reported, with the messages around them so you can '
    'see what happened. Hide a message, mute or remove someone, or close '
    'the chat, then close the report.';
const legalHelpSummary =
    'Lawful requests, legal holds and the audit trail. A location is only '
    'released when two different people approve the same request, and '
    'every step is written to the audit trail.';
const accountHelpSummary =
    'Your own home base - sign in, see your profile and progress, manage '
    'your favourite churches, and jump to Chat, Hymns, or (if you help '
    'run a parish) your Admin Panel.';

/// Where each summary above links through to for the fuller read - a
/// real, matching docs-site article, not the developer-site's technical
/// one (see this file's own note above). Written once here rather than
/// inline at every registerPageHelpMenu/PageHelpMenuRegistrar call site,
/// since the whole point is that the code and the published article stay
/// easy to keep in step.
const mapHelpDocsUrl = 'https://docs.catholicsa.co.za/features/map';
const browseHelpDocsUrl = 'https://docs.catholicsa.co.za/features/browse';
const readingsHelpDocsUrl = 'https://docs.catholicsa.co.za/features/readings';
const hymnsHelpDocsUrl = 'https://docs.catholicsa.co.za/features/hymns';
const chatHelpDocsUrl = 'https://docs.catholicsa.co.za/features/chat';
const accountHelpDocsUrl = 'https://docs.catholicsa.co.za/features/account';
// 2026-12-27, project owner's own report: "docs are not linked to eFundaHR" -
// true, there was no article at all until now. See hr_widgets.dart for the
// real "Who pays?"/"Is this person paid?" flow this documents.
const efundaHRHelpDocsUrl = 'https://docs.catholicsa.co.za/features/efundahr';

/// 2026-12-25, continuing the same round onto the Browse hierarchy's own
/// detail pages (Country/Province/Diocese/Parish/Church) and About - all
/// six point their docsUrl at the SAME already-written /features/browse
/// article (it already covers who-can-edit-what at every one of these
/// levels in plain language) rather than duplicating that content five
/// more times; each still gets its OWN short summary here, specific to
/// what that particular screen actually shows. No items lists for most
/// of these - the screens themselves already carry breadcrumbs/search/
/// "Edit this X" affordances, so a repeated nav shortcut here would just
/// be noise, same reasoning as hymnsHelpItems' own doc comment.
const countryHelpSummary =
    'Every province in this country, in one list. Tap one to see its '
    'dioceses, then parishes, then churches.';
const provinceHelpSummary =
    'This province\'s own dioceses are listed below. Only a Super Admin '
    'can rename this province, add a photo, or manage its shared Prayers '
    '& Notices.';
const dioceseHelpSummary =
    'This diocese\'s own parishes are listed below, along with its '
    'bishop and cathedral details where entered. Only a Super Admin can '
    'edit a diocese.';
const parishHelpSummary =
    'This parish\'s own churches, Mass times, and other details live '
    'below. Its own registered admins (priest, deacon, or secretary) can '
    'edit most of it; a few things - finances, bank details - need the '
    'priest specifically.';
const churchHelpSummary =
    'This church\'s own details - address, Mass times, photos, notices - '
    'live below. Its parish\'s own admins (or a Super Admin) keep it up '
    'to date; use the report option on this page if something looks '
    'wrong.';
const aboutHelpSummary =
    'What this app is for, in the project\'s own words - where it '
    'started and what it covers today.';

const hierarchyHelpDocsUrl = 'https://docs.catholicsa.co.za/features/browse';
const aboutHelpDocsUrl = 'https://docs.catholicsa.co.za/getting-started/about';

/// 2026-12-25, continuing the same round onto the personal/account-
/// adjacent screens (Settings, Bible, Events, Know Your Stuff, Search,
/// Shop, Privacy Policy, and the "My X" personal-data screens). Same
/// reasoning as the hierarchy screens above: no items lists on most of
/// these (they already have their own real controls/search boxes on
/// screen, so a repeated shortcut here would be noise) and new docs-site
/// articles only where there wasn't already a close match - several of
/// these deliberately reuse an existing article rather than publish a
/// near-duplicate (My Donations is the one exception with no close match
/// at all yet, so it falls back to [defaultDocsUrl] for now).
const settingsHelpSummary =
    'Language, notifications, text size, and other personal preferences - '
    'these only affect how the app looks and talks to you, never what '
    'anyone else sees.';
const bibleHelpSummary =
    'The full Douay-Rheims Bible - pick a book and chapter, or open '
    'straight to a verse from a reading. Bookmark a chapter or '
    'highlight/annotate a verse to find it again later from My Bible '
    'Bookmarks or My Bible Notes.';
const eventsHelpSummary =
    'Upcoming events from every parish and diocese, nearest first. Tap '
    'one to RSVP and see which church it\'s at.';
const knowYourStuffHelpSummary =
    'Short, bite-sized lessons on the faith - prayers worth knowing by '
    'heart, what things in a church mean, and how to carry yourself at '
    'Mass - each with a quick quiz at the end.';
const searchHelpSummary =
    'One search box across churches, courses, and the marketplace. '
    'Narrow it to a single parish first if you only want results from '
    'there.';
const shopHelpSummary =
    'Items for sale across every parish nationwide, not just one '
    'church\'s own page. Use Search to narrow it down to what you\'re '
    'after.';
const privacyPolicyHelpSummary =
    'What this app collects, why, and who can see it, in the full legal '
    'wording. See the plain-language version linked below for the short '
    'answer.';
const myBibleBookmarksHelpSummary =
    'Chapters you\'ve bookmarked while reading, so you can jump straight '
    'back in without finding your place again.';
const myBibleNotesHelpSummary =
    'Verses you\'ve highlighted or added your own note to, kept together '
    'here so you can find your own thinking on a verse again later.';
const myDonationsHelpSummary =
    'Every donation you\'ve made through the app, and its current '
    'status - proof submitted, approved, or if something needs fixing, '
    'why.';
const myListingsHelpSummary =
    'Items you\'re selling in the marketplace - edit the price or '
    'description, or take a listing down, any time.';
const myOrdersHelpSummary =
    'Things you\'ve bought in the marketplace, with pickup/delivery '
    'status and a refund request option where the seller allows it.';
const mySalesHelpSummary =
    'Marketplace items you\'ve sold and need to fulfil - mark an order '
    'dispatched or delivered, and message the buyer if something comes '
    'up.';
const priestProfileHelpSummary =
    'A priest\'s public profile for this parish - their background, and '
    '(later) a way to message them directly.';
const userProfileHelpSummary =
    'Another member\'s public profile - their check-in streak and which '
    'parishes they help admin, where they\'ve chosen to share it.';

const settingsHelpDocsUrl = 'https://docs.catholicsa.co.za/account/settings';
const bibleHelpDocsUrl = 'https://docs.catholicsa.co.za/features/bible';
const eventsHelpDocsUrl = 'https://docs.catholicsa.co.za/features/events';
const knowYourStuffHelpDocsUrl = 'https://docs.catholicsa.co.za/features/know-your-stuff';
const searchHelpDocsUrl = 'https://docs.catholicsa.co.za/features/search';
const shopHelpDocsUrl = 'https://docs.catholicsa.co.za/features/shop';
const privacyPolicyHelpDocsUrl = 'https://docs.catholicsa.co.za/account/privacy';
const profilesHelpDocsUrl = 'https://docs.catholicsa.co.za/features/profiles';
