import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/firestore_service.dart';
import '../widgets/profile_menu_button.dart';
import '../models/know_your_stuff.dart';
import '../providers/page_diagnostics_provider.dart';
import '../diagnostics/page_registry.dart';

/// Reference/catechesis content for new and returning Catholics - prayers
/// worth knowing by heart, what things in a church mean and how to use
/// them, and how to carry yourself at Mass. Reached from a "Know Your
/// Stuff" banner on the Readings tab - the project owner's own chosen
/// placement, 2026-12-03.
///
/// Admin-editable (2026-12-03, at the project owner's own request:
/// "Please make know your stuff editable by admin, Remember these can
/// be added") via Super Admin Panel -> Designer -> Know Your Stuff,
/// backed by the `knowYourStuffSections` Firestore collection - see
/// `services/know_your_stuff_service.dart`. Falls back to the original 3
/// built-in topics (`knowYourStuffDefaultSections`, in
/// `models/know_your_stuff.dart`) whenever that collection is empty or a
/// read fails, so this screen can never go blank - an admin seeds real
/// Firestore content with the "Seed Default Content" button in that
/// editor whenever they're ready to start editing it.
class KnowYourStuffScreen extends StatefulWidget {
  const KnowYourStuffScreen({super.key});

  @override
  State<KnowYourStuffScreen> createState() => _KnowYourStuffScreenState();
}

class _KnowYourStuffScreenState extends State<KnowYourStuffScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = FirestoreService().getKnowYourStuffSections();
    registerPageDiagnostics('Know Your Stuff', knowYourStuffDiagnostics());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: AppColors.stone,
              padding: const EdgeInsets.fromLTRB(4, 12, 16, 20),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
                  const Text('Know Your Stuff', style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white)),
                  const Spacer(),
                  const ProfileMenuButton(embedded: true),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  // Never show a blank screen: fall back to the original
                  // built-in content on any read error, and whenever
                  // nothing's been seeded into Firestore yet.
                  final List<Map<String, dynamic>> sections =
                      (snap.hasError || (snap.data?.isEmpty ?? true)) ? knowYourStuffDefaultSections : snap.data!;
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Text(
                          'A few of the basics every Catholic - new or lifelong - can find useful: prayers worth knowing by heart, '
                          'what things in church mean, and how to carry yourself at Mass. Tap a topic to open it.',
                          style: TextStyle(fontSize: 13, color: Colors.black54, height: 1.4),
                        ),
                      ),
                      for (final section in sections) ...[
                        _KnowYourStuffCard(section: section),
                        const SizedBox(height: 12),
                      ],
                    ],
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

IconData knowYourStuffIconFor(String? key) {
  switch (key) {
    case 'heart':
      return Icons.favorite_border;
    case 'church':
      return Icons.church_outlined;
    case 'checklist':
      return Icons.checklist_rtl;
    case 'book':
      return Icons.auto_stories;
    default:
      return Icons.article_outlined;
  }
}

class _KnowYourStuffCard extends StatelessWidget {
  final Map<String, dynamic> section;
  const _KnowYourStuffCard({required this.section});

  @override
  Widget build(BuildContext context) {
    final blocks = parseKnowYourStuffBody((section['body'] ?? '').toString());
    return Card(
      child: ExpansionTile(
        leading: Icon(knowYourStuffIconFor(section['icon'] as String?), color: AppColors.brass),
        title: Text(section['title'] ?? '', style: const TextStyle(fontFamily: appSerif, fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: Text(section['subtitle'] ?? '', style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final block in blocks) _KnowYourStuffBlockView(block: block),
        ],
      ),
    );
  }
}

class _KnowYourStuffBlockView extends StatelessWidget {
  final KnowYourStuffBlock block;
  const _KnowYourStuffBlockView({required this.block});

  @override
  Widget build(BuildContext context) {
    switch (block.type) {
      case KnowYourStuffBlockType.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            block.text ?? '',
            style: const TextStyle(fontFamily: appSerif, fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.stoneDark),
          ),
        );
      case KnowYourStuffBlockType.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(block.text ?? '', style: const TextStyle(fontSize: 13, height: 1.5)),
        );
      case KnowYourStuffBlockType.bullets:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final bullet in block.bullets ?? const <String>[])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  ', style: TextStyle(fontSize: 13)),
                    Expanded(child: Text(bullet, style: const TextStyle(fontSize: 13, height: 1.45))),
                  ],
                ),
              ),
          ],
        );
    }
  }
}

// Entry point to this screen - added 2026-12-03 at the project owner's own
// request, placed here under Readings per his own answer ("A new section
// under Readings") rather than as a new bottom-nav tab.
class KnowYourStuffBanner extends StatelessWidget {
  const KnowYourStuffBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KnowYourStuffScreen())),
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.auto_stories, color: AppColors.brass, size: 22),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Know Your Stuff', style: TextStyle(fontFamily: appSerif, fontSize: 15, fontWeight: FontWeight.w600)),
                    SizedBox(height: 2),
                    Text(
                      'Prayers to memorise, a tour of the church, and Mass etiquette.',
                      style: TextStyle(fontSize: 11.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: Colors.black38),
            ],
          ),
        ),
      ),
    );
  }
}
