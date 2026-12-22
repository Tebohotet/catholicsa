import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:efunda_chat/efunda_chat.dart' show ChatContext, appChatId;

/// One "Chat about this X" button, for anything that gets its own chat by
/// context - a booking, an order, a Mass intention, a donation, an
/// application, a report (see CHAT.md section 5). The project owner's own
/// ask, 2026-12-22: the app will soon have 50+ screens, and hand-adding a
/// button + the appChatId call to each booking/order/etc. screen wastes
/// time and stops being uniform the moment one screen's version drifts
/// from another's. So this ONE widget is the only place that ever builds
/// that button - every page that needs one just drops in
/// `ContextChatButton(kind: '...', path: '...')`, the same reason the
/// bottom nav is one shared Shell in app.dart instead of code on every
/// screen, and QuickNavIcons is one shared row instead of copied icons on
/// every header.
///
/// [kind] must be the exact same short lower-case word (`booking`,
/// `order`, `intention`, `donation`, `application`, `report`, ...) the
/// matching Cloud Function already uses to open this same chat with
/// `chatAppApi` (see CHAT.md section 5) - kind+path together always give
/// the same chat id, so this never needs to look anything up first.
///
/// [path] is that thing's own Firestore path, e.g.
/// `parishes/abc/bookings/xyz`.
///
/// Adding a new kind: add its row to [kindLabels] below (and its icon to
/// `ChatStyle.contextIcons` in app.dart, per CHAT.md section 4) - never
/// invent a label or icon at the call site, so every "Chat about this X"
/// looks and reads the same wherever it appears.
class ContextChatButton extends StatelessWidget {
  final String kind;
  final String path;

  /// What the button says. Defaults to "Chat about this <kind>" using
  /// [kindLabels]; pass your own only when that default genuinely reads
  /// oddly for one call site.
  final String? label;

  /// A dense icon-only button for a tight spot (a list row, a card
  /// corner) instead of the normal full button with text.
  final bool iconOnly;

  const ContextChatButton({
    super.key,
    required this.kind,
    required this.path,
    this.label,
    this.iconOnly = false,
  });

  /// Plain-English words for each [kind] this app currently uses. Keep
  /// this list in step with CHAT.md section 5's own list of kinds.
  static const Map<String, String> kindLabels = {
    'booking': 'booking',
    'order': 'order',
    'intention': 'Mass intention',
    'donation': 'donation',
    'application': 'application',
    'report': 'report',
  };

  String get _label => label ?? 'Chat about this ${kindLabels[kind] ?? kind}';

  void _open(BuildContext context) => context.push('/chat/${appChatId(ChatContext(kind, path))}');

  @override
  Widget build(BuildContext context) {
    if (iconOnly) {
      return IconButton(
        tooltip: _label,
        icon: const Icon(Icons.chat_bubble_outline),
        onPressed: () => _open(context),
      );
    }
    return OutlinedButton.icon(
      icon: const Icon(Icons.chat_bubble_outline),
      label: Text(_label),
      onPressed: () => _open(context),
    );
  }
}
