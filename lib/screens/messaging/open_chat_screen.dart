import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:efunda_chat/efunda_chat.dart' show ChatButton;

/// Where the OLD one-to-one chat link (/messages/:otherUid - printed on a
/// profile, shared before efunda_chat existed) lands now that Messages has
/// been replaced by Chat everywhere in the UI (CHAT.md section 3, step 2:
/// "old links keep working"). Starts (or finds) the real chat with that
/// person the moment this opens, then hands off to it - nobody actually
/// sees this screen, just the brief loading spinner while the chat is
/// being found/created.
class OpenChatWithUserScreen extends StatefulWidget {
  final String otherUid;
  const OpenChatWithUserScreen({super.key, required this.otherUid});

  @override
  State<OpenChatWithUserScreen> createState() => _OpenChatWithUserScreenState();
}

class _OpenChatWithUserScreenState extends State<OpenChatWithUserScreen> {
  @override
  void initState() {
    super.initState();
    // Deferred to after the first frame - this needs a real BuildContext
    // to navigate with, which isn't safely usable yet inside initState()
    // itself.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ChatButton.start(context, to: widget.otherUid, onOpen: (c, id) => c.go('/chat/$id'));
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}
