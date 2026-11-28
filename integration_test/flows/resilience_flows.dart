// What happens when things go wrong, and whether every screen holds up for large text, small phones and RTL.
import 'package:docsbuddy/core/l10n/l10n.dart';
import 'package:docsbuddy/routing/app_routes.dart';
import 'package:flutter/material.dart';

import '../support/backends.dart';
import '../support/harness.dart';

/// Visits every screen reachable on the seeded account. A layout overflow anywhere fails the test.
Future<void> tour(Robot ui) async {
  for (final tab in AppTab.values) {
    await ui.tab(tab);
  }
  await ui.tab(AppTab.home);
  const asset = '/asset/a_0';
  for (final path in [
    AppRoutes.appliancePickerPattern,
    AppRoutes.assetNewPattern,
    asset,
    '$asset/add-reminder',
    '/room/l_7',
    AppRoutes.search,
    AppRoutes.notifications,
    '/reminders/expired',
    AppRoutes.profile,
    AppRoutes.changePassword,
    AppRoutes.security,
    AppRoutes.familyManage,
    AppRoutes.roadmap,
  ]) {
    await ui.visit(path);
    expect(ui.router.state.uri.path, path);
    await ui.systemBack();
  }
}

void resilienceFlows() {
  appTest('a failed start-up offers a retry that works', (tester, app) async {
    var attempts = 0;
    final ui = await app.launch(tester, beforeBackend: () async {
      if (attempts++ == 0) throw StateError('keystore unavailable');
    });
    expect(find.text(ui.l.startupFailedTitle), findsOneWidget);
    expect(find.textContaining('keystore unavailable'), findsOneWidget);
    await ui.tapText(ui.l.startupRetry);
    expect(ui.location, AppRoutes.onboarding);
  });

  final blip = FlakyCatalog();
  appTest('a short outage heals itself', (tester, app) async {
    blip.readFailuresLeft = 3;
    final ui = await app.launchSignedIn(tester);
    expect(find.text(ui.l.errorNetwork), findsNothing);
    expect(find.text(ui.l.dashboardUpcoming), findsOneWidget);
  }, create: () => E2EApp(catalog: blip));

  final offline = FlakyCatalog();
  appTest('a failed save says why and keeps what was typed', (tester, app) async {
    final ui = await app.launchSignedIn(tester);
    final l = ui.l;
    offline.writesDown = true;
    await ui.tab(AppTab.assets);
    await ui.tap(find.byType(FloatingActionButton));
    await ui.tapText(l.catalogSomethingElse);
    await ui.press(l.commonNext);
    await ui.press(l.commonSkip);
    await ui.enter(ui.field(l.catalogName), 'Kettle');
    await ui.press(l.catalogSaveAsset);
    await ui.expectMessage(l.errorNetwork);
    expect(find.text('Kettle'), findsOneWidget);

    offline.writesDown = false;
    await ui.press(l.catalogSaveAsset);
    expect((await app.query(tester, app.catalog.assets)).map((a) => a.name), contains('Kettle'));
  }, create: () => E2EApp(catalog: offline));

  appTest('links to things that no longer exist show a message, not a crash', (tester, app) async {
    final ui = await app.launchSignedIn(tester);
    await ui.visit(AppRoutes.asset('gone'));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('not found'), findsWidgets);
    await ui.systemBack();
    await ui.visit(AppRoutes.room('gone'));
    expect(find.text(ui.l.catalogRoomNotFound), findsOneWidget);
  });

  group('every screen lays out', () {
    for (final (name, size, scale, language) in const [
      ('on a small phone', Size(320, 640), 1.0, 'en'),
      ('with 2× text on a small phone', Size(320, 640), 2.0, 'en'),
      ('in Arabic (right to left)', Size(360, 780), 1.3, 'ar'),
      ('in French, the longest strings', Size(320, 640), 1.3, 'fr'),
    ]) {
      testWidgets(name, (tester) async {
        usePhoneViewport(tester, logical: size);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = E2EApp();
        final ui = await app.launch(tester, prefs: {'onboarding_complete': true, 'app_language': language});
        ui.l = lookupAppLocalizations(Locale(language));
        await ui.signIn();
        await tour(ui);
        await app.close(tester);
      });
    }
  });
}
