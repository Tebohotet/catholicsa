import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:efunda_chat/efunda_chat.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_page_header.dart';
import '../../providers/page_header.dart';
import '../../providers/page_help_menu.dart';
import '../../widgets/page_help_content.dart';

/// The new chat (efunda_chat, phase 1) at /chat. Lives beside the old /messages screen until phase 1
/// is tested; then old conversations are copied over and /messages points here.
class ChatHomeScreen extends StatelessWidget {
  const ChatHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final signedIn = FirebaseAuth.instance.currentUser != null;
    // 2026-12-25 ("Fix Chat Nav") - this used to render its header inline,
    // as the first child of its own body, instead of through
    // PageHeaderRegistrar/currentPageHeader like Map/Browse/Readings/Hymns
    // and Account already do (see page_header.dart) - so it sat squeezed
    // into the same narrow middle column as the rest of the page instead
    // of spanning the full window width like every other migrated
    // screen's header, and it never replaced HomeShell's shared header
    // slot at all (same root cause as the header-stuck-on-the-previous-
    // page bug Account itself had, see account_screen.dart's own comment
    // on that). Registering here too, the same way Account does.
    final header = AppPageHeader(
      title: 'Chat',
      subtitle: signedIn ? 'Your conversations' : 'Sign in to see your conversations.',
      actions: [
              // Get help: anyone signed in opens a support request (it goes to their parish office first).
              if (signedIn)
                IconButton(
                  tooltip: 'Get help',
                  icon: const Icon(Icons.help_outline),
                  onPressed: () async {
                    final id = await openSupportRequest(context);
                    if (id != null && context.mounted) context.push('/chat/$id');
                  },
                ),
              // Helpdesk inbox: parish offices and CatholicSA support only (asked once per sign-in).
              if (signedIn)
                FutureBuilder<SupportMe>(
                  future: EfundaChat.service.supportMe(),
                  builder: (context, snap) => snap.data?.isAgent == true
                      ? IconButton(
                          tooltip: 'Helpdesk',
                          icon: const Icon(Icons.support_agent),
                          onPressed: () => context.push('/chat/helpdesk'),
                        )
                      : const SizedBox.shrink(),
                ),
              // Legal page: only people with a legal role (asked once per sign-in; the server checks every call).
              if (signedIn)
                FutureBuilder<LegalMe>(
                  future: EfundaChat.service.legalMe(),
                  builder: (context, snap) => snap.data?.any == true
                      ? IconButton(
                          tooltip: 'Legal requests, holds and audit',
                          icon: const Icon(Icons.gavel_outlined),
                          onPressed: () => context.push('/chat/legal'),
                        )
                      : const SizedBox.shrink(),
                ),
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
    );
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
            PageHeaderRegistrar(tabIndex: null, header: header),
            // 2026-12-25 ("Fix the help to match the screen the user is
            // on") - same fix as Account's own: register real content
            // here instead of leaving whatever the last-visited bottom-
            // nav tab had registered stuck on screen.
            //
            // 2026-12-25 (second follow-up) - "Get help"/"Helpdesk"/
            // "Reports"/"Chat settings" now also show as rail items (see
            // chatHelpItems' own doc comment), gated the same role-aware
            // way as this screen's own header icons just above. Signed-out
            // skips the lookups entirely (there's no agent/staff status to
            // resolve for someone who isn't signed in) and chatHelpItems
            // itself hides all 4 account-specific items via signedIn:false.
            if (signedIn)
              FutureBuilder<List<bool>>(
                future: Future.wait([
                  EfundaChat.service.supportMe().then((s) => s.isAgent),
                  EfundaChat.service.amStaff(),
                ]),
                builder: (context, snap) => PageHelpMenuRegistrar(
                  tabIndex: null,
                  pageName: 'Chat',
                  items: chatHelpItems(context, isAgent: snap.data?[0] ?? false, isStaff: snap.data?[1] ?? false),
                  summary: chatHelpSummary,
                  docsUrl: chatHelpDocsUrl,
                ),
              )
            else
              PageHelpMenuRegistrar(
                tabIndex: null,
                pageName: 'Chat',
                items: chatHelpItems(context, signedIn: false),
                summary: chatHelpSummary,
                docsUrl: chatHelpDocsUrl,
              ),
            // Opened through the app's own /chat/{id} address, like every other page.
            Expanded(child: CenteredContent(child: ChatInbox(onOpen: (c, id) => c.push('/chat/$id')))),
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
/// Back from a chat page whose header sits in HomeShell's slot (2026-12-26, project owner's own report:
/// "the help goes up to the top" - with the header inside the page, the Help rail ran up beside it).
/// Back to where the person came from, or to the conversations when the page was opened from a link.
void _chatBack(BuildContext context) => context.canPop() ? context.pop() : context.go('/chat');

/// /chat/:id - one conversation (efunda_chat's ChatThread, with its own header and menu), plus what this
/// page can and cannot do in the Help rail (2026-12-26, project owner's own ask: "the chat itself should
/// have help... document the page for limitation like calling").
class ChatThreadScreen extends StatelessWidget {
  final String conversationId;
  const ChatThreadScreen({super.key, required this.conversationId});

  @override
  Widget build(BuildContext context) => ChatPageWithHelp(
        pageName: 'Conversation',
        summary: chatThreadHelpSummary,
        child: ChatThread(conversationId: conversationId),
      );
}

/// /chat/helpdesk/replies - efunda_chat's Saved replies page, with its text in the Help rail.
class ChatSavedRepliesScreen extends StatelessWidget {
  final Uri uri;
  const ChatSavedRepliesScreen({super.key, required this.uri});

  @override
  Widget build(BuildContext context) =>
      ChatPageWithHelp(pageName: 'Saved replies', summary: savedRepliesHelpSummary, child: ChatRoutes.page(uri));
}

/// An efunda_chat page (its own header inside) with this page's text in the Help rail.
class ChatPageWithHelp extends StatelessWidget {
  final String pageName;
  final String summary;
  final Widget child;
  const ChatPageWithHelp({super.key, required this.pageName, required this.summary, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PageHelpMenuRegistrar(
          pageName: pageName,
          items: chatSubPageHelpItems(context),
          summary: summary,
          docsUrl: chatHelpDocsUrl,
        ),
        Expanded(child: child),
      ],
    );
  }
}

class ChatReportsScreen extends StatelessWidget {
  const ChatReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeaderRegistrar(
              header: AppPageHeader(title: 'Chat reports', subtitle: 'Reported messages, with the messages around them', onBack: () => _chatBack(context)),
            ),
            PageHelpMenuRegistrar(
              pageName: 'Chat reports',
              items: chatSubPageHelpItems(context),
              summary: reportsHelpSummary,
              docsUrl: chatHelpDocsUrl,
            ),
            const Expanded(child: ChatReportsView()),
          ],
        ),
      ),
    );
  }
}

