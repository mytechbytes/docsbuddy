// One test per defect found by the end-to-end pass of 2026-11-27, kept as a regression test. Every one of them is
// fixed and runs with the rest of the suite. To leave them out (a defect found later, not yet fixed, can be added here
// with `skip: true` until it is):
//   flutter test test/e2e --dart-define=E2E_KNOWN_ISSUES=false
// Run one with:   flutter test test/e2e --plain-name BUG-04
// Details: docs/e2e-findings.md.
import 'package:docsbuddy/core/l10n/l10n.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_inputs.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_models.dart';
import 'package:docsbuddy/features/catalog/domain/default_reminders.dart';
import 'package:docsbuddy/features/catalog/presentation/widgets/asset_form_fields.dart';
import 'package:docsbuddy/features/family/domain/family_models.dart';
import 'package:docsbuddy/features/security/presentation/mfa_challenge_screen.dart';
import 'package:docsbuddy/routing/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../support/backends.dart';
import '../support/harness.dart';
import 'asset_flows.dart' show assetMenu, chooseFromMenu, openAsset;

const _enabled = bool.fromEnvironment('E2E_KNOWN_ISSUES', defaultValue: true);
const _fridge = 'Samsung 340L Fridge';

void _bug(
  String name,
  Future<void> Function(WidgetTester tester, E2EApp app) body, {
  E2EApp Function()? create,
}) =>
    appTest(name, body, create: create, skip: !_enabled);

Future<Asset> _assetNamed(WidgetTester tester, E2EApp app, String name) async =>
    (await app.query(tester, app.catalog.assets)).singleWhere((a) => a.name == name);

/// Opens the Add-asset form at its last step.
Future<void> _newAssetDetails(Robot ui) async {
  await ui.tab(AppTab.assets);
  await ui.tap(find.byType(FloatingActionButton));
  await ui.tapText(ui.l.catalogSomethingElse);
  await ui.press(ui.l.commonNext);
  await ui.press(ui.l.commonSkip);
}

Future<void> _editProfile(Robot ui) async {
  await ui.tab(AppTab.settings);
  await ui.tapText(ui.l.settingsPersonalInfo);
  await ui.tapText(ui.l.profileEditInfo);
}

Future<void> _changePassword(Robot ui, {required String current, required String fresh}) async {
  await ui.tab(AppTab.settings);
  await ui.tapText(ui.l.commonChangePassword);
  await ui.enter(ui.field(ui.l.changePasswordCurrent), current);
  await ui.enter(ui.field(ui.l.authNewPassword), fresh);
  await ui.enter(ui.field(ui.l.changePasswordConfirm), fresh);
  await ui.press(ui.l.changePasswordCta);
}

