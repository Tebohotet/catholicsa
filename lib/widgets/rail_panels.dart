import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:efunda_chat/efunda_chat.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../providers/page_help_menu.dart';
import '../providers/page_header.dart' show closeOpenRailQuickSheet;

/// Content shown inside the help/drill-down rail (left) - reads whatever
/// HomeShell last registered via registerPageHelpMenu for the current
/// tab. Shown both in the persistent wide-screen rail and in the phone
/// bottom sheet (RailQuickButtons) - same widget, two different shells
/// around it.
class HelpRailContent extends StatelessWidget {
  const HelpRailContent({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PageHelpMenu?>(
      valueListenable: currentPageHelpMenu,
      builder: (context, menu, _) {
        // 2026-12-25 - was `menu.items.isEmpty`, which is now the wrong
        // question: a page can have a real summary and no items at all
        // (Map/Browse, see page_help_content.dart) and still have plenty
        // worth showing here. See PageHelpMenu.hasContent's own doc
        // comment for why this moved to one shared definition.
        if (menu == null || !menu.hasContent) {
          // Centered, not top-aligned (2026-12-23, project owner's own
          // report, twice now, with a screenshot each time: a big red box
          // drawn around the rest of this rail's own height, "I need it
          // here to use this space"). This one short line was sitting
          // pinned to the top of a rail that otherwise runs the full
          // height of the screen, leaving everything below it looking
          // like dead, unused space rather than a deliberate empty state.
          // Centering it in the space that's actually there reads as "on
          // purpose" instead - the real bigger fix (richer per-page help
          // content so there's less empty state to begin with) was the
          // known, larger follow-up flagged when this rail first shipped,
          // and 2026-12-25's summary field is that fix, for the 6 pages
          // that have one so far - this empty state is still exactly
          // right for everything else, not a regression to chase away.
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                "Nothing to drill into on this page yet.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            // 2026-12-25, project owner's own voice note ("I need help,
            // on that help we have documentation... something the user
            // can read") - the plain-language paragraph itself, read
            // right here with no tap needed. Left out entirely (rather
            // than an empty Padding) when a page hasn't had one written
            // yet, so the items/docs-link list below still sits flush to
            // the top exactly as it did before this field existed.
            //
            // 2025-12-26, project owner's own ask ("centered") - was
            // left-aligned body text in a narrow (280px) column, which
            // read ragged against the centered title bar above it.
            if (menu.summary.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  menu.summary,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, height: 1.4, color: Colors.black87),
                ),
              ),
              if (menu.items.isNotEmpty) const Divider(height: 24) else const SizedBox(height: 8),
            ],
            // 2025-12-26, same round - swapped ListTile (always left-
            // aligns its leading icon/title against the tile's own edge,
            // no built-in way to center that) for a plain centered Row in
            // an InkWell, so every link in this rail - the items below and
            // "About this page" underneath - reads centered, matching the
            // summary paragraph above it.
            ...menu.items.map((item) => InkWell(
                  // 2026-12-28, project owner's own report ("chat settings
                  // screen not hiding when chat settings is selected") -
                  // several of these items (Chat settings, Get help) open
                  // their OWN separate dialog/bottom sheet rather than
                  // navigating to a real page (see page_help_content.dart) -
                  // nothing go_router sees as "a real navigation", so
                  // HomeShell's own path-change auto-close (home_screen.dart's
                  // _lastTrackedPath block) never has a reason to fire, and
                  // this rail's own sheet (phone/narrow screens, see
                  // RailQuickButtons) just sat there, stacked underneath
                  // whatever just opened on top of it. Closing it here first,
                  // for every item uniformly rather than patching each one
                  // that happens to open something of its own, matches
                  // closeOpenRailQuickSheet's whole point (providers/
                  // page_header.dart) - a safe no-op on the permanent
                  // wide-screen rail (nothing ever sets it there) and for an
                  // item that pushes a real page too (home_screen.dart's own
                  // hook finds it already cleared and does nothing).
                  onTap: () {
                    closeOpenRailQuickSheet.value?.call();
                    item.onTap();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(item.icon, size: 18, color: AppColors.stone),
                        const SizedBox(width: 8),
                        Flexible(child: Text(item.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13))),
                      ],
                    ),
                  ),
                )),
            // 2026-12-25, project owner's own ask ("put account on every
            // help screen, for easy access") - was only on Chat's own item
            // list (and, before that, Account's own shortcut list pointed
            // the other way, to Map/Bible) - one shared link here instead,
            // so it shows up on every page's rail without each page's own
            // *HelpItems() function needing to remember to add it. Hidden
            // on Account itself - a link to the page you're already on
            // isn't a shortcut.
            if (menu.pageName != 'Account')
              InkWell(
                onTap: () => context.go('/account'),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.person_outline, size: 18, color: AppColors.stone),
                      SizedBox(width: 8),
                      Flexible(child: Text('My Account', textAlign: TextAlign.center, style: TextStyle(fontSize: 13))),
                    ],
                  ),
                ),
              ),
            const Divider(height: 24),
            InkWell(
              onTap: () => launchUrl(Uri.parse(menu.docsUrl), mode: LaunchMode.externalApplication),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.menu_book_outlined, size: 18, color: AppColors.brass),
                    SizedBox(width: 8),
                    Flexible(child: Text('About this page (docs)', textAlign: TextAlign.center, style: TextStyle(fontSize: 13))),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Content shown inside the chat rail (right) - 2026-12-23 update: the
