import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/super_admin_menu_widgets.dart';
import '../theme/app_theme.dart';
import '../widgets/app_page_header.dart';
import '../providers/page_help_menu.dart';

/// The real landing menu for Super Admin - focused categories instead
/// of one long scroll through seventeen sections. Role grants/revokes
/// (the existing Super Admin - Roles screen) stay reachable from here
/// too, since granting a Super Admin/Developer role is a distinct,
/// highest-stakes action from everything else on this hub. Directory
/// and Audit Log were the last two sections still only reachable by
/// scrolling that old Roles screen rather than having a focused home of
/// their own - added here for the same reason System/Store/Designer
/// already had one.
class SuperAdminHubScreen extends StatelessWidget {
  const SuperAdminHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppPageHeader(title: 'Super Admin', subtitle: 'Tools for managing the whole app.'),
            const PageHelpMenuRegistrar(pageName: 'Super Admin', items: [], summary: 'Tools for managing the whole app.'),
            Expanded(
              child: CenteredContent(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // 2026-12-27: all 8 of these used to be Navigator.push(MaterialPageRoute(...))
                  // too, despite app.dart already having a real GoRoute for each one
                  // (/super-admin/users etc.) - so visiting via this hub never touched
                  // the address bar/browser history, only a typed/bookmarked URL did.
                  // context.push for all of them now, same as the 4 below.
                  AdminMenuCard(
                    icon: Icons.people_outline,
                    title: 'Users',
                    subtitle: 'Search any user, edit their profile, and see every parish they administer.',
                    onTap: () => context.push('/super-admin/users'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'Roles',
                    subtitle: 'Grant or revoke Super Admin, Developer, Designer, and Auditor access.',
                    onTap: () => context.push('/super-admin/roles'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.public,
                    title: 'System',
                    subtitle: 'Saints, Bible, Cross-References, Liturgical Readings, Feast Calendar.',
                    onTap: () => context.push('/super-admin/system'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.storefront_outlined,
                    title: 'Store',
                    subtitle: 'Marketplace fee, item groups, deliveries, and payments.',
                    onTap: () => context.push('/super-admin/store'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.code,
                    title: 'Development',
                    subtitle: 'Dev flags - features gated to Off, Preview, or Live.',
                    onTap: () => context.push('/super-admin/development'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.brush_outlined,
                    title: 'Designer',
                    subtitle: 'Design tokens, app branding, and custom pages.',
                    onTap: () => context.push('/super-admin/designer'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.map_outlined,
                    title: 'Directory',
                    subtitle: 'Countries and Provinces - the top of the administrative hierarchy.',
                    onTap: () => context.push('/super-admin/directory'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.church,
                    title: 'Parishes & Churches',
                    subtitle: 'Jump straight into any parish\'s Admin Panel - turn a parish/church on for public Browse/Map, Mass times, Confession Bookings, Mass Intentions.',
                    onTap: () => context.push('/super-admin/parishes'),
                  ),
                  const SizedBox(height: 8),
                  // 2026-12-27: these 4 used to be Navigator.push(MaterialPageRoute(...))
                  // with no URL of their own - see developer-site/design/page-standard.md's
                  // own "known gap" callout. Real GoRoutes now (app.dart), same as every
                  // other tile on this hub - context.push so the address bar/back button/
                  // deep link all work the same way the rest of the app already does.
                  AdminMenuCard(
                    icon: Icons.history,
                    title: 'Audit Log',
                    subtitle: 'Read-only record of every Super Admin / Developer / Designer / Auditor role grant and revoke.',
                    onTap: () => context.push('/super-admin/audit-log'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.bug_report_outlined,
                    title: 'Logs',
                    subtitle: 'Every crash and error the app itself caught, signed in or not - the project owner\'s own "just go to the logs and see if all went well" ask.',
                    onTap: () => context.push('/super-admin/logs'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.security,
                    title: 'Security',
                    subtitle: 'Every sign-in, failed sign-in and sign-out, plus who is on the site right now (signed in or not) and on which page - the project owner\'s own "so that I can easy spot brut force" ask.',
                    onTap: () => context.push('/super-admin/security'),
                  ),
                  const SizedBox(height: 8),
                  AdminMenuCard(
                    icon: Icons.dashboard_customize_outlined,
                    title: 'Developer Hub',
                    subtitle: 'The progress log, live GitHub build/PR status, and your own notes and priority flags - the project owner\'s own "something like ClickUp, but for the app" ask.',
                    onTap: () => context.push('/super-admin/developer-hub'),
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