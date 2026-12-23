import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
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

/// Content shown inside the chat-shortcut rail (right). Deliberately a
/// simple shortcut for this first version, not a full embedded inbox -
/// the real chat screens (efunda_chat's ChatHomeScreen/ChatThread) are
/// built as whole pages with their own header, not as something meant to
/// be dropped into a narrow side panel, and reaching into that package to
/// expose a smaller reusable piece is its own follow-up, not this one.
/// "Open Chat" pushes the same real /chat route every other chat icon in
/// the app already uses.
class ChatRailContent extends StatelessWidget {
  const ChatRailContent({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            "Message someone without leaving this page.",
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
            onPressed: () => context.push('/chat'),
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: const Text('Open Chat'),
          ),
        ],
      ),
    );
  }
}