/// conversation list AND an open conversation both stay right here now,
/// never navigating away to a separate page. Project owner's own ask and
/// chosen option ("Keep chat inline in the rail"): "Chat on the left opens
/// a new chat screen, I want it to be there on the left unless the user
/// clicks full screen" - confirmed from a real screenshot that tapping
/// into chat used to push the full /chat page on TOP of this rail, which
/// stayed open underneath, so the conversation list showed twice at once.
/// Tapping a conversation (or starting a new one) now just swaps this
/// rail's own body from the list to the thread, in place - no push, so
/// nothing is ever shown twice, and there's nothing to leave behind when
/// full screen hides this rail (see HomeShell's fullScreenRailsHiddenForTab).
/// ChatThread (efunda_chat) is a full Scaffold with its own AppBar - that
/// doesn't stop it working embedded in a column instead of a page, so
/// nothing in the package itself needed changing for this; the one
/// trade-off is that AppBar (conversation name + its own mute/block/leave
/// menu) sits right under this rail's own small "back to conversations"
/// row, which is a little busy for 280px but keeps every bit of thread
/// functionality (replies, photos, voice notes, moderation) intact rather
/// than reimplementing any of it. The full /chat page itself (reached from
/// elsewhere, e.g. a chat notification) is untouched - this only changes
/// how the rail on this screen behaves.
class ChatRailContent extends StatefulWidget {
  // 2026-12-25, project owner's own report ("the chat pop up doesn't close
  // when an action is made, like when the chat is open") - the swap-in-
  // place behaviour this whole widget is built around (see the doc comment
  // above) is right for the PERMANENT desktop rail it was built for, but
  // wrong for RailQuickButtons' on-demand bottom sheet (phone/narrow
  // screens): that's a temporary modal, not a rail with a collapsed state
  // to fall back to, so swapping its body in place just traps the person
  // inside a 75%-height sheet over an already-open conversation, with
  // nothing telling them it's done its job. True only from RailQuickButtons
  // (see home_screen.dart's narrow-mode wiring): closes this sheet and
  // hands off to the real full /chat/:id page the moment a conversation is
  // opened or started, instead of swapping this rail's own body.
  final bool closesOnOpen;
  const ChatRailContent({super.key, this.closesOnOpen = false});

  @override
  State<ChatRailContent> createState() => _ChatRailContentState();
}

class _ChatRailContentState extends State<ChatRailContent> {
  String? _openId;

