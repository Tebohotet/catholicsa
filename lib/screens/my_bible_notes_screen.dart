import 'package:flutter/material.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import '../widgets/profile_menu_button.dart';
import '../providers/page_diagnostics_provider.dart';
import '../diagnostics/page_registry.dart';
import 'bible_screen.dart';

/// Lists every verse the signed-in user has highlighted and/or added a
/// note to - same "My Bible Bookmarks" pattern (owner-only personal
/// data, tap through to the real chapter). Project owner's own ask:
/// "make notes with the bible verses as they write" - this is where
/// those notes can be found again afterwards.
class MyBibleNotesScreen extends StatefulWidget {
  const MyBibleNotesScreen({super.key});

  @override
  State<MyBibleNotesScreen> createState() => _MyBibleNotesScreenState();
}

class _MyBibleNotesScreenState extends State<MyBibleNotesScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = FirestoreService().getMyBibleVerseNotes();
    registerPageDiagnostics('My Bible Notes', myBibleNotesDiagnostics());
  }

  void _refresh() => setState(() { _future = FirestoreService().getMyBibleVerseNotes(); });

  static const Map<String, Color> _highlightColors = {
    'yellow': Color(0xFFFCE588),
    'green': Color(0xFFBCE0C6),
    'blue': Color(0xFFBFD7EA),
    'pink': Color(0xFFF3C6D8),
  };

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
                  const Text('My Bible Notes', style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white)),
                  const Spacer(),
                  const ProfileMenuButton(embedded: true),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  final notes = snap.data ?? [];
                  if (notes.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No highlights or notes yet - long-press any verse while reading to add one.', style: TextStyle(color: Colors.black45)),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: notes.length,
                    itemBuilder: (context, i) {
                      final n = notes[i];
                      final color = _highlightColors[n['highlightColor']];
                      final noteText = n['noteText'] as String?;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.paperDark,
                          border: color != null ? Border(left: BorderSide(color: color, width: 5)) : null,
                        ),
                        child: InkWell(
                          onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(
                              builder: (_) => BibleScreen(citation: '${n['bookName']} ${n['chapter']}:${n['verse']}', label: 'My Notes'),
                            ));
                            _refresh();
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${n['bookName'] ?? ''} ${n['chapter']}:${n['verse']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                              if (noteText != null && noteText.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(noteText, style: const TextStyle(fontSize: 13, color: Colors.black87)),
                              ],
                            ],
                          ),
                        ),
                      );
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
