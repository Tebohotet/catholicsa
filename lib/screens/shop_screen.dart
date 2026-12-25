import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import '../widgets/hierarchy_summary_sections.dart';
import '../widgets/app_page_header.dart';
import '../providers/page_diagnostics_provider.dart';
import '../diagnostics/page_registry.dart';
import '../providers/page_help_menu.dart';
import '../widgets/page_help_content.dart';

/// Browses the marketplace across every parish, not just one church's
/// page. Reuses getNationalProducts() and ProductsSummarySection - the
/// same rollup already powering the national Marketplace section on the
/// Browse screen - rather than building a second version of the same
/// listing logic. Search (typed, scoped) is one tap away via the
/// existing SearchScreen, deep-linked straight to its Store tab.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = FirestoreService().getNationalProducts();
    registerPageDiagnostics('Shop', shopDiagnostics());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PageHelpMenuRegistrar(
              tabIndex: null,
              pageName: 'Shop',
              items: [],
              summary: shopHelpSummary,
              docsUrl: shopHelpDocsUrl,
            ),
            // 2026-12-14: moved to the shared AppPageHeader - this screen
            // previously had neither a back button nor a way to reach the
            // profile menu at all, a real gap this fixes rather than just
            // a style change. The search icon moves into `actions`.
            AppPageHeader(
              title: 'Shop',
              subtitle: 'Browse items for sale across every parish.',
              actions: [
                IconButton(
                  icon: const Icon(Icons.search, color: Colors.white),
                  tooltip: 'Search the marketplace',
                  // Real URL (2026-12-20) - app.dart's '/search' route now
                  // reads this same 'tab' query parameter.
                  onPressed: () => context.push('/search?tab=products'),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                'Listed for sale across parishes nationwide - tap Search to narrow it down.',
                style: TextStyle(fontSize: 11, color: Colors.black45),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CenteredContent(
                  child: SingleChildScrollView(
                    child: ProductsSummarySection(future: _future, tagKey: 'provinceName'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}