import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/engagement_service.dart';
import '../providers/auth_provider.dart';
import '../providers/view_as_role_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/async_section.dart';
import '../models/church.dart';
import 'church_detail_screen.dart';
import 'admin_panel_screen.dart';
import 'server_driven_page_screen.dart';
import '../providers/page_diagnostics_provider.dart';
import '../diagnostics/page_registry.dart';
import '../providers/page_header.dart';
import '../providers/page_help_menu.dart';
import '../widgets/app_page_header.dart';
import '../widgets/page_help_content.dart';
import '../widgets/hr_widgets.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ConsumerWidget has no initState either - same reasoning as
    // EventsScreen's own registration.
    registerPageDiagnostics('Account / Sign in', accountDiagnostics());
    final authState = ref.watch(authStateProvider);
    final viewAs = ref.watch(viewAsRoleProvider);
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: authState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Sign-in error: $err')),
        data: (user) {
          // Simulating Logged Out means genuinely logged out, for real -
          // not just an inner banner change while still showing the
          // real signed-in account underneath.
          final effectiveUser = viewAs == 'loggedOut' ? null : user;
          // 2026-12-24 - root cause of "the top bar gets stuck on whatever
          // page I was on before" (confirmed live: navigated Church -> About
          // and the OLD church header just stayed on screen, Account showed
          // the exact same thing in the project owner's own screenshot).
          // This screen used to build its own header inline, right here,
          // instead of through PageHeaderRegistrar/currentPageHeader like
          // Map/Browse/Readings/Hymns and the Church/Parish/Diocese/Province
          // detail screens already do (see page_header.dart) - so HomeShell's
          // shared header slot had nothing new to show and just kept
          // whichever of THOSE screens you'd visited last. Registering here
          // too, the same way those already do, means Account (and About -
          // see landing_screen.dart, same fix) now correctly replace that
          // slot the moment they're opened, same as every migrated screen
          // already does. Also picks up the auto back-button and the
          // project owner's own "no way to go back" fix for free, since
          // AppPageHeader already does exactly that check.
          final header = AppPageHeader(
            title: 'Account',
            subtitle: effectiveUser == null ? 'Sign in to save favourites and send messages.' : 'Your profile, messages, and settings.',
            // This IS the profile menu's own destination - showing another
            // one here would just open right back onto itself.
            showProfileMenu: false,
          );
          return SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHeaderRegistrar(tabIndex: null, header: header),
                // 2026-12-25 ("Fix the help to match the screen the user
                // is on") - Account used to register nothing at all here,
                // so the Help rail just kept showing whichever of the 4
                // bottom-nav tabs you'd visited last (see
                // PageHelpMenuRegistrar's own doc comment in
                // page_help_menu.dart for the root cause). Registered the
                // same way the header right above already is.
                PageHelpMenuRegistrar(
                  tabIndex: null,
                  pageName: 'Account',
                  items: accountHelpItems(context),
                  summary: accountHelpSummary,
                  docsUrl: accountHelpDocsUrl,
                ),
                Expanded(
                  child: effectiveUser == null
                      ? const _SignedOutView()
                      : _SignedInView(user: effectiveUser),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SignedOutView extends StatefulWidget {
  const _SignedOutView();

  @override
  State<_SignedOutView> createState() => _SignedOutViewState();
}

class _SignedOutViewState extends State<_SignedOutView> {
  bool _signingIn = false;
  bool _showEmailForm = false;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  // The google_sign_in package genuinely has no Windows implementation -
  // confirmed directly from the Flutter team - so Windows routes Google
  // sign-in through AuthService.signInWithGoogleWindows() instead (see
  // _signInWithGoogle below). kIsWeb/defaultTargetPlatform are safe to
  // check on every platform (from foundation.dart, not dart:io), same
  // pattern already used for the hymn conversion feature.
  bool get _isWindowsDesktop => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _signingIn = true);
    try {
      // Windows has no google_sign_in implementation at all, so it goes
      // through the google_sign_in_all_platforms-backed path instead -
      // everywhere else keeps using the original.
      if (_isWindowsDesktop) {
        await AuthService().signInWithGoogleWindows();
      } else {
        await AuthService().signInWithGoogle();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign-in failed: $e')));
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Future<void> _signInWithEmail() async {
    if (_emailCtrl.text.trim().isEmpty || _passwordCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter both email and password.')));
      return;
    }
    setState(() => _signingIn = true);
    try {
      await AuthService().signInWithEmailAndPassword(
        _emailCtrl.text.trim(),
        _passwordCtrl.text,
      );
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Sign-in failed [${e.code}]: ${e.message ?? 'no message provided'}'),
          duration: const Duration(seconds: 8),
        ));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign-in failed: $e')));
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    var email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      // Nothing typed yet - ask for the address directly rather than
      // just complaining the field is empty, since this link is often
      // the first thing tapped by someone who's forgotten everything.
      final entered = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          final ctrl = TextEditingController();
          return AlertDialog(
            backgroundColor: AppColors.paper,
            title: const Text('Reset Password', style: TextStyle(fontFamily: appSerif, fontSize: 17)),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
                onPressed: () => Navigator.pop(dialogContext, ctrl.text.trim()),
                child: const Text('Send Reset Link'),
              ),
            ],
          );
        },
      );
      if (entered == null || entered.isEmpty) return;
      email = entered;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Password reset email sent to $email. Check your inbox.')),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not send reset email [${e.code}]: ${e.message ?? 'no message provided'}'),
          duration: const Duration(seconds: 8),
        ));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not send reset email: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Both platforms now have a real Google Sign-In path (Windows via
    // google_sign_in_all_platforms), so which form shows first is just
    // _showEmailForm same as everywhere else - no more forcing Windows
    // into email-only.
    final useEmailAuth = _showEmailForm;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.church, size: 48, color: AppColors.stone),
            const SizedBox(height: 16),
            const Text('Sign in to CatholicSA', style: TextStyle(fontFamily: appSerif, fontSize: 20)),
            const SizedBox(height: 8),
            const Text(
              'Save favourite churches, leave comments, book confessions, and manage your parish if you\'re an admin.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            const SizedBox(height: 24),
            if (useEmailAuth) ...[
              SizedBox(
                width: 280,
                child: Column(
                  children: [
                    TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Email'), keyboardType: TextInputType.emailAddress),
                    const SizedBox(height: 10),
                    TextField(controller: _passwordCtrl, decoration: const InputDecoration(labelText: 'Password'), obscureText: true),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _signingIn ? null : _sendPasswordReset,
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
                        child: const Text('Forgot password?', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.brass, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
                      onPressed: _signingIn ? null : _signInWithEmail,
                      icon: _signingIn
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.login),
                      label: const Text('Sign In'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() => _showEmailForm = false),
                child: const Text('Use Google Sign-In instead'),
              ),
            ] else ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.brass, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
                onPressed: _signingIn ? null : _signInWithGoogle,
                icon: _signingIn
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.login),
                label: const Text('Sign in with Google'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() => _showEmailForm = true),
                child: const Text('Use email and password instead'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SignedInView extends ConsumerWidget {
  final User user;
  const _SignedInView({required this.user});

  static const _knownParishId = 'st-jude-parish';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: CenteredContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.paperDark,
                backgroundImage: user.photoURL != null ? NetworkImage(user.photoURL!) : null,
                // 2026-12-23: same Google avatar CDN rate-limit (HTTP 429)
                // fix as super_admin_users_screen.dart and
                // user_profile_screen.dart - swallowing the error here
                // rather than also swapping the fallback initial back in,
                // since this is a ConsumerWidget with no local state and
                // only ever shows the signed-in person's own one avatar.
                onBackgroundImageError: user.photoURL != null ? (exception, stackTrace) {} : null,
                child: user.photoURL == null
                    ? Text((user.displayName ?? '?').substring(0, 1).toUpperCase(), style: const TextStyle(fontFamily: appSerif, fontSize: 20, color: AppColors.stone))
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.displayName ?? 'Signed in', style: const TextStyle(fontFamily: appSerif, fontSize: 18)),
                    Text(user.email ?? '', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _MyProgressCard(),
          const SizedBox(height: 24),
          // Empty for everybody without a paid role.
          const MyWorkCard(),

          Builder(
            builder: (context) {
              final viewAs = ref.watch(viewAsRoleProvider);
              // "View as" is a developer testing tool (simulating a role
              // without real parish-admin data to match) - keep showing
              // the original single fake banner for that case only.
              if (viewAs != null) {
                if (!['secretary', 'priest', 'superAdmin'].contains(viewAs)) return const SizedBox.shrink();
                return Container(
                  margin: const EdgeInsets.only(bottom: 20),
                  padding: const EdgeInsets.all(14),
                  color: AppColors.paperDark,
                  child: Row(
                    children: [
                      const Icon(Icons.admin_panel_settings_outlined, color: AppColors.sage),
                      const SizedBox(width: 10),
                      const Expanded(child: Text('You\'re a parish admin for St Jude Parish.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                      TextButton(
                        onPressed: () => AdminPanelScreen.open(context, parishId: _knownParishId),
                        child: const Text('Admin Panel'),
                      ),
                    ],
                  ),
                );
              }
              // Real case: show one banner per parish this account is
              // actually registered as an admin of (set from the Users
              // screen's "Admin Of" search, or the Roles screen for
              // Super Admin/Developer/etc) - not just the one parish
              // this screen used to be hardcoded to.
              return FutureBuilder<List<Map<String, dynamic>>>(
                future: FirestoreService().getParishesUserAdministers(user.uid),
                builder: (context, snap) {
                  final parishes = snap.data ?? const [];
                  if (parishes.isEmpty) return const SizedBox.shrink();
                  return Column(
                    children: parishes.map((p) => Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      color: AppColors.paperDark,
                      child: Row(
                        children: [
                          const Icon(Icons.admin_panel_settings_outlined, color: AppColors.sage),
                          const SizedBox(width: 10),
                          Expanded(child: Text('You\'re a parish admin for ${p['parishName'] ?? 'this parish'}.', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                          TextButton(
                            onPressed: () => AdminPanelScreen.open(context, parishId: p['parishId'] as String),
                            child: const Text('Admin Panel'),
                          ),
                        ],
                      ),
                    )).toList(),
                  );
                },
              );
            },
          ),

          FutureBuilder<Map<String, dynamic>?>(
            future: FirestoreService().getUserDoc(user.uid),
            builder: (context, snap) {
              final viewAs = ref.watch(viewAsRoleProvider);
              final isSuperAdmin = viewAs != null ? viewAs == 'superAdmin' : snap.data?['isSuperAdmin'] == true;
              if (!isSuperAdmin) return const SizedBox.shrink();
              return Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.all(14),
                color: AppColors.paperDark,
                child: Row(
                  children: [
                    const Icon(Icons.shield_outlined, color: AppColors.brass),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('You\'re a super admin.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                    TextButton(
                      // Real URL + working back button (2026-12-20, project
                      // owner's own ask: "every page must have a url...
                      // the back button must work well") - was a plain
                      // Navigator.push, which bypassed both the real
                      // '/super-admin' route AND SuperAdminGate. The real
                      // security boundary is firestore.rules either way
                      // (see app.dart's own comment on SuperAdminGate), but
                      // this is still the correct, uniform way in now.
                      onPressed: () => context.push('/super-admin'),
                      child: const Text('Super Admin'),
                    ),
                  ],
                ),
              );
            },
          ),

          // Previously these five buttons always showed, even for a user
          // with nothing behind them - a dead-end button for "My Sales"
          // when you've never sold anything is just clutter. Each is now
          // checked for real data first and simply doesn't render if empty.
          _MyActivityButtons(uid: user.uid),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
            // 2026-12-22: was "Messages" -> /messages (the old one-to-one
            // inbox). Replaced with the real shared chat (CHAT.md section
            // 3, "Replace the old Messages with Chat") - the old screen
            // isn't deleted (CHAT.md's own migration script may still need
            // its data), just no longer linked to from here.
            onPressed: () => context.push('/chat'),
            icon: const Icon(Icons.forum_outlined, size: 16),
            label: const Text('Chats'),
          ),
          const SizedBox(height: 10),
          const _FavouritesPrivacyToggle(),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
            // Hymns is a bottom-nav tab root (StatefulShellRoute branch),
            // not a plain pushed page - context.go (a lateral tab switch,
            // same as QuickNavIcons/Readings' own "View Hymns" icon), not
            // context.push, which would stack a second copy of the shell.
            // This was the real cause of the "Hymns showing under the
            // Readings URL with Readings still highlighted" bug - a plain
            // Navigator.push here never touched go_router's own location
            // at all.
            onPressed: () => context.go('/hymns'),
            icon: const Icon(Icons.library_music_outlined, size: 16),
            label: const Text('Hymns'),
          ),
          const SizedBox(height: 20),

          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
            onPressed: () => showDialog(context: context, builder: (_) => const _CatechistApplicationDialog()),
            icon: const Icon(Icons.school_outlined, size: 16),
            label: const Text('Apply to be a Catechist'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
            onPressed: () => showDialog(context: context, builder: (_) => const _TrustedSellerApplicationDialog()),
            icon: const Icon(Icons.verified_outlined, size: 16),
            label: const Text('Apply to be a Trusted Seller'),
          ),
          const SizedBox(height: 10),

          FutureBuilder<List<Map<String, dynamic>>>(
            future: FirestoreService().getCustomPages(),
            builder: (context, snap) {
              // Previously this fell straight through to "nothing to show"
              // while still loading, indistinguishable from there being no
              // custom pages at all - a newly-added page could sit behind
              // a blank screen for a few seconds before suddenly appearing,
              // looking exactly like the app had frozen.
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                );
              }
              final pages = (snap.data ?? []).where((p) => p['visible'] == true).toList();
              if (pages.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...pages.map((p) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.dashboard_customize_outlined, color: AppColors.brass, size: 20),
                        title: Text(p['title'] ?? ''),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ServerDrivenPageScreen(pageId: p['id']),
                        )),
                      )),
                  const SizedBox(height: 10),
                ],
              );
            },
          ),

          const SectionLabel(numeral: 'I', title: 'My Favourites'),
          AsyncSection<List<Church>>(
            future: FirestoreService().getFavouriteChurches(),
            isEmpty: (list) => list.isEmpty,
            emptyMessage: 'No favourites yet — tap the heart on a church page to save it here.',
            builder: (context, churches) => Column(
              children: churches.map((c) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.favorite, color: Colors.redAccent, size: 20),
                title: Text(c.name),
                subtitle: Text(c.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                // backTo/backLabel (2026-12-23, project owner's own "Back
                // button only takes me to map" report) - this list IS
                // Account's own favourites, so Back from here should return
                // to Account, not fall through to the church's own parish
                // (ChurchDetailScreen's own default) or Map.
                onTap: () => ChurchDetailScreen.open(context, parishId: c.parishId, churchId: c.id, backLabel: 'Account', backTo: '/account'),
              )).toList(),
            ),
          ),

          const SizedBox(height: 28),
          const SectionLabel(numeral: 'II', title: 'Account'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout, color: Colors.redAccent),
            title: const Text('Sign out', style: TextStyle(color: Colors.redAccent)),
            onTap: () async {
              try {
                await AuthService().signOut();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign out failed: $e')));
                }
              }
            },
          ),
        ],
      ),
      ),
    );
  }
}

