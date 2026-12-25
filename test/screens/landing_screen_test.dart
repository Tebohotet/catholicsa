import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:catholicsa/screens/landing_screen.dart';
import 'package:catholicsa/providers/page_header.dart';
import 'package:catholicsa/widgets/app_page_header.dart';

void main() {
  group('LandingScreen', () {
    // 2026-12-25 fix - this test predates the 2026-12-24 header-hoisting
    // migration (see landing_screen.dart's own doc comment on its
    // PageHeaderRegistrar): "About Us" moved out of this screen's own
    // body into the shared currentPageHeader slot, which only HomeShell
    // actually paints (above the rails) - PageHeaderRegistrar itself
    // renders nothing (SizedBox.shrink()). Pumping bare LandingScreen
    // with no HomeShell around it, like this test does, means
    // find.text('About Us') can never find anything any more - not a
    // regression in the screen, just this test never being updated for
    // that migration. Checking the registered header's own content
    // directly instead of what paints, so this test doesn't need to drag
    // in all of HomeShell just to prove this screen offers the right title.
    testWidgets('shows the About Us content', (tester) async {
      currentPageHeader.value = null;
      await tester.pumpWidget(MaterialApp(
        home: LandingScreen(onContinue: () {}),
      ));
      await tester.pump(); // let PageHeaderRegistrar's postFrameCallback register the header
      final header = currentPageHeader.value;
      expect(header, isA<AppPageHeader>());
      expect((header as AppPageHeader).title, 'About Us');
      expect(find.text(LandingScreen.intro), findsOneWidget);
      expect(find.text(LandingScreen.features.first), findsOneWidget);
    });

    // LandingScreen itself stopped deciding what comes next once real
    // routing (go_router) landed - that's app.dart's job now (just
    // going to '/map' unconditionally, since the old '/onboarding'
    // carousel was removed 2026-11-28). This screen's only remaining
    // job is to call onContinue - tested here as exactly that, not by
    // checking what widget shows up afterward.
    testWidgets('Continue calls onContinue', (tester) async {
      var called = false;
      await tester.pumpWidget(MaterialApp(
        home: LandingScreen(onContinue: () => called = true),
      ));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(called, isTrue);
    });
  });
}
