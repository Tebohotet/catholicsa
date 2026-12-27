import 'package:flutter/material.dart';
import 'super_admin_panel_screen.dart';
import '../widgets/super_admin_menu_widgets.dart';
import '../theme/app_theme.dart';
import '../widgets/app_page_header.dart';
import '../providers/page_help_menu.dart';

class SuperAdminDevelopmentScreen extends StatelessWidget {
  const SuperAdminDevelopmentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppPageHeader(title: 'Development', subtitle: 'Developer-only tools and flags.'),
            const PageHelpMenuRegistrar(pageName: 'Development', items: [], summary: 'Developer-only tools and flags.'),
            Expanded(
              child: CenteredContent(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AdminMenuCard(
                    icon: Icons.flag_outlined,
                    title: 'Dev Flags',
                    subtitle: 'Off / Preview / Live gating for features not ready for everyone yet.',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSectionHost(title: 'Dev Flags', child: DevFlagsSection()))),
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