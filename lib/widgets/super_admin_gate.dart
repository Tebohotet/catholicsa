import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import 'app_page_header.dart';

/// Wraps a Super Admin screen reached directly by URL - added 2026-12-14,
/// project owner's own ask: "I need all the links working, even admin."
///
/// Every Super Admin screen (SuperAdminHubScreen and the pages under it)
/// only ever trusted being reached through the one gated link inside
/// AccountScreen (`if (!isSuperAdmin) return const SizedBox.shrink()`
/// there - see that file's own comment) and never checked anything
/// itself. Giving these screens a real top-level go_router URL means
/// anyone who knows or guesses it can now open it directly, bypassing
/// that one gate entirely - this re-adds the same check at the
/// destination instead, so a direct link is no less safe than the
/// existing menu button already was.
///
/// This only hides the UI shell from someone who shouldn't see it - it
/// is NOT the real security boundary. firestore.rules' own
/// isSuperAdmin()/isDeveloper() checks already protect the real data
/// underneath regardless of what this widget does; a signed-in non-admin
/// who somehow got past this would just hit the same permission-denied
/// errors the backend already enforces (see the Know Your Stuff
/// diagnostics panel's own cloud_firestore/permission-denied error for
/// an example of that enforcement already working today).
class SuperAdminGate extends StatelessWidget {
  final String title;
  final Widget child;
  const SuperAdminGate({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      // No point even asking Firestore when nobody's signed in at all -
      // same "don't show a button we can't use" reasoning as Messages'
      // own signed-out guard (messages_inbox_screen.dart, same session).
      future: AuthService().currentUser == null ? Future.value(false) : AuthService().isSuperAdminOrDeveloper(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return Scaffold(
            backgroundColor: AppColors.paper,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppPageHeader(title: title),
                  const Expanded(child: Center(child: CircularProgressIndicator())),
                ],
              ),
            ),
          );
        }
        if (snap.data != true) {
          return Scaffold(
            backgroundColor: AppColors.paper,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppPageHeader(title: title, showProfileMenu: false),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lock_outline, size: 48, color: AppColors.stone),
                            const SizedBox(height: 16),
                            const Text('Super Admin access needed', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
                            const SizedBox(height: 8),
                            const Text(
                              'Sign in with a Super Admin or Developer account to see this page.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return child;
      },
    );
  }
}
