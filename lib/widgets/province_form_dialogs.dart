import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';

/// "Edit this province" - 2026-12-23, project owner's own ask ("I want to
/// be able add the banner for the parish, So please have that option even
/// on parish page. Province, country also have a[n] open to add a banner
/// like a church"). Province already has a full rename/country-reassign
/// edit flow (ProvinceManagementSection._editProvince, reached via Super
/// Admin -> Directory), but nothing reachable from the province's own
/// page - same gap Parish had before showParishFormDialog was pulled out
/// of the Admin Panel into its own standalone, page-reachable dialog (see
/// that file's own doc comment). This is the same move one level up:
/// name + the same photo-picker/live-preview/darken-slider block
/// showParishFormDialog/showChurchFormDialog already have, reachable
/// directly from ProvinceDetailScreen's own "Edit this province" button
/// instead of only from the separate Directory screen. Deliberately
/// doesn't touch countryId - that reassignment stays the Directory
/// screen's own job, not duplicated here.
Future<void> showProvinceFormDialog(
  BuildContext context, {
  required Map<String, dynamic> province,
  required VoidCallback onSaved,
}) async {
  final nameCtrl = TextEditingController(text: province['name'] ?? '');
  XFile? pickedPhoto;
  Uint8List? pickedPhotoBytes;
  final existingPhotoUrl = province['photoUrl'] as String?;
  double overlayOpacity = (province['photoOverlayOpacity'] as num?)?.toDouble() ?? 0.35;
  bool saving = false;

  await showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: const Text('Edit Province', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: GestureDetector(
                  onTap: () async {
                    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
                    if (picked == null) return;
                    final bytes = await picked.readAsBytes();
                    setDialogState(() {
                      pickedPhoto = picked;
                      pickedPhotoBytes = bytes;
                    });
                  },
                  child: Container(
                    width: 96, height: 96,
                    decoration: BoxDecoration(
                      color: AppColors.paperDark,
                      borderRadius: BorderRadius.circular(12),
                      image: pickedPhotoBytes != null
                          ? DecorationImage(image: MemoryImage(pickedPhotoBytes!), fit: BoxFit.cover)
                          : (existingPhotoUrl != null ? DecorationImage(image: NetworkImage(existingPhotoUrl), fit: BoxFit.cover) : null),
                    ),
                    child: (pickedPhotoBytes == null && existingPhotoUrl == null)
                        ? const Icon(Icons.add_a_photo_outlined, color: AppColors.stone)
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              alignment: Alignment.bottomCenter,
                              color: Colors.black.withValues(alpha: overlayOpacity),
                              padding: const EdgeInsets.only(bottom: 4),
                              child: const Text('Aa', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                            ),
                          ),
                  ),
                ),
              ),
              const Center(child: Padding(padding: EdgeInsets.only(top: 4, bottom: 10), child: Text('Tap to add/change banner photo (optional)', style: TextStyle(fontSize: 11, color: Colors.black45)))),
              if (pickedPhotoBytes != null || existingPhotoUrl != null) ...[
                const Text('Darken photo (so the title text stays readable)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                Slider(
                  value: overlayOpacity,
                  min: 0.0, max: 0.7, divisions: 14,
                  activeColor: AppColors.brass,
                  label: '${(overlayOpacity * 100).round()}%',
                  onChanged: (v) => setDialogState(() => overlayOpacity = v),
                ),
                const SizedBox(height: 6),
              ],
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Province name')),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'To move this province to a different country, use Super Admin -> Directory -> Provinces instead.',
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
                await FirestoreService().updateProvince(
                  province['id'] as String,
                  nameCtrl.text.trim(),
                  countryId: province['countryId'] as String?,
                  photoOverlayOpacity: overlayOpacity,
                );
                if (pickedPhoto != null) {
                  await FirestoreService().setProvincePhoto(provinceId: province['id'] as String, file: pickedPhoto!);
                }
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
