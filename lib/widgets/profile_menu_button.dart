import 'package:efunda_chat/efunda_chat.dart' show ChatUnreadBadge;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Shared with home_screen.dart's _onTap, which pops any route carrying
/// one of these two names off a tab's own Navigator the instant the
/// bottom nav switches away from it - see that file for the full bug
/// this fixes.
const accountRouteName = '/account';
const messagesRouteName = '/messages';

/// The small "My Profile / Messages / Log out" menu that replaced the old
/// Account tab (see home_screen.dart). Pulled out to its own file - not
/// left as a private class inside home_screen.dart - so it can also be
/// embedded directly inside ReadingsScreen's own header (see that
/// screen's build method): home_screen.dart importing readings_screen.dart
/// (one of its _tabRoots) while readings_screen.dart also imported
/// _ProfileMenuButton back from home_screen.dart would be a circular
/// import between the two screens; a shared widget file has no such cycle.
///
/// [embedded]: false (the default) renders the original floating version -
/// a solid paper-coloured circle with elevation, meant to sit on its own
/// on top of a page's content (used by home_screen.dart's floating
/// overlay). true renders a plain white icon with no circle/elevation,
/// to sit naturally among a dark header's own icon buttons instead -
/// used by ReadingsScreen, which has its own pencil/music/book icons in
/// that same header and would otherwise have this floating on top of
/// them (the exact overlap bug this embedded mode fixes).
class ProfileMenuButton extends StatelessWidget {
  final bool embedded;
  // Which tab's Navigator Account/Messages should push onto - passed in
  // by HomeScreen's floating overlay (see home_screen.dart) as whichever
  // tab's own key is current, since the floating button itself sits in
  // a Stack *beside* the tab Navigators, not nested inside any one of
  // them, so plain Navigator.of(context) from there would miss all four
  // and climb straight past the bottom nav bar. Left null for the
  // embedded case (ReadingsScreen) - that usage already sits *inside*
  // its own tab's Navigator, so the plain Navigator.of(context) fallback
  // below already finds the right one with no key needed.
  //
  // Previously this always used rootNavigator: true, which opened Account/
  // Messages as a full page over the whole bottom-nav shell - the project
  // owner's own bug report: "On every page I need the bottom nav... Right
  // now when I am at log in or account there is no way to go back." Both
  // halves of that report are fixed together: pushing onto a tab's own
  // Navigator (instead of root) keeps the bottom bar on screen the same
  // way any other pushed page in that tab already does, and AccountScreen
  // itself now has a real back arrow (see account_screen.dart) rather
  // than relying on one this rootNavigator push never had anyway.
  final GlobalKey<NavigatorState>? navigatorKey;
  const ProfileMenuButton({super.key, this.embedded = false, this.navigatorKey});

