// Finding things again: dashboard cards and filters, the notification inbox, search, the asset list and rooms.
import 'package:docsbuddy/features/dashboard/presentation/widgets/dashboard_widgets.dart';
import 'package:docsbuddy/features/reminders/domain/reminder_filters.dart';
import 'package:docsbuddy/routing/app_routes.dart';
import 'package:flutter/material.dart';

import '../support/backends.dart';
import '../support/harness.dart';

/// Reminder-list rows are identified by their asset name.
const _bike = 'Royal Enfield Classic';
const _fridge = 'Samsung 340L Fridge';
const _phone = 'iPhone 15 Pro';

void browseFlows() {
  group('dashboard', () {
    appTest('each stat card opens the reminders it counts', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final expected = {
        ReminderFilter.active: {_bike: 2, _fridge: 1, _phone: 1},
        ReminderFilter.secured: {_fridge: 1},
        ReminderFilter.soon: {_bike: 2},
        ReminderFilter.expired: {_phone: 1},
      };
      for (final MapEntry(key: filter, value: rows) in expected.entries) {
        final card = find.byWidgetPredicate((w) => w is StatCard && w.filter == filter);
        final count = rows.values.fold(0, (a, b) => a + b);
        await ui.reveal(card);
        expect(find.descendant(of: card, matching: find.text('$count')), findsOneWidget, reason: filter.name);
        await ui.tap(card);
        expect(ui.location, AppRoutes.remindersPattern);
        for (final name in [_bike, _fridge, _phone]) {
          expect(find.text(name), findsNWidgets(rows[name] ?? 0), reason: '${filter.name}: $name');
        }
        await ui.back();
      }
    });

    appTest('filter by type and group by asset', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;

      await ui.tapIcon(Icons.tune);
      await ui.tap(find.widgetWithText(FilterChip, l.kindWarranty));
      await ui.tapText(l.commonApply);
      expect(find.byType(UpcomingReminderTile), findsOneWidget);

      await ui.tapIcon(Icons.tune);
      await ui.tapText(l.commonClear);
      await ui.tapText(l.commonApply);

      await ui.tapIcon(Icons.layers_outlined);
      await ui.tap(find.widgetWithText(CheckedPopupMenuItem<bool>, l.dashboardGroupAsset));
      await ui.reveal(find.byType(AssetGroupCard));
      expect(find.byType(UpcomingReminderTile), findsNothing);

      await ui.tap(find.byType(AssetGroupCard));
      expect(ui.location, AppRoutes.assetPattern);
    });

    appTest('the bell lists overdue and upcoming reminders', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tapIcon(Icons.notifications_none);
      expect(ui.location, AppRoutes.notifications);
      expect(find.text(l.inboxOverdue.toUpperCase()), findsOneWidget);
      expect(find.text(l.inboxComingUp.toUpperCase()), findsOneWidget);
      await ui.tapText('$_phone — AppleCare');
      expect(ui.location, AppRoutes.assetPattern);
    });

    final counting = CountingCatalog();
    appTest('the lists are read again when the app comes back to the front', (tester, app) async {
      await app.launchSignedIn(tester);
      final before = counting.reads;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(counting.reads, greaterThan(before), reason: 'a phone left open overnight would still say "3 days left"');
    }, create: () => E2EApp(catalog: counting));

    appTest('tapping a reminder notification opens its asset', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final fridge = (await app.query(tester, app.catalog.assets)).singleWhere((a) => a.name == _fridge);
      final alert = app.notifications.scheduled.last.firstWhere((a) => a.payload == 'asset/${fridge.id}');
      expect(alert.title, contains(_fridge));

      app.notifications.tapped.add(alert.payload);
      await ui.idle();
      expect(ui.location, AppRoutes.assetPattern);
      expect(find.text(_fridge), findsWidgets);
    });

    appTest('tapping a push notification opens its asset', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final asset = (await app.query(tester, app.catalog.assets)).first;

      app.push.tapped.add('asset/${asset.id}');
      await ui.idle();

      expect(ui.location, AppRoutes.assetPattern);
      expect(find.text(asset.name), findsWidgets);
    });

    appTest('an app started by tapping a push notification opens its asset', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final asset = (await app.query(tester, app.catalog.assets)).first;

      app.push.launchedBy = 'asset/${asset.id}';
      await app.relaunch(tester);

      expect(ui.location, AppRoutes.assetPattern);
      expect(find.text(asset.name), findsWidgets);
    });

    appTest('a push from another family member refreshes the lists', (tester, app) async {
      app.push.available = true;
      app.push.currentToken = 'token-1';
      final ui = await app.launchSignedIn(tester);
      final asset = (await app.query(tester, app.catalog.assets)).first;
      // Someone else deletes an asset, then the silent push arrives.
      await app.query(tester, () => app.catalog.deleteAsset(asset.id));
      await ui.tab(AppTab.assets);
      expect(find.text(asset.name), findsOneWidget, reason: 'not refreshed yet');
      app.push.changes.add(null);
      await ui.idle();
      expect(find.text(asset.name), findsNothing);
    });
  });

  group('search', () {
    appTest('global search finds assets, serials and policy numbers', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tapIcon(Icons.search);
      expect(find.text(l.catalogSearchEmpty), findsOneWidget);

      await ui.enter(ui.hinted(l.catalogSearchHint), 'ACKO-2W');
      await ui.idle();
      expect(find.text('$_bike — Insurance'), findsOneWidget);

      await ui.enter(ui.hinted(l.catalogSearchHint), 'RT34K');
      await ui.idle();
      expect(find.text(_fridge), findsOneWidget);

      await ui.enter(ui.hinted(l.catalogSearchHint), 'zzzz');
      await ui.idle();
      expect(find.text(l.commonNoMatches), findsOneWidget);
    });

    appTest('the Assets tab filters as you type', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.tab(AppTab.assets);
      await ui.enter(ui.hinted(ui.l.catalogSearchAppliance), 'iphone');
      await ui.idle();
      expect(find.text(_phone), findsOneWidget);
      expect(find.text(_fridge), findsNothing);
    });
  });

  group('rooms', () {
    appTest('create, photograph, add an appliance there, reorder', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.rooms);

      // The inline composer.
      await ui.enter(ui.hinted(l.catalogAddNewRoom), 'Balcony');
      await ui.tapIcon(Icons.add_circle_outline);
      await ui.reveal(find.text('Balcony'));

      // The sheet behind the + button, with a photo.
      await ui.tap(find.byType(FloatingActionButton));
      await ui.tapText(l.catalogAddRoomPhotoLong);
      await ui.tapText('Choose from gallery');
      await ui.enter(ui.hinted(l.catalogRoomNameHint), 'Attic');
      await ui.press(l.catalogCreateRoom);
      var rooms = await app.query(tester, app.catalog.locations);
      expect(rooms.singleWhere((r) => r.name == 'Attic').imageUrl, isNotNull);

      // Open it. (Renaming is covered by BUG-02 in known_issues.dart.)
      await ui.tapText('Attic');
      expect(ui.location, AppRoutes.roomPattern);

      // "Add here" carries the room into the new asset.
      await ui.tapText(l.catalogAddHere);
      await ui.tapText('Air Purifier');
      await ui.enter(ui.field(l.catalogName), 'Attic purifier');
      await ui.press(l.catalogSaveAsset);
      expect(ui.location, AppRoutes.roomPattern);
      await ui.reveal(find.text('Attic purifier'));
      await ui.back();

      // Drag the first room below the second.
      final before = (await app.query(tester, app.catalog.locations)).map((r) => r.name).toList();
      await tester.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, 800), warnIfMissed: false);
      await ui.idle();
      await ui.drag(find.text(before.first), const Offset(0, 260));
      rooms = await app.query(tester, app.catalog.locations);
      expect(rooms.map((r) => r.name).toList(), isNot(before));
      expect(rooms.map((r) => r.name), unorderedEquals(before));
    });

    appTest('delete a room: cancel first, then its things stay with no room', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      final before = await app.query(tester, app.catalog.assets);
      final room = before.firstWhere((a) => a.locationName != null);
      final inRoom = before.where((a) => a.locationName == room.locationName).map((a) => a.name).toList();
      await ui.tab(AppTab.rooms);
      await ui.tapText(room.locationName!);

      await ui.tap(find.byTooltip(l.commonDelete));
      await ui.tapText(l.commonCancel);
      expect(ui.location, AppRoutes.roomPattern);

      await ui.tap(find.byTooltip(l.commonDelete));
      expect(find.text(l.catalogDeleteRoomTitle), findsOneWidget);
      await ui.tapText(l.commonDelete);
      expect(ui.location, isNot(AppRoutes.roomPattern));

      final rooms = await app.query(tester, app.catalog.locations);
      expect(rooms.map((r) => r.name), isNot(contains(room.locationName)));
      final after = await app.query(tester, app.catalog.assets);
      for (final name in inRoom) {
        expect(after.singleWhere((a) => a.name == name).locationName, isNull);
      }
    });
  });
}
