import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';

/// The round icon shown on Parish/Diocese/Province/Country (2026-12-24,
/// project owner's own ask: "Add a Image round for the parish to country
/// like the church to make it look the same, and make it clickable fo
/// users to see and admin to change, if different to the banner"). One
/// definition, reused at every level, same reasoning as
/// ParentBreadcrumbBadge's own doc comment - a hand-copied version of this
/// at each level would drift the same way the old header did.
///
/// Three-way fallback, in order: [iconUrl] (a separate image, set here -
/// never the banner) -> [bannerUrl] (the existing full-width banner photo,
/// cropped round, "use the banner photo for now if it exists" - the
/// project owner's own words) -> [fallbackIcon] (a generic type icon,
/// "if not put what we can to have it look the same" - matching Church's
/// own existing building-type icon fallback).
///
/// Tap behaviour: an admin (`canManage: true`) always taps straight into
/// the image picker, even with nothing set yet, to ADD one - [onPicked] is
/// handed the picked file and is responsible for uploading it and
/// persisting the result (see each screen's own call site). Anyone else
/// taps to see whatever image is actually showing full-size - a plain
/// Icon (nothing picked, nothing banner-cropped) isn't a real image, so it
/// isn't tappable for a visitor.
class RoundEntityIcon extends StatelessWidget {
  final String? iconUrl;
  final String? bannerUrl;
  final IconData fallbackIcon;
  final bool canManage;
  final double size;
  final Future<void> Function(XFile file)? onPicked;
  const RoundEntityIcon({
    super.key,
    required this.iconUrl,
    required this.bannerUrl,
    required this.fallbackIcon,
    required this.canManage,
    this.onPicked,
    this.size = 44,
  });

  String? get _displayUrl => iconUrl ?? bannerUrl;

  Future<void> _handleTap(BuildContext context) async {
    if (canManage) {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
      if (picked != null && onPicked != null) await onPicked!(picked);
      return;
    }
    final url = _displayUrl;
    if (url == null) return;
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) => GestureDetector(
        onTap: () => Navigator.pop(dialogContext),
        child: Material(
          color: Colors.transparent,
          child: Center(
            child: InteractiveViewer(
              child: Image.network(url, errorBuilder: (_, __, ___) => Icon(fallbackIcon, color: Colors.white54, size: 80)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = _displayUrl;
    final tappable = canManage || url != null;
    return GestureDetector(
      onTap: tappable ? () => _handleTap(context) : null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.paperDark,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.brass, width: 2),
        ),
        child: ClipOval(
          child: url != null
              ? Image.network(
                  url,
                  fit: BoxFit.cover,
                  width: size,
                  height: size,
                  errorBuilder: (_, __, ___) => Icon(fallbackIcon, color: AppColors.stone, size: size * 0.43),
                )
              : Icon(fallbackIcon, color: AppColors.stone, size: size * 0.43),
        ),
      ),
    );
  }
}
