import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../providers/page_help_menu.dart';
import 'app_page_header.dart';

/// One consistent card style for every Super Admin sub-menu screen -
/// System, Store, Development, Designer all use this instead of each
/// defining a slightly different tile.
class AdminMenuCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const AdminMenuCard({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paperDark,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, color: AppColors.brass, size: 24),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontFamily: appSerif, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.black38),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wraps a single reused section in its own scaffold with a back arrow
/// and title, so each section gets a focused, single-purpose page
/// rather than a shared long scroll.
///
/// 2026-12-27, bringing Audit Log/Logs/Security in line with
/// developer-site/design/page-standard.md (this app's own cross-app
/// page standard - every page needs a title/description/Help content,
/// not just a URL): this used to hand-roll its own small stone header
/// with no subtitle, no profile menu, and no Help rail content - a real
/// gap, flagged in that doc rather than carried forward unfixed. Now
/// uses the one shared AppPageHeader every other page uses, and
/// registers [subtitle] as this page's Help-rail summary (the same
/// sentence already written for this section's AdminMenuCard tile on
/// the Super Admin hub, reused here rather than inventing new copy -
/// see super_admin_hub_screen.dart). [subtitle] stays optional so a
/// future caller that genuinely has nothing to say yet doesn't need to
/// invent a description - matches AppPageHeader.subtitle's own
/// nullability.
class AdminSectionHost extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  const AdminSectionHost({super.key, required this.title, this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppPageHeader(title: title, subtitle: subtitle),
            if (subtitle != null) PageHelpMenuRegistrar(pageName: title, items: const [], summary: subtitle!),
            Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)),
          ],
        ),
      ),
    );
  }
}