/// The five "My X" marketplace/personal buttons on the Account screen -
/// pulled out of the main build method so each can be checked against
/// real data before it's allowed to show at all. Runs all five checks
/// together (there's no separate "count" query yet, so this just asks
/// each getMy* method for its list and looks at whether it's empty) and
/// shows a small spinner rather than nothing while that's in flight -
/// the Account screen already had one place that showed literally
/// nothing during a load (the custom-pages list above), which looked
/// exactly like a frozen app; this avoids repeating that here.
class _MyActivityButtons extends StatefulWidget {
  final String uid;
  const _MyActivityButtons({required this.uid});

  @override
  State<_MyActivityButtons> createState() => _MyActivityButtonsState();
}

class _MyActivityButtonsState extends State<_MyActivityButtons> {
  late Future<List<bool>> _future;

  @override
  void initState() {
    super.initState();
    _future = Future.wait([
      FirestoreService().getMyOrders(widget.uid).then((l) => l.isNotEmpty),
      FirestoreService().getMySales(widget.uid).then((l) => l.isNotEmpty),
      FirestoreService().getMyProducts(widget.uid).then((l) => l.isNotEmpty),
      FirestoreService().getMyDonations(widget.uid).then((l) => l.isNotEmpty),
      FirestoreService().getMyBibleBookmarks().then((l) => l.isNotEmpty),
      FirestoreService().getMyBibleVerseNotes().then((l) => l.isNotEmpty),
    ]);
  }