  Future<void> _signOut(BuildContext context) async {
    try {
      await AuthService().signOut();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign out failed: $e')));
      }
    }
  }

  // 2026-12-20, project owner's own ask (item 2 of the big list): the URL
  // never used to change when tapping Account/Messages from this menu -
  // this was still a raw Navigator.push from before the persistent-shell
  // rebuild (see home_screen.dart/app.dart), left over from when Account/
  // Messages were pushed onto one tab's own private Navigator (hence the
  // navigatorKey param above, and the accountRouteName/messagesRouteName
  // constants - both now unused by this method, kept only because
  // messages_inbox_screen.dart still references accountRouteName for its
  // own unrelated push). Now a real go_router navigation, same as every
  // other menu/icon in the app: updates the address bar, and keeps the
  // persistent bottom nav bar underneath exactly like any other page.
  void _onSelected(BuildContext context, String value) {
    switch (value) {
      // 'signin' leads to the same place as 'profile' - AccountScreen
      // already shows its own "Sign in to CatholicSA" form the moment
      // there's no current user (confirmed by reading that screen - this
      // menu never needed a separate sign-in destination of its own).
      case 'profile':
      case 'signin':
        context.push('/account');
        break;
      case 'messages':
        context.push('/messages');
        break;
      case 'chat':
        context.push('/chat');
        break;
      case 'logout':
        _signOut(context);
        break;
      case 'about':
        context.push('/about');
        break;
    }
  }

  // Real, confirmed bug from the project owner's own screenshot,
  // 2026-12-14: this menu said "Log out" even for a visitor who was
  // genuinely signed out already - confirmed by reading this file, there
  // was never a check of AuthService().currentUser anywhere in it, just
  // one fixed `static const _items` list shown to everyone regardless of
  // sign-in state. Tapping "Log out" while already signed out is harmless
  // (AuthService().signOut() on no one just does nothing useful), but
  // showing it at all is confusing and wrong. Fixed: the menu now reads
  // the real sign-in state each time it opens and swaps that one item for
  // "Sign in" when there's no current user.
  //
  // 2026-12-20, project owner's own ask ("remove my profile and Messages
  // when the app is not signed in... there is no one to message, the user
  // need to sign in first") - went further: signed out, "My Profile" and
  // "Messages" are gone entirely, not just left pointing at a sign-in
  // form. Only "Sign in" shows. Signed in, nothing changes - all three
  // show as before.
  // 'About Us' added here 2026-12-20, project owner's own ask (item 2):
  // "I am thinking of moving about us to the menu" - it used to be the
  // app's own landing page (see app.dart's old "/" route); now it's a
  // real page at /about with no button pointing at it anywhere, which is
  // just as broken as not having the page at all. Shown regardless of
  // sign-in state (unlike Profile/Messages) - it's informational, not
  // account-specific, same as Settings/Privacy Policy would be.
  // 'Chat' (2026-12-21): the new shared chat (efunda_chat), beside the old Messages until it is tested,
  // with the unread count on its icon.
  static List<PopupMenuEntry<String>> _items(bool signedIn) => signedIn
      ? const [
          PopupMenuItem(value: 'profile', child: ListTile(leading: Icon(Icons.person_outline), title: Text('My Profile'), contentPadding: EdgeInsets.zero)),
          // 'Messages' removed 2026-12-22 (CHAT.md section 3, "Replace the
          // old Messages with Chat") - 'chat' below is the one entry point
          // now. messages_inbox_screen.dart/chat_screen.dart are not
          // deleted, just no longer linked to from here - see CHAT.md.
          PopupMenuItem(value: 'chat', child: ListTile(leading: ChatUnreadBadge(child: Icon(Icons.forum_outlined)), title: Text('Chat'), contentPadding: EdgeInsets.zero)),
          PopupMenuItem(value: 'about', child: ListTile(leading: Icon(Icons.info_outline), title: Text('About Us'), contentPadding: EdgeInsets.zero)),
          PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout, color: Colors.redAccent), title: Text('Log out', style: TextStyle(color: Colors.redAccent)), contentPadding: EdgeInsets.zero)),
        ]
      : const [
          PopupMenuItem(value: 'signin', child: ListTile(leading: Icon(Icons.login, color: AppColors.brass), title: Text('Sign in', style: TextStyle(color: AppColors.brass)), contentPadding: EdgeInsets.zero)),
          PopupMenuItem(value: 'about', child: ListTile(leading: Icon(Icons.info_outline), title: Text('About Us'), contentPadding: EdgeInsets.zero)),
        ];

  @override
  Widget build(BuildContext context) {
    final signedIn = AuthService().currentUser != null;
    if (embedded) {
      return PopupMenuButton<String>(
        tooltip: 'Account menu',
        icon: const ChatUnreadBadge(child: Icon(Icons.person, color: Colors.white)),
        onSelected: (v) => _onSelected(context, v),
        itemBuilder: (_) => _items(signedIn),
      );
    }
    return Material(
      color: AppColors.paper,
      shape: const CircleBorder(),
      elevation: 3,
      child: PopupMenuButton<String>(
        tooltip: 'Account menu',
        icon: const ChatUnreadBadge(child: Icon(Icons.person, color: AppColors.stone)),
        onSelected: (v) => _onSelected(context, v),
        itemBuilder: (_) => _items(signedIn),
      ),
    );
  }
}
