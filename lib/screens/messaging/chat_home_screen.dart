import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:efunda_chat/efunda_chat.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_page_header.dart';

/// The new chat (efunda_chat, phase 1) at /chat. Lives beside the old /messages screen until phase 1
/// is tested; then old conversations are copied over and /messages points here.
class ChatHomeScreen extends StatelessWidget {
  const ChatHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final signedIn = FirebaseAuth.instance.currentUser != null;
    return Scaffold(
      backgroundColor: AppColors.paper,
      floatingActionButton: signedIn
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.brass,
              foregroundColor: Colors.white,
              onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => const _NewChatSheet(),
              ),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('New message'),
            )
          : null,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppPageHeader(
              title: 'Chat',
              subtitle: signedIn ? 'Your conversations' : 'Sign in to see your conversations.',
              actions: [
                // Reports inbox: staff only (the server checks again; group admins moderate inside their groups).
                if (signedIn)
                  FutureBuilder<bool>(
                    future: EfundaChat.service.amStaff(),
                    builder: (context, snap) => snap.data == true
                        ? IconButton(
                            tooltip: 'Reports (moderators)',
                            icon: const Icon(Icons.flag_outlined),
                            onPressed: () => context.push('/chat/reports'),
                          )
                        : const SizedBox.shrink(),
                  ),
                if (signedIn)
                  IconButton(
                    tooltip: 'Chat settings',
                    icon: const Icon(Icons.tune),
                    onPressed: () => showModalBottomSheet(
                      context: context,
                      builder: (_) => const SafeArea(child: ChatSettingsSection()),
                    ),
                  ),
              ],
            ),
            // Opened through the app's own /chat/{id} address, like every other page.
            Expanded(child: ChatInbox(onOpen: (c, id) => c.push('/chat/$id'))),
          ],
        ),
      ),
    );
  }
}

/// Find a person by name and start a plain one-to-one chat. Who may be messaged is decided on the
/// server (functions/chat.js), so this list only helps find them.
class _NewChatSheet extends StatefulWidget {
  const _NewChatSheet();

  @override
  State<_NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends State<_NewChatSheet> {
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
      // Public cards only (publicProfiles: name and photo) - users/{uid} with emails is private.
      // searchName is the lower-case name, so "thabo", "Thabo" and "THABO" all match.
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
                      await ChatButton.start(navigator.context, to: d.id, onOpen: (c, id) => c.push('/chat/$id'));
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

/// /chat/reports - reported messages for moderators to act on (efunda_chat's ChatReportsView).
class ChatReportsScreen extends StatelessWidget {
  const ChatReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppPageHeader(title: 'Chat reports', subtitle: 'Reported messages, with the messages around them'),
            Expanded(child: ChatReportsView()),
          ],
        ),
      ),
    );
  }
}
