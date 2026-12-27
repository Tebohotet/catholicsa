import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_page_header.dart';
import '../providers/page_help_menu.dart';
import 'user_profile_screen.dart';

/// Loads the most recently active users on open - the project owner's
/// own ask ("on load should show all of them") - search by name or
/// email. Tapping a user ("Users button to see the profile") opens
/// their full public profile (streak, roles, courses, etc.); the pencil
/// icon on the right is a separate inline quick-edit (display name,
/// phone, and a look at every parish they actually administer right
/// now - not just the one parish the old single-parish picker on the
/// Roles screen let you check at a time). Role grants/revokes
/// themselves stay on the existing Roles screen rather than being
/// duplicated here, since that flow is already built and audit-logged;
/// this screen links to it instead of reimplementing it.
class SuperAdminUsersScreen extends StatefulWidget {
  const SuperAdminUsersScreen({super.key});

  @override
  State<SuperAdminUsersScreen> createState() => _SuperAdminUsersScreenState();
}

class _SuperAdminUsersScreenState extends State<SuperAdminUsersScreen> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _loading = true;
  bool _searching = false;
  bool _searched = false;
  String? _expandedUid;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final recent = await FirestoreService().listRecentUsers();
    if (mounted) setState(() { _results = recent; _loading = false; });
  }

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) {
      setState(() { _searched = false; _expandedUid = null; _loading = true; });
      await _loadRecent();
      return;
    }
    setState(() { _searching = true; _searched = true; _expandedUid = null; });
    final results = await FirestoreService().searchUsers(q);
    if (mounted) setState(() { _results = results; _searching = false; });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppPageHeader(title: 'Users', subtitle: 'Every signed-up user and their roles.'),
            const PageHelpMenuRegistrar(pageName: 'Users', items: [], summary: 'Every signed-up user and their roles.'),
            Expanded(
              child: CenteredContent(
                child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Shows the most recently active users below. Search by name or email - matches a partial name too, not just an exact address, so you can find a group of similarly-named users at once.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            decoration: const InputDecoration(labelText: 'Name or email', hintText: 'e.g. Domkopo or someone@gmail.com'),
                            onSubmitted: (_) => _search(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
                          onPressed: _searching ? null : _search,
                          child: _searching
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Text('Search'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_loading)
                      const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
                    if (!_loading && _searched && !_searching && _results.isEmpty)
                      const Text('No users matched that search.', style: TextStyle(fontSize: 13, color: Colors.black54)),
                    ..._results.map((u) => _UserResultTile(
                      user: u,
                      expanded: _expandedUid == u['uid'],
                      onToggle: () => setState(() => _expandedUid = _expandedUid == u['uid'] ? null : u['uid']),
                    )),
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

class _UserResultTile extends StatefulWidget {
  final Map<String, dynamic> user;
  final bool expanded;
  final VoidCallback onToggle;
  const _UserResultTile({required this.user, required this.expanded, required this.onToggle});

  @override
  State<_UserResultTile> createState() => _UserResultTileState();
}

class _UserResultTileState extends State<_UserResultTile> {
  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;
  bool _saving = false;
  Future<List<Map<String, dynamic>>>? _adminOfFuture;
  // 2026-12-23: real console errors the project owner flagged - Google's
  // own avatar CDN (lh3.googleusercontent.com) rate-limits this client
  // (HTTP 429) when a long Users list asks for many different people's
  // photos at once; Google's 429 response body is an HTML error page,
  // not an image, so NetworkImage then also throws its own
  // ImageCodecException trying to decode HTML as a picture - two errors
  // from one root cause. Not something fixable here on our side (short
  // of building our own caching image-proxy, a much bigger feature) -
  // just making it fail quietly: once a photo fails to load, this tile
  // falls back to the plain person icon instead of a blank circle and a
  // loud console exception.
  bool _avatarFailed = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.user['displayName'] ?? '');
    _phoneCtrl = TextEditingController(text: widget.user['phone'] ?? '');
  }

  @override
  void didUpdateWidget(covariant _UserResultTile old) {
    super.didUpdateWidget(old);
    if (widget.expanded && !old.expanded) {
      _adminOfFuture = FirestoreService().getParishesUserAdministers(widget.user['uid']);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _saving = true; });
    try {
      await FirestoreService().updateUserProfile(widget.user['uid'], {
        'displayName': _nameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved.')));
    } catch (e) {
      // This save previously had no catch at all - a thrown error (a
      // permission-denied from the Firestore rules, a dropped connection,
      // anything) just vanished with nothing shown on screen. Investigated
      // 2026-12-03 after "editing a user on the app gives an error" was
      // reported with no further detail - the users/{uid} rules and this
      // screen's own fields were checked and look correctly aligned for a
      // Super Admin editing someone else's name/phone, so this exact save
      // couldn't be reproduced tonight. Added real error handling either
      // way, so if it fails again for any reason, the project owner (or
      // whoever's testing) actually sees why instead of a silent nothing -
      // that detail is exactly what's needed to go further on this.
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
    } finally {
      if (mounted) setState(() { _saving = false; });
    }
  }

  // Item 9 ("online-status tracking"): "online" is just "lastSeen within
  // the last 3 minutes" - a bit longer than PresenceService's own 2-minute
  // heartbeat, so someone who's genuinely still on the app doesn't flicker
  // to "offline" between two heartbeats. There's no real presence system
  // behind this (see presence_service.dart's own doc comment) - someone
  // who just closes the tab keeps showing "online" for up to those 3
  // minutes before their last real `lastSeen` ages out.
  bool _isOnline(Timestamp? lastSeen) {
    if (lastSeen == null) return false;
    return DateTime.now().difference(lastSeen.toDate()) < const Duration(minutes: 3);
  }

  String _lastSeenText(Timestamp? lastSeen) {
    if (lastSeen == null) return 'Never seen';
    final diff = DateTime.now().difference(lastSeen.toDate());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final lastSeen = u['lastSeen'] as Timestamp?;
    final online = _isOnline(lastSeen);
    final lastPage = u['lastPage'] as String?;
    // 2026-12-23: fixing a real console warning the project owner flagged
    // ("ListTile background color or ink splashes may be invisible") -
    // this Container's own `color` painted a ColoredBox UNDER the ListTile
    // below, which is exactly the case Flutter's own assertion warns
    // about: a ListTile paints its tap ink-splash/highlight on the
    // nearest Material ancestor, and a plain ColoredBox isn't one, so the
    // splash was rendering invisibly. Material paints the same flat
    // background color AND gives the ListTile a real surface to splash
    // on - visually identical, tap feedback now actually visible.
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.paperDark,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: Stack(
              clipBehavior: Clip.none,
              children: [
                u['photoUrl'] != null && !_avatarFailed
                    ? CircleAvatar(
                        backgroundImage: NetworkImage(u['photoUrl']),
                        onBackgroundImageError: (exception, stackTrace) {
                          // 2026-12-24: this used to call setState()
                          // straight from the image-paint callback, which
                          // fires WHILE Flutter is mid-frame (painting the
                          // avatar). That trips Flutter's own "Build
                          // scheduled during frame" warning, and on web
                          // this also leaves the mouse tracker mid-update
                          // ("!_debugDuringDeviceUpdate") - which then
                          // fails that same assertion on every subsequent
                          // mouse move, hundreds of times a second, until
                          // the page is reloaded. While that's happening,
                          // clicks elsewhere in the app (e.g. "Edit" on a
                          // church) can silently stop registering. Delaying
                          // the setState to the next frame (same fix
                          // pattern as page_header.dart) avoids all of it.
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) setState(() => _avatarFailed = true);
                          });
                        },
                      )
                    : const CircleAvatar(child: Icon(Icons.person, size: 18)),
                // Small green/grey dot, same "online right now" convention
                // as most chat apps - deliberately subtle (no label on the
                // avatar itself), the text line below spells it out.
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: online ? Colors.green : Colors.black26,
                      border: Border.all(color: AppColors.paperDark, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            title: Text(u['displayName'] ?? '(no name)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(u['email'] ?? '', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  online
                      ? 'Online now${lastPage != null ? ' · $lastPage' : ''}'
                      : '${_lastSeenText(lastSeen)}${lastPage != null ? ' · last on $lastPage' : ''}',
                  style: TextStyle(fontSize: 11, color: online ? Colors.green[700] : Colors.black45),
                ),
              ],
            ),
            trailing: IconButton(
              tooltip: widget.expanded ? 'Hide quick-edit' : 'Quick-edit (name, phone, Admin Of)',
              icon: Icon(widget.expanded ? Icons.expand_less : Icons.edit_outlined, size: 20, color: AppColors.stone),
              onPressed: widget.onToggle,
            ),
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => UserProfileScreen(uid: u['uid']),
            )),
          ),
          if (widget.expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(),
                  TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Display name')),
                  const SizedBox(height: 8),
                  TextField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Phone (optional)')),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Save Profile'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Admin Of', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.stone)),
                  const SizedBox(height: 4),
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: _adminOfFuture,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator();
                      final parishes = snap.data ?? [];
                      if (parishes.isEmpty) {
                        return const Text('Not an admin of any parish.', style: TextStyle(fontSize: 12, color: Colors.black45));
                      }
                      return Column(
                        children: parishes.map((p) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            const Icon(Icons.church, size: 14, color: AppColors.stone),
                            const SizedBox(width: 6),
                            Expanded(child: Text('${p['parishName']}', style: const TextStyle(fontSize: 12))),
                            Text('${p['role']}', style: const TextStyle(fontSize: 11, color: Colors.black45)),
                          ]),
                        )).toList(),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Roles (Super Admin, Developer, Designer, Auditor) are granted from the Roles screen, not here - search this same email there to change platform-level access.',
                    style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
        ],
        ),
      ),
    );
  }
}