/// /chat/legal - lawful requests (two-person location releases), legal holds and the audit trail
/// (efunda_chat's ChatLegalView). Only security, the CEO office and auditors see anything here.
class ChatLegalScreen extends StatelessWidget {
  const ChatLegalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeaderRegistrar(
              header: AppPageHeader(title: 'Legal', subtitle: 'Lawful requests, legal holds and the audit trail', onBack: () => _chatBack(context)),
            ),
            PageHelpMenuRegistrar(
              pageName: 'Legal',
              items: chatSubPageHelpItems(context),
              summary: legalHelpSummary,
              docsUrl: chatHelpDocsUrl,
            ),
            const Expanded(child: ChatLegalView()),
          ],
        ),
      ),
    );
  }
}

/// /chat/help - "Get help", with this app's own header and help rail, like Helpdesk and Reports below
/// (2026-12-26, project owner's own report: it was efunda_chat's plain header, left-aligned, with no
/// description, no icon and no help). The form itself is efunda_chat's ChatHelpView.
class ChatGetHelpScreen extends StatelessWidget {
  const ChatGetHelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeaderRegistrar(
              header: AppPageHeader(title: 'Get help', subtitle: 'Ask your parish office or CatholicSA support', onBack: () => _chatBack(context)),
            ),
            PageHelpMenuRegistrar(
              pageName: 'Get help',
              items: chatSubPageHelpItems(context),
              summary: getHelpHelpSummary,
              docsUrl: chatHelpDocsUrl,
            ),
            const Expanded(child: ChatHelpView()),
          ],
        ),
      ),
    );
  }
}

/// /chat/helpdesk - support requests for parish offices and CatholicSA support (efunda_chat's ChatHelpdeskView).
class ChatHelpdeskScreen extends StatelessWidget {
  const ChatHelpdeskScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeaderRegistrar(
              header: AppPageHeader(title: 'Helpdesk', subtitle: 'Support requests for your parish and CatholicSA', onBack: () => _chatBack(context)),
            ),
            PageHelpMenuRegistrar(
              pageName: 'Helpdesk',
              items: chatSubPageHelpItems(context, savedReplies: true),
              summary: helpdeskHelpSummary,
              docsUrl: chatHelpDocsUrl,
            ),
            Expanded(child: ChatHelpdeskView(onOpen: (c, id) => c.push('/chat/$id'))),
          ],
        ),
      ),
    );
  }
}
