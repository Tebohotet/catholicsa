import 'package:flutter/material.dart';
import '../models/parish.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';

/// "Edit this parish" - round 9, project owner's own ask ("URL Links and
/// ability to edit"). Parish never had an edit form at all before this -
/// FirestoreService().updateParish() already existed (added earlier for
/// name/contactPhone/contactEmail) but nothing in the app actually called
/// it, so a parish's own contact details and social links could only ever
/// be changed by editing Firestore directly. Deliberately scoped to just
/// the general fields updateParish's own rule-abiding comment already
/// covers (name, contact info, social links) - NOT featureFlags or
/// bankDetails, which already have their own narrower, priest-gated
/// screens (see firestore.rules' own comment on the parish update rule).
///
/// Same shape as showChurchFormDialog in church_form_dialogs.dart
/// (the closest existing pattern) but much smaller - a parish has no
/// photo, geopoint, or building type to edit here.
Future<void> showParishFormDialog(
  BuildContext context, {
  required Parish parish,
  required VoidCallback onSaved,
}) async {
  final nameCtrl = TextEditingController(text: parish.name);
  final phoneCtrl = TextEditingController(text: parish.contactPhone);
  final emailCtrl = TextEditingController(text: parish.contactEmail);
  final descriptionCtrl = TextEditingController(text: parish.description);
  final websiteCtrl = TextEditingController(text: parish.socialLinks['website'] ?? '');
  final facebookCtrl = TextEditingController(text: parish.socialLinks['facebook'] ?? '');
  final whatsappCtrl = TextEditingController(text: parish.socialLinks['whatsapp'] ?? '');
  bool saving = false;

  await showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: const Text('Edit Parish', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Parish name')),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Contact phone (optional)')),
              TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Contact email (optional)')),
              TextField(
                controller: descriptionCtrl,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Description (optional)', hintText: 'A short "about this parish" blurb shown on its page'),
              ),
              TextField(controller: websiteCtrl, decoration: const InputDecoration(labelText: 'Website link (optional)', hintText: 'https://...')),
              TextField(controller: facebookCtrl, decoration: const InputDecoration(labelText: 'Facebook page link (optional)', hintText: 'https://facebook.com/...')),
              TextField(controller: whatsappCtrl, decoration: const InputDecoration(labelText: 'WhatsApp link (optional)', hintText: 'https://wa.me/27...')),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  "Every church in this parish shares these automatically unless it has its own set (see each church's own Edit form).",
                  style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
            onPressed: saving ? null : () async {
              if (nameCtrl.text.trim().isEmpty) return;
              setDialogState(() => saving = true);
              try {
                await FirestoreService().updateParish(
                  parishId: parish.id,
                  name: nameCtrl.text.trim(),
                  contactPhone: phoneCtrl.text.trim(),
                  contactEmail: emailCtrl.text.trim(),
                  description: descriptionCtrl.text.trim(),
                  facebookUrl: facebookCtrl.text.trim(),
                  whatsappUrl: whatsappCtrl.text.trim(),
                  websiteUrl: websiteCtrl.text.trim(),
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                onSaved();
              } catch (e) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text('Could not save: $e')));
                  setDialogState(() => saving = false);
                }
              }
            },
            child: saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