  // Single funnel for both ways a conversation can start here (tapping one
  // in the list, or finding someone new via _RailNewChatSheet) - see
  // [ChatRailContent.closesOnOpen]'s own doc comment for why this can't
  // just always be the same setState as before.
  void _openConversation(String id) {
    if (!mounted) return;
    if (widget.closesOnOpen) {
      // 2026-12-27, project owner's own report ("the app becomes just
      // white after I select a person on mobile" - specifically through
      // this on-screen Chat icon; "the other chat works", confirmed
      // against the full /chat inbox, which never runs this branch at
      // all): this used to pop this sheet's own route and immediately
      // push '/chat/$id' on the very same Navigator - racing the sheet's
      // own reverse (closing) transition against go_router rebuilding
      // that Navigator's page list for the new route, landing on a blank
      // frame on mobile web. Pushing first instead builds the real page
      // in UNDERNEATH this still-open sheet - invisible, since the sheet
      // is opaque - then popping just reveals it with the sheet's own
      // ordinary dismiss animation; nothing left to race. ChatRoutes.thread
      // (not a hand-written '/chat/$id') matches every other call site in
      // this file after 2026-12-25's full-screen buttons added it.
      final navigator = Navigator.of(context);
      final chatContext = navigator.context;
      ChatRoutes.open(chatContext, ChatRoutes.thread(id));
      navigator.pop();
    } else {
      setState(() => _openId = id);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_openId != null) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back to conversations',
                  icon: const Icon(Icons.arrow_back, size: 18, color: AppColors.stone),
                  onPressed: () => setState(() => _openId = null),
                ),
                const Expanded(
                  child: Text('Your conversations', style: TextStyle(fontSize: 11, color: Colors.black54)),
                ),
              ],
            ),
          ),
          // key: forces a clean rebuild of ChatThread (and its own message
          // stream) when switching straight from one open conversation to
          // another, rather than Flutter reusing the same State for a
          // different conversationId.
          //
          // 2026-12-25, project owner's own ask: a full screen button, and in this narrow rail no voice notes
          // or videos - just tell the person. compact: the thread shows "Voice note. Open full screen to play
          // it." instead of a player, drops the record buttons, and says so above the text box. The header's
          // Full screen button opens the real /chat/:id page (no rails there, see HomeShell).
          Expanded(
            child: ChatThread(
              key: ValueKey(_openId),
              conversationId: _openId!,
              compact: true,
              onFullScreen: () => ChatRoutes.open(context, ChatRoutes.thread(_openId!)),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text('Your conversations', style: TextStyle(fontSize: 11, color: Colors.black54)),
              ),
              IconButton(
                tooltip: 'Full screen',
                icon: const Icon(Icons.open_in_full, size: 18, color: AppColors.stone),
                onPressed: () => ChatRoutes.open(context, ChatRoutes.base),
              ),
              IconButton(
                tooltip: 'New message',
                icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.stone),
                onPressed: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => _RailNewChatSheet(onOpened: _openConversation),
                ),
              ),
            ],
          ),
        ),
        // ChatInbox handles its own signed-out/empty states internally -
        // same reasoning ChatHomeScreen's own body already relies on (it
        // renders this unconditionally too, only the header/FAB actions
        // around it are gated on signedIn).
        Expanded(child: ChatInbox(onOpen: (c, id) => _openConversation(id))),
      ],
    );
  }
}

/// A smaller copy of chat_home_screen.dart's own _NewChatSheet (private to
/// that file, so not reusable directly from here) - same "find a person by
/// name, start a plain one-to-one chat" behaviour, just opening the result
/// inline in this rail (via [onOpened]) instead of pushing '/chat/$id'.
class _RailNewChatSheet extends StatefulWidget {
  final void Function(String conversationId) onOpened;
  const _RailNewChatSheet({required this.onOpened});

  @override
  State<_RailNewChatSheet> createState() => _RailNewChatSheetState();
}

class _RailNewChatSheetState extends State<_RailNewChatSheet> {
  final _search = TextEditingController();
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _results = const [];
  bool _loading = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _find(String text) async {
    final q = text.trim();
    if (q.length < 2) {
      setState(() => _results = const []);
      return;
    }
    setState(() => _loading = true);
    try {
      final v = q.toLowerCase();
      final found = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      final snap = await FirebaseFirestore.instance
          .collection('publicProfiles')
          .orderBy('searchName')
          .startAt([v])
          .endAt(['$v\uf8ff'])
          .limit(20)
          .get();
      for (final d in snap.docs) {
        found[d.id] = d;
      }
      final me = FirebaseAuth.instance.currentUser?.uid;
      found.remove(me);
      if (mounted) setState(() => _results = found.values.toList());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _search,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search people by name',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _loading
                      ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))
                      : null,
                  border: const OutlineInputBorder(),
                ),
                onChanged: _find,
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _results.length,
                itemBuilder: (context, i) {
                  final d = _results[i];
                  final name = (d.data()['displayName'] as String?)?.trim();
                  return ListTile(
                    leading: CircleAvatar(child: Text((name?.isNotEmpty ?? false) ? name![0].toUpperCase() : '?')),
                    title: Text(name?.isNotEmpty == true ? name! : 'Someone'),
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      await ChatButton.start(navigator.context, to: d.id, onOpen: (c, id) => widget.onOpened(id));
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
