import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:efunda_chat/efunda_chat.dart';
import '../theme/app_theme.dart';
import '../providers/page_help_menu.dart';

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
        if (menu == null || menu.items.isEmpty) {
          // Centered, not top-aligned (2026-12-23, project owner's own
          // report, twice now, with a screenshot each time: a big red box
          // drawn around the rest of this rail's own height, "I need it
          // here to use this space"). This one short line was sitting
          // pinned to the top of a rail that otherwise runs the full
          // height of the screen, leaving everything below it looking
          // like dead, unused space rather than a deliberate empty state.
          // Centering it in the space that's actually there reads as "on
          // purpose" instead - the real bigger fix (richer per-page help
          // content so there's less empty state to begin with) is still
          // the known, larger follow-up flagged when this rail first
          // shipped, not something this quick pass claims to solve.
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
            ...menu.items.map((item) => ListTile(
                  dense: true,
                  leading: Icon(item.icon, size: 18, color: AppColors.stone),
                  title: Text(item.label, style: const TextStyle(fontSize: 13)),
                  onTap: item.onTap,
                )),
            const Divider(height: 24),
            ListTile(
              dense: true,
              leading: const Icon(Icons.menu_book_outlined, size: 18, color: AppColors.brass),
              title: const Text('About this page (docs)', style: TextStyle(fontSize: 13)),
              onTap: () => launchUrl(Uri.parse(menu.docsUrl), mode: LaunchMode.externalApplication),
            ),
          ],
        );
      },
    );
  }
}

/// Content shown inside the chat rail (right) - 2026-12-23 update: a real
/// embedded conversation list now, not just a shortcut button. Turns out
/// this file's own earlier doc comment ("reaching into that package to
/// expose a smaller reusable piece is its own follow-up") had already
/// been done by efunda_chat itself - ChatHomeScreen (chat_home_screen.dart)
/// doesn't build its own inbox list at all, it just drops in efunda_chat's
/// own `ChatInbox` widget (same `onOpen` callback used here). So this rail
/// uses exactly that, the same real widget the full Chat page does - not
/// a copy of it - same "the real shared thing, not a lookalike" reasoning
/// as swapping Browse's own header for AppPageHeader earlier today.
/// "New message" still opens the full /chat page - that's where the
/// person-search sheet to start a new conversation lives
/// (chat_home_screen.dart's own _NewChatSheet, private to that file), and
/// a full page is a better place for a text-search field than a 280px
/// rail; bringing that search into the rail too is a smaller possible
/// follow-up, not done here.
class ChatRailContent extends StatelessWidget {
  const ChatRailContent({super.key});

  @override
  Widget build(BuildContext context) {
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
                tooltip: 'New message',
                icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.stone),
                onPressed: () => context.push('/chat'),
              ),
            ],
          ),
        ),
        // ChatInbox handles its own signed-out/empty states internally -
        // same reasoning ChatHomeScreen's own body already relies on (it
        // renders this unconditionally too, only the header/FAB actions
        // around it are gated on signedIn).
        Expanded(child: ChatInbox(onOpen: (c, id) => c.push('/chat/$id'))),
      ],
    );
  }
}