void knownIssues() {
  group('crashes', () {
    _bug('BUG-01 adding a custom appliance type does not crash', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.tab(AppTab.assets);
      await ui.tap(find.byType(FloatingActionButton));
      await ui.tapText(ui.l.catalogSomethingElse);
      await ui.press(ui.l.commonNext);
      await ui.tapText(ui.l.catalogOthers);
      await ui.enter(ui.hinted(ui.l.catalogCustomTypeHint), 'Dishwasher');
      await ui.tapText(ui.l.catalogUseType);
      expect(find.text('Dishwasher'), findsWidgets);
    });

    _bug('BUG-02 renaming a room does not crash', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.tab(AppTab.rooms);
      await ui.tapText('Garage');
      await ui.tapIcon(Icons.edit_outlined);
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Shed');
      await ui.tapText(ui.l.commonSave);
      expect(find.text('Shed'), findsOneWidget);
    });

    _bug('BUG-03 saving personal information does not crash', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await _editProfile(ui);
      await ui.enter(ui.field(ui.l.profileDisplayName), 'Asha Rao');
      await ui.press(ui.l.commonSave);
      expect(find.text('Asha Rao'), findsOneWidget);
    });

    _bug('BUG-18 the due date of a long-overdue reminder can be edited', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final fridge = await _assetNamed(tester, app, _fridge);
      await app.query(
          tester,
          () => app.catalog.addReminder(
              fridge.id,
              ReminderInput(
                  kind: ReminderKind.service, label: 'Old service', dueDate: DateTime.now().subtract(const Duration(days: 400)))));
      await openAsset(ui, _fridge);
      await ui.tapText('Old service');
      await ui.tapText(ui.l.commonEdit);
      await ui.press(ui.l.commonNext);
      await ui.tapIcon(Icons.event_outlined);
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    _bug('BUG-19 a purchase date before 2000 can be edited', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await app.query(
          tester,
          () => app.catalog.addAsset(AssetInput(
              name: 'Heirloom clock', category: AssetCategoryKind.other, purchaseDate: DateTime(1998, 4, 2))));
      await ui.signIn();
      await openAsset(ui, 'Heirloom clock');
      await chooseFromMenu(ui, assetMenu(), ui.l.catalogEditAsset);
      await ui.tap(find.byType(DateField));
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    _bug('BUG-30 a denied camera permission is explained, not thrown', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      app.platform.images.error = PlatformException(code: 'camera_access_denied');
      await openAsset(ui, _fridge);
      await ui.tapIcon(Icons.photo_camera_outlined);
      await ui.tapText('Take photo');
      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  group('accounts and security', () {
    final resetAuth = SessionOnCodeAuth();
    _bug('BUG-04 after the emailed code, the user can set a new password', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await ui.tapText(ui.l.commonForgotPassword);
      await ui.enter(ui.field(ui.l.commonEmail), testEmail);
      await ui.press(ui.l.authForgotSendCode);
      await tester.enterText(find.byType(TextField).first, '123456');
      await ui.press(ui.l.authOtpVerify);
      expect(ui.location, AppRoutes.resetPassword);
    }, create: () => E2EApp(auth: resetAuth));

    final auth = AccountAuth();
    _bug('BUG-05 the next account on the phone cannot see the previous one\'s assets', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await ui.signIn(email: 'asha@example.com');
      expect(find.text('Royal Enfield Classic'), findsWidgets);
      await ui.signOut();
      await ui.signIn(email: 'ravi@example.com');
      expect(find.text('Royal Enfield Classic'), findsNothing);
    },
        create: () => E2EApp(
            auth: auth, catalog: PerAccountCatalog(auth, {'asha@example.com': FlakyCatalog()})));

    final mfa = MfaSecurity();
    _bug('BUG-06 two-factor is asked again after signing out and in', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.enter(ui.field(ui.l.mfaCodeLabel), '123456');
      await ui.press(ui.l.authOtpVerify);
      await ui.signOut();
      mfa.sessionVerified = false; // a new session starts unverified
      await ui.signIn();
      expect(find.byType(MfaChallengeScreen), findsOneWidget);
    }, create: () => E2EApp(security: mfa));

    final changeAuth = AccountAuth();
    _bug('BUG-07 the password cannot be changed without the current one', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await _changePassword(ui, current: '', fresh: 'NewSecret#1');
      expect(changeAuth.passwordChanges, isEmpty);
    }, create: () => E2EApp(auth: changeAuth));

    final devicesSecurity = MfaSecurity(enrolled: false);
    _bug('BUG-08 changing the password signs out other devices, as the screen says', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await _changePassword(ui, current: testPassword, fresh: 'NewSecret#1');
      expect(devicesSecurity.othersSignedOut, 1);
    }, create: () => E2EApp(auth: AccountAuth(), security: devicesSecurity));

    _bug('BUG-09 signing out cancels this account\'s reminder notifications', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      expect(app.notifications.scheduled.last, isNotEmpty);
      await ui.signOut();
      expect(app.notifications.scheduled.last, isEmpty);
    });

    final devices = RecordingDevices();
    _bug('BUG-10 the next account registers this phone for push', (tester, app) async {
      app.push
        ..available = true
        ..currentToken = 'token-1';
      final ui = await app.launchSignedIn(tester);
      await ui.signOut();
      await ui.signIn(email: 'ravi@example.com');
      expect(devices.tokens, hasLength(2));
    }, create: () => E2EApp(devices: devices));

    _bug('BUG-11 sign-up that needs email confirmation says so', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await ui.tapText(ui.l.authSignUpAction);
      await ui.enter(ui.field(ui.l.authFullName), 'Asha');
      await ui.enter(ui.field(ui.l.commonEmail), testEmail);
      await ui.enter(ui.field(ui.l.commonPassword), testPassword);
      await ui.tap(find.byKey(const Key('termsCheckbox')));
      await ui.press(ui.l.authCreateAccountCta);
      expect(find.textContaining(RegExp('check your|confirm your', caseSensitive: false)), findsWidgets);
    }, create: () => E2EApp(auth: ConfirmEmailAuth()));

    _bug('BUG-12 the Terms box starts unticked', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await ui.tapText(ui.l.authSignUpAction);
      expect(find.byIcon(Icons.check), findsNothing);
    });

    _bug('BUG-13 the Terms of Service can be opened from sign-up', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await ui.tapText(ui.l.authSignUpAction);
      var tappable = false;
      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        text.text.visitChildren((span) {
          if (span is TextSpan && span.text == ui.l.authTermsOfService && span.recognizer != null) tappable = true;
          return true;
        });
      }
      expect(tappable, isTrue);
    });
  });

  group('data entry', () {
    _bug('BUG-14 a French decimal comma is read as a decimal', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true, 'app_language': 'fr'});
      ui.l = lookupAppLocalizations(const Locale('fr'));
      await ui.signIn();
      await _newAssetDetails(ui);
      await ui.enter(ui.field(ui.l.catalogName), 'Bouilloire');
      await ui.enter(ui.field(ui.l.catalogPurchasePrice), '12,50');
      await ui.press(ui.l.catalogSaveAsset);
      expect((await _assetNamed(tester, app, 'Bouilloire')).purchasePrice, 12.5);
    });

    _bug('BUG-15 editing an asset keeps the paise in its price', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await app.query(tester,
          () => app.catalog.addAsset(const AssetInput(name: 'Lamp', category: AssetCategoryKind.other, purchasePrice: 4200.75)));
      await ui.signIn();
      await openAsset(ui, 'Lamp');
      await chooseFromMenu(ui, assetMenu(), ui.l.catalogEditAsset);
      await ui.press(ui.l.catalogSaveChanges);
      expect((await _assetNamed(tester, app, 'Lamp')).purchasePrice, 4200.75);
    });

    _bug('BUG-16 an asset can be taken out of its room', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await openAsset(ui, _fridge);
      await chooseFromMenu(ui, assetMenu(), ui.l.catalogEditAsset);
      await ui.tap(find.byType(DropdownButton<String?>));
      await ui.tap(find.text(ui.l.catalogNoRoom).last);
      await ui.press(ui.l.catalogSaveChanges);
      expect((await _assetNamed(tester, app, _fridge)).locationName, isNull);
    });

    _bug('BUG-17 a price that is not a number is rejected, not discarded', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await _newAssetDetails(ui);
      await ui.enter(ui.field(ui.l.catalogName), 'Sofa');
      await ui.enter(ui.field(ui.l.catalogPurchasePrice), '42k');
      await ui.press(ui.l.catalogSaveAsset);
      expect((await app.query(tester, app.catalog.assets)).where((a) => a.name == 'Sofa'), isEmpty);
    });

    _bug('BUG-31 the system Back button does not silently discard a half-filled asset', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await _newAssetDetails(ui);
      await ui.enter(ui.field(ui.l.catalogName), 'Half typed');
      // Back goes to the step before, with the form still open; nothing typed is lost.
      await ui.systemBack();
      expect(find.text(ui.l.catalogAddAsset), findsOneWidget);
      await ui.press(ui.l.commonSkip);
      expect(find.widgetWithText(TextField, 'Half typed'), findsOneWidget);
      // On the first step, with something typed, Back asks before leaving.
      await ui.systemBack();
      await ui.systemBack();
      await ui.systemBack();
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  group('reminders, documents and notifications', () {
    _bug('BUG-20 a reminder more than a year away can be found', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      final fridge = await _assetNamed(tester, app, _fridge);
      await app.query(
          tester,
          () => app.catalog.addReminder(
              fridge.id,
              ReminderInput(
                  kind: ReminderKind.registration,
                  label: 'Passport renewal',
                  dueDate: DateTime.now().add(const Duration(days: 500)))));
      await ui.signIn();
      await ui.tapIcon(Icons.search);
      await ui.enter(ui.hinted(ui.l.catalogSearchHint), 'Passport');
      await ui.idle();
      expect(find.textContaining('Passport renewal'), findsWidgets);
    });

    _bug('BUG-21 completing a reminder updates the phone\'s notifications straight away', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await openAsset(ui, _fridge);
      await ui.tapText('Warranty');
      await ui.tapText(ui.l.commonDone);
      await ui.tapText(ui.l.catalogMarkDone);
      expect(app.notifications.scheduled.last.where((a) => a.title.contains('Samsung')), isEmpty);
    });

    _bug('BUG-22 automatically added reminders use the chosen default offsets', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      await app.query(tester, () async {
        final prefs = await app.notificationPrefs.get();
        return app.notificationPrefs.update(prefs.copyWith(defaultOffsets: [60]));
      });
      await ui.signIn();
      await ui.tap(find.byType(FloatingActionButton));
      await ui.tapText('Television');
      await ui.enter(ui.field(ui.l.catalogName), 'Den TV');
      await ui.press(ui.l.catalogSaveAsset);
      final tv = await _assetNamed(tester, app, 'Den TV');
      final reminders = await app.query(tester, () => app.catalog.remindersFor(tv.id));
      expect(reminders.single.notifyOffsets, [60]);
    });

    _bug('BUG-23 a failed attachment upload is reported', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await openAsset(ui, _fridge);
      await ui.tapText(ui.l.commonAdd);
      for (var step = 0; step < 3; step++) {
        await ui.press(ui.l.commonNext);
      }
      await ui.tapText(ui.l.reminderAttachDocs);
      await ui.tapText('Browse files');
      await ui.press(ui.l.reminderSave);
      expect(find.byType(SnackBar), findsOneWidget);
    }, create: () => E2EApp(documents: FailingUploads()));

    _bug('BUG-24 deleting a document asks first', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await openAsset(ui, _fridge);
      await ui.tapText(ui.l.docsAdd);
      await ui.tapText('Browse files');
      final card = find.ancestor(of: find.text('invoice.pdf'), matching: find.byType(InkWell)).first;
      await ui.tap(find.descendant(of: card, matching: find.byIcon(Icons.more_vert)));
      await ui.tapText(ui.l.commonDelete);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    _bug('BUG-25 the profile\'s document count follows uploads', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.tab(AppTab.settings);
      await ui.tapText(ui.l.settingsPersonalInfo);
      expect(find.text('0'), findsOneWidget);
      await ui.back();
      await openAsset(ui, _fridge);
      await ui.tapText(ui.l.docsAdd);
      await ui.tapText('Browse files');
      await ui.back();
      await ui.tab(AppTab.settings);
      await ui.tapText(ui.l.settingsPersonalInfo);
      expect(find.text('0'), findsNothing);
    });

    _bug('BUG-33 the app asks for notification permission before relying on it', (tester, app) async {
      await app.launchSignedIn(tester);
      expect(app.notifications.permissionRequests, greaterThan(0));
    });
  });

  group('screens', () {
    _bug('BUG-26 Profile → Notification preferences opens Settings', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await openAsset(ui, _fridge);
      await ui.tap(find.descendant(of: find.byType(AppBar), matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'ProfileAvatarButton')));
      await ui.tapText(ui.l.profileNotificationPrefs);
      expect(find.text(ui.l.settingsQuietHours), findsOneWidget);
    });

    _bug('BUG-27 the phone number error is translated', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true, 'app_language': 'es'});
      ui.l = lookupAppLocalizations(const Locale('es'));
      await ui.signIn();
      await _editProfile(ui);
      await ui.enter(ui.field(ui.l.profilePhone), '12345');
      await ui.press(ui.l.commonSave);
      expect(find.text(ui.l.errorPhoneFormat), findsOneWidget);
    });

    _bug('BUG-28 the password strength hint is translated', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true, 'app_language': 'es'});
      ui.l = lookupAppLocalizations(const Locale('es'));
      await ui.tapText(ui.l.authSignUpAction);
      await ui.enter(ui.field(ui.l.commonPassword), 'abc');
      expect(find.textContaining('Use 8+ chars'), findsNothing);
    });

    _bug('BUG-29 the photo source sheet is translated', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true, 'app_language': 'es'});
      ui.l = lookupAppLocalizations(const Locale('es'));
      await ui.signIn();
      await openAsset(ui, _fridge);
      await ui.tapIcon(Icons.photo_camera_outlined);
      expect(find.text('Take photo'), findsNothing);
    });

    final down = FlakyCatalog();
    _bug('BUG-32 after a long outage the dashboard can be reloaded', (tester, app) async {
      down.readsDown = true;
      final ui = await app.launchSignedIn(tester);
      await tester.pump(const Duration(minutes: 2)); // automatic retries give up
      await ui.idle();
      down.readsDown = false;
      await tester.dragFrom(const Offset(200, 250), const Offset(0, 400)); // pull to refresh
      await ui.idle();
      expect(find.text(ui.l.dashboardUpcoming), findsOneWidget);
    }, create: () => E2EApp(catalog: down));

    final offline = FlakyCatalog();
    _bug('BUG-37 an offline dashboard says the connection is the problem', (tester, app) async {
      offline.readsDown = true;
      final ui = await app.launchSignedIn(tester);
      await tester.pump(const Duration(minutes: 2));
      await ui.idle();
      expect(find.text(ui.l.errorNetwork), findsOneWidget);
    }, create: () => E2EApp(catalog: offline));

    _bug('BUG-34 a viewer is not offered actions they may not perform', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.tab(AppTab.family);
      expect(find.text(ui.l.familyInviteMember), findsNothing);
    }, create: () => E2EApp(family: SeededFamily(myRole: FamilyRole.viewer)));
  });

  group('dates', () {
    test('BUG-35 a service due at month end does not drift into the next month', () {
      const category = AssetCategory(id: 'c', slug: 'appliance-x', name: 'X', defaults: [
        DefaultReminder(kind: ReminderKind.service, label: 'Service', startMonths: 6, recurrence: Recurrence.halfYearly),
      ]);
      final due = expandDefaultReminders(category, purchaseDate: DateTime(2026, 8, 31), now: DateTime(2026, 9, 1)).single.dueDate;
      expect(due, DateTime(2027, 2, 28));
    }, skip: !_enabled);

    // Only meaningful where clocks change: TZ=America/New_York flutter test …
    final spring = _springForward(2027);
    test('BUG-36 days left are counted correctly across a clock change', () {
      final before = DateTime(spring!.year, spring.month, spring.day - 1);
      final after = DateTime(spring.year, spring.month, spring.day + 1);
      expect(calendarDaysBetween(before, after), 2);
    }, skip: !_enabled || spring == null ? 'needs E2E_KNOWN_ISSUES and a time zone with daylight saving' : false);
  });
}

/// The first day of [year] that is shorter than 24 hours in the local time zone, if any.
DateTime? _springForward(int year) {
  for (var day = DateTime(year); day.year == year; day = DateTime(day.year, day.month, day.day + 1)) {
    if (DateTime(day.year, day.month, day.day + 1).difference(day) < const Duration(hours: 24)) return day;
  }
  return null;
}