  // Took a real route (String) instead of a Widget Function() - 2026-12-20,
  // project owner's own ask ("every page must have a url... the back
  // button must work well"). All 6 pages below already have their own
  // real top-level route; this was the one place still reaching them with
  // a plain Navigator.push (no URL, and a pushed-but-not-routed screen
  // that AppPageHeader's own canPop check can still see fine for the back
  // arrow - context.push keeps a real Navigator entry, same as
  // Navigator.push did, just one go_router also knows about).
  Widget _button(BuildContext context, IconData icon, String label, String route) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
      onPressed: () => context.push(route),
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<bool>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final has = snap.data ?? const [false, false, false, false, false, false];
        final entries = <MapEntry<bool, Widget>>[
          MapEntry(has[0], _button(context, Icons.shopping_bag_outlined, 'My Orders', '/my-orders')),
          MapEntry(has[1], _button(context, Icons.storefront_outlined, 'My Sales', '/my-sales')),
          MapEntry(has[2], _button(context, Icons.sell_outlined, 'My Listings', '/my-listings')),
          MapEntry(has[3], _button(context, Icons.volunteer_activism_outlined, 'My Donations', '/my-donations')),
          MapEntry(has[4], _button(context, Icons.bookmark_outline, 'My Bible Bookmarks', '/my-bible-bookmarks')),
          MapEntry(has[5], _button(context, Icons.sticky_note_2_outlined, 'My Bible Notes', '/my-bible-notes')),
        ];
        final visible = entries.where((e) => e.key).map((e) => e.value).toList();
        if (visible.isEmpty) return const SizedBox.shrink();
        final children = <Widget>[];
        for (final w in visible) {
          if (children.isNotEmpty) children.add(const SizedBox(height: 10));
          children.add(w);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
      },
    );
  }
}

