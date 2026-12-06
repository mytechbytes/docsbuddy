// The core job of the app: add things the family owns, keep their reminders and documents, and clear them.
import 'package:docsbuddy/features/catalog/domain/catalog_models.dart';
import 'package:docsbuddy/features/catalog/presentation/widgets/asset_form_fields.dart';
import 'package:docsbuddy/features/reminders/presentation/widgets/reminder_kind_tile.dart';
import 'package:docsbuddy/routing/app_routes.dart';
import 'package:flutter/material.dart';

import '../support/backends.dart';
import '../support/harness.dart';

/// Opens the Assets tab and then the asset called [name].
Future<void> openAsset(Robot ui, String name) async {
  await ui.tab(AppTab.assets);
  await ui.tapText(name);
  expect(ui.location, AppRoutes.assetPattern);
}

/// Chooses [value] in the ⋮ menu that [target] opens.
Future<void> chooseFromMenu(Robot ui, Finder target, String value) async {
  await ui.tap(target);
  await ui.tap(find.text(value).last);
}

Finder assetMenu() => find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.more_vert));

void assetFlows() {
  group('adding an asset', () {
    appTest('from the picker: type defaults, room, price, photo and invoice are all saved', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      app.platform.files.names = ['ac-invoice.pdf'];

      await ui.tap(find.byType(FloatingActionButton));
      expect(ui.location, AppRoutes.appliancePickerPattern);
      await ui.enter(ui.hinted(l.catalogSearchAppliance), 'air cond');
      await ui.idle();
      await ui.tapText('Air Conditioner');
      expect(ui.location, AppRoutes.assetNewPattern);

      // A photo from the camera.
      await ui.tap(find.byType(AssetPhotoPicker));
      await ui.tapText('Take photo');

      await ui.enter(ui.field(l.catalogName), 'Bedroom AC');
      await ui.tap(find.byType(DropdownButton<String?>));
      await ui.tap(find.text(l.catalogNewRoom).last);
      await ui.enter(ui.hinted(l.catalogNewRoomHint), 'Study');
      await ui.enter(ui.field(l.catalogBrand), 'Daikin');
      await ui.enter(ui.field(l.catalogSerialNo), 'DK-1001');
      await ui.enter(ui.field(l.catalogPurchasePrice), '42,500');

      await ui.tapText(l.catalogAttachInvoice);
      await ui.tapText('Browse files');
      expect(find.text('ac-invoice.pdf'), findsOneWidget);

      await ui.press(l.catalogSaveAsset);
      expect(ui.location, AppRoutes.dashboard);

      final saved = (await app.query(tester, app.catalog.assets)).singleWhere((a) => a.name == 'Bedroom AC');
      expect(saved.locationName, 'Study');
      expect(saved.brand, 'Daikin');
      expect(saved.serialNo, 'DK-1001');
      expect(saved.purchasePrice, 42500);
      expect(saved.imageUrl, isNotNull);

      final services = await app.query(tester, () => app.catalog.remindersFor(saved.id));
      expect(services.map((r) => r.label), unorderedEquals(['AMC', 'Wet Service', 'Warranty']));
      final docs = await app.query(tester, () => app.documents.forAsset(saved.id));
      expect(docs.single.title, 'ac-invoice.pdf');

      // Dashboard, notifications, the asset page and the room all pick it up.
      expect(app.notifications.scheduled.last.where((a) => a.payload == 'asset/${saved.id}'), isNotEmpty);
      await openAsset(ui, 'Bedroom AC');
      expect(find.text(l.catalogAllReminders(3)), findsOneWidget);
      await ui.reveal(find.text('ac-invoice.pdf'));
      await ui.back();
      await ui.tab(AppTab.rooms);
      await ui.reveal(find.text('Study'));
    });

    appTest('through the three-step wizard, with Back and a custom property', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;

      await ui.tab(AppTab.assets);
      await ui.tap(find.byType(FloatingActionButton));
      await ui.tapText(l.catalogSomethingElse);
      await ui.tap(find.byWidgetPredicate((w) => w is CategoryCard && w.kind == AssetCategoryKind.appliance));
      await ui.tapText(l.commonBack);
      expect(find.text(l.catalogChooseCategory), findsOneWidget);
      await ui.tap(find.byWidgetPredicate((w) => w is CategoryCard && w.kind == AssetCategoryKind.appliance));
      await ui.tapText('Television');
      // A custom type ("Others") is covered by BUG-01 in known_issues.dart.

      await ui.press(l.catalogSaveAsset);
      await ui.expectMessage(l.errorNameRequired);

      await ui.enter(ui.field(l.catalogName), 'Bosch 13 place');
      await ui.tapText(l.catalogAddProperty);
      await ui.enter(ui.hinted(l.catalogPropertyHint), 'Colour');
      await ui.enter(ui.hinted(l.catalogValueHint), 'Steel');
      await ui.press(l.catalogSaveAsset);

      final saved = (await app.query(tester, app.catalog.assets)).singleWhere((a) => a.name == 'Bosch 13 place');
      expect(saved.categoryName, 'Television');
      expect(saved.category, AssetCategoryKind.appliance);
      expect(saved.properties, {'Colour': 'Steel'});
      expect(find.text('Bosch 13 place'), findsOneWidget);
    });

    appTest('edit, then delete (cancel first, confirm second)', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await openAsset(ui, 'Samsung 340L Fridge');

      await chooseFromMenu(ui, assetMenu(), l.catalogEditAsset);
      await ui.enter(ui.field(l.catalogName), 'Kitchen fridge');
      await ui.press(l.catalogSaveChanges);
      expect(find.text('Kitchen fridge'), findsOneWidget);

      await chooseFromMenu(ui, assetMenu(), l.catalogDeleteAsset);
      await ui.tapText(l.commonCancel);
      expect(ui.location, AppRoutes.assetPattern);

      await chooseFromMenu(ui, assetMenu(), l.catalogDeleteAsset);
      await ui.tapText(l.commonDelete);
      expect(ui.location, AppRoutes.dashboard);
      expect(find.text('Kitchen fridge'), findsNothing);
      expect((await app.query(tester, app.catalog.upcomingReminders)).where((r) => r.assetName == 'Kitchen fridge'), isEmpty);
    });
  });

  group('reminders', () {
    appTest('create with attachment → view → edit → mark done → delete', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      app.platform.files.names = ['policy.pdf'];
      await openAsset(ui, 'Samsung 340L Fridge');
      final asset = (await app.query(tester, app.catalog.assets)).singleWhere((a) => a.name == 'Samsung 340L Fridge');

      await ui.tapText(l.commonAdd);
      expect(ui.location, AppRoutes.addReminderPattern);
      await ui.tap(find.byWidgetPredicate((w) => w is ReminderKindTile && w.kind == ReminderKind.insurance));
      await ui.enter(ui.field(l.reminderLabel), 'Extended cover');
      await ui.enter(ui.field(l.catalogProvider), 'Acko');
      await ui.enter(ui.field(l.reminderPolicyNo), 'POL-77');
      await ui.enter(ui.field(l.catalogCost), '1,999');
      await ui.press(l.commonNext);
      await ui.tapText(l.settingsDaysBefore(14));
      await ui.press(l.commonNext);
      await ui.tapText(l.reminderAttachDocs);
      await ui.tapText('Browse files');
      await ui.press(l.reminderSave);

      expect(ui.location, AppRoutes.assetPattern);
      var saved = (await app.query(tester, () => app.catalog.remindersFor(asset.id))).singleWhere((r) => r.label == 'Extended cover');
      expect(saved.kind, ReminderKind.insurance);
      expect(saved.provider, 'Acko');
      expect(saved.cost, 1999);
      expect(saved.notifyOffsets, [30, 14, 7, 1]);
      expect(saved.recurrence, Recurrence.yearly);

      // Detail sheet shows the record and its document.
      await ui.tapText('Extended cover');
      expect(find.text('POL-77'), findsOneWidget);
      expect(find.text('policy.pdf'), findsWidgets);
      await ui.tapText(l.commonEdit);
      await ui.press(l.commonNext);
      await ui.enter(ui.field(l.reminderLabel), 'Extended warranty');
      await ui.press(l.commonNext);
      await ui.press(l.commonNext);
      await ui.press(l.reminderSaveChanges);
      expect(find.text('Extended warranty'), findsOneWidget);

      // Done: a yearly reminder rolls forward by a year.
      final due = saved.dueDate;
      await ui.tapText('Extended warranty');
      await ui.tapText(l.commonDone);
      await ui.tapText(l.catalogMarkDone);
      await ui.expectMessage(l.catalogDoneRescheduled('Extended warranty'));
      saved = (await app.query(tester, () => app.catalog.remindersFor(asset.id))).singleWhere((r) => r.label == 'Extended warranty');
      expect(saved.dueDate.year, due.year + 1);

      await ui.tapText('Extended warranty');
      await ui.tapIcon(Icons.delete_outline);
      await ui.tap(find.widgetWithText(TextButton, l.commonDelete));
      expect(find.text('Extended warranty'), findsNothing);
    });

    appTest('a one-off reminder disappears once done', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await openAsset(ui, 'Samsung 340L Fridge');
      await ui.tapText('Warranty');
      await ui.tapText(l.commonDone);
      await ui.tapText(l.catalogMarkDone);
      await ui.expectMessage(l.catalogMarkedDone('Warranty'));
      expect(find.text(l.catalogNoRemindersForAsset), findsOneWidget);
      // The phone's notifications catch up once the dashboard is visible again (see BUG-21).
      await ui.back();
      expect(app.notifications.scheduled.last.where((a) => a.title.contains('Samsung')), isEmpty);
    });
  });

  group('documents', () {
    appTest('attach, open, share and delete', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      app.platform.files.names = ['manual.pdf', 'receipt.png'];
      await openAsset(ui, 'Samsung 340L Fridge');

      await ui.tapText(l.docsAdd);
      await ui.tapText('Browse files');
      await ui.reveal(find.text('manual.pdf'));
      await ui.reveal(find.text('receipt.png'));

      // The offline backend stores no bytes, so opening says why.
      await ui.tapText('manual.pdf');
      await ui.expectMessage(l.errorFilesUnavailable);

      final card = find.ancestor(of: find.text('manual.pdf'), matching: find.byType(InkWell)).first;
      await ui.tap(find.descendant(of: card, matching: find.byIcon(Icons.more_vert)));
      await ui.tapText(l.commonDelete);
      // It asks first; nothing is removed until it is confirmed.
      expect(find.text(l.docsDeleteTitle), findsOneWidget);
      await ui.tap(find.widgetWithText(TextButton, l.commonDelete));
      expect(find.text('manual.pdf'), findsNothing);
      expect(find.text('receipt.png'), findsOneWidget);
    });
  });

  group('empty account', () {
    appTest('every list explains that it is empty', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      expect(find.text(l.dashboardEmpty), findsOneWidget);
      await ui.tab(AppTab.rooms);
      expect(find.text(l.catalogNoRooms), findsOneWidget);
      await ui.tab(AppTab.assets);
      expect(find.text(l.catalogNoAssets), findsOneWidget);
      await ui.tab(AppTab.family);
      expect(find.text(l.familyEmptyTitle), findsOneWidget);
    }, create: () => E2EApp(catalog: emptyCatalog()));
  });
}
