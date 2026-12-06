import 'package:flutter/material.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import 'admin_crud_section.dart';
import 'super_admin_menu_widgets.dart';

/// Add/edit/delete UI for the three "shared" content types that cascade
/// down to every church under a Parish, Diocese, or Province, instead of
/// needing to be re-added separately on each one - project owner's own
/// ask (2026-12-06): "I need to edit things per parish and per church,
/// like in a hierarchy kinder way, if the province has a prayer, it
/// shows in all the churches under that province... Lesotho has prayers
/// in Sesotho, I do not have to add them in every church." See
/// `shared_content_service.dart` for how this actually reaches each
/// church's own page.
///
/// One instance of this covers all three content types for one level -
/// embedded directly in AdminPanelScreen for the Parish level (where
/// `_canManage` already gates it), and reached via a "Manage shared
/// content" button on DioceseDetailScreen/ProvinceDetailScreen (gated by
/// `AuthService.isSuperAdminOrDeveloper`, since there's no Diocese/
/// Province-level admin role in this app).
class SharedContentAdminSection extends StatelessWidget {
  final String level; // 'parish' | 'diocese' | 'province'
  final String levelId;
  const SharedContentAdminSection({super.key, required this.level, required this.levelId});

  @override
  Widget build(BuildContext context) {
    final levelLabel = level == 'parish' ? 'parish' : level == 'diocese' ? 'diocese' : 'province';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Anything added here shows automatically on every church under this $levelLabel - no need to add it again on each one.',
          style: const TextStyle(fontSize: 12, color: Colors.black54, fontStyle: FontStyle.italic),
        ),
        const SizedBox(height: 16),
        const SectionLabel(numeral: 'I', title: 'Shared Prayers'),
        GenericAdminCrudSection(
          spec: AdminCollectionSpec(
            title: 'Shared Prayer',
            icon: Icons.volunteer_activism_outlined,
            fields: const [
              AdminFieldSpec(key: 'title', label: 'Title', required: true, hint: 'e.g. Thapelo ea Morena'),
              AdminFieldSpec(key: 'language', label: 'Language', type: AdminFieldType.dropdown, options: ['EN', 'AF', 'ST'], defaultValue: 'EN'),
              AdminFieldSpec(key: 'text', label: 'Prayer text', type: AdminFieldType.multiline, required: true),
            ],
            titleBuilder: (p) => p['title'] ?? '',
            subtitleBuilder: (p) => p['language'] ?? 'EN',
            fetchAll: () => FirestoreService().getSharedPrayers(level, levelId),
            onAdd: (data) => FirestoreService().addSharedPrayer(level: level, levelId: levelId, title: data['title'], text: data['text'], language: data['language'] ?? 'EN'),
            onEdit: (id, data) => FirestoreService().updateSharedPrayer(level, levelId, id, data),
            onDelete: (id) => FirestoreService().deleteSharedPrayer(level, levelId, id),
            idOf: (p) => p['id'],
          ),
        ),
        const SizedBox(height: 24),
        const SectionLabel(numeral: 'II', title: 'Shared Notices'),
        GenericAdminCrudSection(
          spec: AdminCollectionSpec(
            title: 'Shared Notice',
            icon: Icons.campaign_outlined,
            fields: const [
              AdminFieldSpec(key: 'title', label: 'Title', required: true),
              AdminFieldSpec(key: 'body', label: 'Notice text', type: AdminFieldType.multiline, required: true),
            ],
            titleBuilder: (n) => n['title'] ?? '',
            subtitleBuilder: (n) => (n['body'] ?? '').toString(),
            fetchAll: () => FirestoreService().getSharedNotices(level, levelId),
            onAdd: (data) => FirestoreService().addSharedNotice(level: level, levelId: levelId, title: data['title'], body: data['body']),
            onEdit: (id, data) => FirestoreService().updateSharedNotice(level, levelId, id, data),
            onDelete: (id) => FirestoreService().deleteSharedNotice(level, levelId, id),
            idOf: (n) => n['id'],
          ),
        ),
        const SizedBox(height: 24),
        const SectionLabel(numeral: 'III', title: 'Shared Devotions'),
        GenericAdminCrudSection(
          spec: AdminCollectionSpec(
            title: 'Shared Devotion',
            icon: Icons.watch_later_outlined,
            fields: const [
              AdminFieldSpec(key: 'name', label: 'Name', required: true, hint: 'e.g. Perpetual Novena'),
              AdminFieldSpec(key: 'dayOfWeek', label: 'Day of week', type: AdminFieldType.dropdown, options: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'], defaultValue: 'Monday'),
              AdminFieldSpec(key: 'time', label: 'Time (24h, e.g. 18:00)', required: true),
            ],
            titleBuilder: (d) => d['name'] ?? '',
            subtitleBuilder: (d) => '${d['dayOfWeek'] ?? ''} ${d['time'] ?? ''}',
            fetchAll: () => FirestoreService().getSharedDevotions(level, levelId),
            onAdd: (data) => FirestoreService().addSharedDevotion(level: level, levelId: levelId, name: data['name'], dayOfWeek: data['dayOfWeek'] ?? 'Monday', time: data['time']),
            onEdit: (id, data) => FirestoreService().updateSharedDevotion(level, levelId, id, data),
            onDelete: (id) => FirestoreService().deleteSharedDevotion(level, levelId, id),
            idOf: (d) => d['id'],
          ),
        ),
      ],
    );
  }
}