/// "Share my favourite churches publicly" - off by default, since the
/// existing heart icon on a church page already saved favourites
/// privately long before any profile page could show them to anyone
/// else. Flipping this on mirrors the current list into a public field
/// on this same user doc (see setFavouritesPublic) so a profile page
/// can read it with no firestore.rules change at all.
class _FavouritesPrivacyToggle extends StatefulWidget {
  const _FavouritesPrivacyToggle();

  @override
  State<_FavouritesPrivacyToggle> createState() => _FavouritesPrivacyToggleState();
}

class _FavouritesPrivacyToggleState extends State<_FavouritesPrivacyToggle> {
  bool? _value;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    FirestoreService().getFavouritesPublic().then((v) {
      if (mounted) setState(() => _value = v);
    });
  }

  Future<void> _toggle(bool v) async {
    setState(() { _value = v; _saving = true; });
    try {
      await FirestoreService().setFavouritesPublic(v);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_value == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: AppColors.paperDark,
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Share my favourite churches publicly',
              style: TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
          _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Switch(value: _value!, activeThumbColor: AppColors.brass, onChanged: _toggle),
        ],
      ),
    );
  }
}

class _CatechistApplicationDialog extends StatefulWidget {
  const _CatechistApplicationDialog();

  @override
  State<_CatechistApplicationDialog> createState() => _CatechistApplicationDialogState();
}

