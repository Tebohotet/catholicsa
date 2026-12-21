import 'package:firebase_auth/firebase_auth.dart';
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
///
/// Round 11 fix, project owner's own report: "I get kicked out as a
/// super admin, permission issue." Root cause (confirmed by reading
/// main.dart + auth_service.dart): on Flutter Web, Firebase Auth
/// restores a previously-signed-in session from storage
/// ASYNCHRONOUSLY, as its own separate step after Firebase.initializeApp()
/// already resolves and runApp() already starts - so
/// AuthService().currentUser (a plain synchronous getter) can genuinely
/// still be null for a brief moment right after the app first loads.
/// Landing directly on a /super-admin URL - a bookmark, a shared link,
/// or simply refreshing the page while already on one - puts this
/// widget's very first build in exactly that window. The previous
/// version read currentUser exactly ONCE, in a single Future created
/// inline inside a stateless FutureBuilder: if that one snapshot caught
/// the "not signed in yet" instant, it showed "access needed" and then
/// never checked again for the rest of that page's life, even once the
/// real session finished restoring a moment later. Switched to a
/// StreamBuilder on authStateChanges so this keeps re-checking as the
/// real sign-in state actually arrives, instead of trusting a single
/// point-in-time snapshot taken before Firebase Auth was ready to answer.
class SuperAdminGate extends StatefulWidget {
  final String title;
  final Widget child;
  const SuperAdminGate({super.key, required this.title, required this.child});

  @override
  State<SuperAdminGate> createState() => _SuperAdminGateState();
}

class _SuperAdminGateState extends State<SuperAdminGate> {
  // Keyed by uid so a Firestore read only happens again when who's
  // signed in actually changes, not on every authStateChanges event
  // (some Firebase Auth versions also emit on a plain token refresh).
  String? _roleCheckedForUid;
  Future<bool>? _roleFuture;

  Future<bool> _roleFutureFor(String uid) {
    if (_roleCheckedForUid != uid) {
      _roleCheckedForUid = uid;
      _roleFuture = AuthService().isSuperAdminOrDeveloper();
    }
    return _roleFuture!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService().authStateChanges,
      initialData: AuthService().currentUser,
      builder: (context, authSnap) {
        final user = authSnap.data;
        if (user == null) {
          // Still the FIRST event and it's null - genuinely could just be
          // Firebase Auth not finished restoring the session yet, not a
          // real "signed out". Show the quiet loading state, not the
          // "access needed" message, until a real answer comes in.
          if (authSnap.connectionState == ConnectionState.waiting) {
            return _loadingScaffold();
          }
          return _lockedScaffold();
        }
        return FutureBuilder<bool>(
          future: _roleFutureFor(user.uid),
          builder: (context, roleSnap) {
            if (!roleSnap.hasData) return _loadingScaffold();
            if (roleSnap.data != true) return _lockedScaffold();
            return widget.child;
          },
        );
      },
    );
  }

  Widget _loadingScaffold() {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppPageHeader(title: widget.title),
            const Expanded(child: Center(child: CircularProgressIndicator())),
          ],
        ),
      ),
    );
  }

  Widget _lockedScaffold() {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppPageHeader(title: widget.title, showProfileMenu: false),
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
}
