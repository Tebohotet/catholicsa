import 'package:flutter/material.dart';
import 'super_admin_panel_screen.dart';
import '../widgets/super_admin_menu_widgets.dart';
import '../theme/app_theme.dart';
import '../widgets/app_page_header.dart';
import '../providers/page_help_menu.dart';

class SuperAdminDesignerScreen extends StatelessWidget {
  const SuperAdminDesignerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppPageHeader(title: 'Designer', subtitle: 'Branding, colours, and app-wide design tokens.'),
            const PageHelpMenuRegistrar(pageName: 'Designer', items: [], summary: 'Branding, colours, and app-wide design tokens.'),
            Expanded(
              child: CenteredContent(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AdminMenuCard(
                    icon: Icons.palette_outlined,
                    title: 'Design Tokens',
                    subtitle: 'Corner radius and accent colour for the app\'s default theme.',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSectionHost(title: 'Design Tokens', child: DesignTokensSection()))),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.badge_outlined,
                    title: 'App Branding',
                    subtitle: 'App name and description shown throughout the app.',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSectionHost(title: 'App Branding', child: BrandingSection()))),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.dashboard_customize_outlined,
                    title: 'Custom Pages',
                    subtitle: 'Server-driven pages assembled from blocks - no app update needed to publish one.',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSectionHost(title: 'Custom Pages', child: CustomPagesSection()))),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.auto_stories_outlined,
                    title: 'Know Your Stuff',
                    subtitle: 'Prayers, a church tour, and Mass etiquette, shown under Readings.',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSectionHost(title: 'Know Your Stuff', child: KnowYourStuffAdminSection()))),
                  ),
                ],
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}