class _CatechistApplicationDialogState extends State<_CatechistApplicationDialog> {
  final _nameCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  String _level = 'parish';
  bool _submitting = false;

  // Which actual parish/church this application is for, shown by real
  // name - previously this was silently hardcoded to St Jude Parish with
  // no church option at all, so the applicant only ever saw a generic
  // "This parish" label and had no way to tell (or choose) what it meant.
  late Future<List<Map<String, dynamic>>> _parishesFuture;
  String? _parishId;
  String? _parishName;
  Future<List<Church>>? _churchesFuture;
  String? _churchId;
  String? _churchName;

  @override
  void initState() {
    super.initState();
    final user = AuthService().currentUser;
    if (user != null) _nameCtrl.text = user.displayName ?? '';
    _parishesFuture = FirestoreService().getActiveParishes();
    _parishesFuture.then((list) {
      // Only one real parish exists right now - pick it automatically
      // rather than making someone choose from a list of one, but it's
      // still shown by name below, never silently assumed.
      if (mounted && list.length == 1) {
        _selectParish(list.first['id'] as String, list.first['name'] as String? ?? 'This parish');
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  void _selectParish(String id, String name) {
    setState(() {
      _parishId = id;
      _parishName = name;
      _churchId = null;
      _churchName = null;
      _churchesFuture = FirestoreService().getChurches(id);
    });
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty || _contactCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill in your name and contact number.')));
      return;
    }
    if (_level == 'parish' && _parishId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please choose which parish you\'re applying to.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await FirestoreService().submitCatechistApplication(
        level: _level,
        parishId: _level == 'parish' ? _parishId : null,
        parishName: _level == 'parish' ? _parishName : null,
        churchId: _level == 'parish' ? _churchId : null,
        churchName: _level == 'parish' ? _churchName : null,
        applicantName: _nameCtrl.text.trim(),
        applicantContact: _contactCtrl.text.trim(),
      );
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(const SnackBar(content: Text('Application submitted — you\'ll see a verified tick on your name once approved.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not submit: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('Apply to be a Catechist', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
      content: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Level', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          RadioGroup<String>(
            groupValue: _level,
            onChanged: (v) => setState(() => _level = v!),
            child: const Column(
              children: [
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: 'parish',
                  title: Text('This parish', style: TextStyle(fontSize: 13)),
                  subtitle: Text('Reviewed by that parish\'s priest', style: TextStyle(fontSize: 11)),
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: 'national',
                  title: Text('Platform-wide', style: TextStyle(fontSize: 13)),
                  subtitle: Text('Reviewed by a Super Admin - usable at any parish', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
          if (_level == 'parish') ...[
            const SizedBox(height: 6),
            const Text('Parish', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _parishesFuture,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  );
                }
                final parishes = snap.data ?? const [];
                if (parishes.isEmpty) {
                  return const Text('No parish is open for applications yet.', style: TextStyle(fontSize: 12, color: Colors.black54));
                }
                if (parishes.length == 1) {
                  return Text(_parishName ?? (parishes.first['name'] as String? ?? ''), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600));
                }
                return DropdownButton<String>(
                  isExpanded: true,
                  value: _parishId,
                  hint: const Text('Choose a parish', style: TextStyle(fontSize: 13)),
                  items: parishes.map((p) => DropdownMenuItem(
                    value: p['id'] as String,
                    child: Text(p['name'] as String? ?? p['id'] as String, style: const TextStyle(fontSize: 13)),
                  )).toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final p = parishes.firstWhere((e) => e['id'] == v);
                    _selectParish(v, p['name'] as String? ?? v);
                  },
                );
              },
            ),
            if (_parishId != null) ...[
              const SizedBox(height: 6),
              const Text('Church (optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              FutureBuilder<List<Church>>(
                future: _churchesFuture,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    );
                  }
                  final churches = snap.data ?? const [];
                  if (churches.isEmpty) {
                    return const Text('No churches added for this parish yet - your application will go to the parish as a whole.', style: TextStyle(fontSize: 11, color: Colors.black45));
                  }
                  return DropdownButton<String?>(
                    isExpanded: true,
                    value: _churchId,
                    hint: const Text('Parish-wide (no specific church)', style: TextStyle(fontSize: 13)),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Parish-wide', style: TextStyle(fontSize: 13))),
                      ...churches.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name, style: const TextStyle(fontSize: 13)))),
                    ],
                    onChanged: (v) {
                      final matched = v == null ? null : churches.firstWhere((c) => c.id == v);
                      setState(() { _churchId = v; _churchName = matched?.name; });
                    },
                  );
                },
              ),
            ],
          ],
          const SizedBox(height: 10),
          TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Your name')),
          const SizedBox(height: 10),
          TextField(controller: _contactCtrl, decoration: const InputDecoration(labelText: 'Contact number'), keyboardType: TextInputType.phone),
        ],
      ),
      ),
      actions: [
        TextButton(onPressed: _submitting ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
          onPressed: _submitting ? null : _submit,
          child: _submitting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Submit'),
        ),
      ],
    );
  }
}

