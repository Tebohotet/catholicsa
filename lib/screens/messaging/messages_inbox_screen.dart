import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_page_header.dart';
import '../../widgets/profile_menu_button.dart' show accountRouteName;
import '../account_screen.dart';
import 'chat_screen.dart';

/// The inbox - every conversation this signed-in user is part of, most
/// recently active first. Reached from the Account screen; a specific
/// conversation can also be opened directly from a user's profile
/// without going through here first.
class MessagesInboxScreen extends StatelessWidget {
  const MessagesInboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Project owner's own screenshot, 2026-12-14: opening /messages signed
    // out left the spinner below running forever. Root cause was in
    // messaging_service.dart's streamMyConversations(), not here - signed
    // out, it returns Stream.empty() (zero events, ever), so the
    // StreamBuilder below never gets a data OR an error event and just
    // spins forever. Guarding here, before that stream is even created, is
    // simpler than changing what the stream itself returns, and also lets
    // the header skip the profile menu - nothing useful behind it either
    // when there's no one signed in to show messages for.
    if (FirebaseAuth.instance.currentUser == null) {
      return Scaffold(
        backgroundColor: AppColors.paper,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppPageHeader(title: 'Messages', subtitle: 'Sign in to see your conversations.', showProfileMenu: false),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.forum_outlined, size: 48, color: AppColors.stone),
                        const SizedBox(height: 16),
                        const Text('Sign in to see your messages', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
                        const SizedBox(height: 8),
                        const Text(
                          'Conversations with other members are saved to your account.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Colors.black54),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
                          // pushReplacement, not push - 2026-12-14, project
                          // owner's own report: the floating profile icon
                          // stayed gone after visiting Messages signed out.
                          // A plain push here left this screen AND Account
                          // both on the tab's Navigator stack (2 deep, not
                          // the usual 1), so one "back" tap - or however the
                          // observer ends up resyncing - wasn't enough to
                          // get back to a real tab root. Replacing this
                          // screen with Account keeps the stack at the same
                          // depth every other Account/Messages visit uses.
                          onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(
                            builder: (_) => const AccountScreen(),
                            settings: const RouteSettings(name: accountRouteName),
                          )),
                          icon: const Icon(Icons.login),
                          label: const Text('Sign In'),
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
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppPageHeader(title: 'Messages', subtitle: 'Your conversations with other members.'),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: FirestoreService().streamMyConversations(),
                builder: (context, snap) {
                  // Without this, any real error (a missing index still
                  // building, a transient permission hiccup, being
                  // signed out) left this spinning forever instead of
                  // showing anything - snap.hasData never becomes true
                  // after a stream errors, so the old code had no way
                  // to ever leave the loading state.
                  if (snap.hasError) {
                    return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}', textAlign: TextAlign.center)));
                  }
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final conversations = snap.data!;
                  if (conversations.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('No conversations yet — message someone from their profile to start one.', style: TextStyle(color: Colors.black45), textAlign: TextAlign.center),
                      ),
                    );
                  }
                  return CenteredContent(
                    child: ListView.separated(
                    itemCount: conversations.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final c = conversations[i];
                      final at = c['lastMessageAt'] as Timestamp?;
                      return ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person, size: 18)),
                        title: Text(c['otherName'] ?? 'Someone', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                        subtitle: Text(
                          c['lastMessage'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: at != null ? Text(DateFormat('d MMM').format(at.toDate()), style: const TextStyle(fontSize: 11, color: Colors.black45)) : null,
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ChatScreen(otherUid: c['otherUid'], otherName: c['otherName'] ?? 'this user'),
                        )),
                      );
                    },
                  ),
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