class _TrustedSellerApplicationDialog extends StatefulWidget {
  const _TrustedSellerApplicationDialog();

  @override
  State<_TrustedSellerApplicationDialog> createState() => _TrustedSellerApplicationDialogState();
}

class _TrustedSellerApplicationDialogState extends State<_TrustedSellerApplicationDialog> {
  final _nameCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final user = AuthService().currentUser;
    if (user != null) _nameCtrl.text = user.displayName ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty || _contactCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill in your name and contact number.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await FirestoreService().submitTrustedSellerApplication(
        applicantName: _nameCtrl.text.trim(), applicantContact: _contactCtrl.text.trim(),
      );
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(const SnackBar(content: Text('Application submitted — reviewed by a Super Admin.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not submit: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('Apply to be a Trusted Seller', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Reviewed platform-wide by a Super Admin - shows a verified tick next to your name on any listing you sell.', style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 10),
          TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Your name')),
          const SizedBox(height: 10),
          TextField(controller: _contactCtrl, decoration: const InputDecoration(labelText: 'Contact number'), keyboardType: TextInputType.phone),
        ],
      ),
      actions: [
        TextButton(onPressed: _submitting ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
          onPressed: _submitting ? null : _submit,
          child: _submitting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Submit'),
        ),
      ],
    );
  }
}

/// Shows nothing at all if there's genuinely nothing to show yet (0 XP,
/// no streak) - an empty gamification card for a brand new account
/// looks like a bug, not encouragement.
class _MyProgressCard extends StatelessWidget {
  const _MyProgressCard();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: EngagementService().getMyStats(),
      builder: (context, snap) {
        final stats = snap.data;
        if (stats == null || (stats['xp'] ?? 0) == 0) return const SizedBox.shrink();
        final badges = List<String>.from(stats['badges'] ?? []);
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          color: AppColors.paperDark,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _StatChip(icon: Icons.star, label: '${stats['xp']} XP', color: AppColors.brass),
                  const SizedBox(width: 12),
                  if ((stats['streak'] ?? 0) > 0)
                    _StatChip(icon: Icons.local_fire_department, label: '${stats['streak']} day streak', color: Colors.deepOrange),
                ],
              ),
              if (badges.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6, runSpacing: 6,
                  children: badges.map((b) => Chip(
                    label: Text(EngagementService.badgeName(b), style: const TextStyle(fontSize: 11)),
                    avatar: const Icon(Icons.emoji_events, size: 14, color: AppColors.brass),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.brass),
                  )).toList(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _StatChip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}