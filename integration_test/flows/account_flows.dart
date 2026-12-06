// Family sharing, the profile, preferences, and everything under Security.
import 'package:docsbuddy/core/l10n/app_language.dart';
import 'package:docsbuddy/core/l10n/l10n.dart';
import 'package:docsbuddy/features/family/domain/family_models.dart';
import 'package:docsbuddy/features/security/domain/security_models.dart';
import 'package:docsbuddy/features/security/presentation/lock_screen.dart';
import 'package:docsbuddy/features/security/presentation/mfa_challenge_screen.dart';
import 'package:docsbuddy/routing/app_routes.dart';
import 'package:flutter/material.dart';

import '../support/backends.dart';
import '../support/harness.dart';

Finder _dialogField() => find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));

/// The ⋮ menu on a member's tile.
Finder _memberMenu(String name) => find.descendant(
      of: find.ancestor(of: find.text(name), matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'MemberTile')),
      matching: find.byIcon(Icons.more_vert),
    );

/// Sends the app to the background and brings it back [away] later.
Future<void> leaveAndReturn(WidgetTester tester, E2EApp app, Robot ui, Duration away) async {
  for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pump();
  app.clockSkew += away;
  for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await ui.idle();
}

Future<void> enableAppLock(Robot ui, E2EApp app) async {
  await ui.tab(AppTab.settings);
  await ui.tap(find.byType(Switch).first);
}

void accountFlows() {
  group('family', () {
    appTest('create → invite → copy code → leave', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.family);

      await ui.press(l.familyCreateTitle);
      await tester.enterText(_dialogField(), 'Kumar Home');
      await ui.tapText(l.commonCreate);
      expect(find.text('Kumar Home'), findsOneWidget);
      expect(find.text(l.memberCount(1)), findsOneWidget);

      await ui.press(l.familyInviteMember);
      expect(find.text(l.familyInviteAsTitle), findsOneWidget);
      await ui.tapText(l.roleViewer);
      expect(find.text(l.familyInviteTitle), findsOneWidget);
      expect(find.textContaining(l.roleViewer), findsWidgets);
      await ui.press(l.familyCopyCode);
      await ui.expectMessage(l.familyCodeCopied);

      await ui.tapText(l.familyLeaveFamily);
      await ui.tapText(l.familyLeave);
      expect(find.text(l.familyEmptyTitle), findsOneWidget);
    });

    appTest('join with a code', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.family);

      await ui.tapText(l.familyJoinWithCode);
      await tester.enterText(_dialogField(), 'ab1');
      await ui.tapText(l.familyJoin);
      await ui.expectMessage(l.errorInviteCodeInvalid);

      await ui.tapText(l.familyJoinWithCode);
      await tester.enterText(_dialogField(), 'ab12cd34');
      await ui.tapText(l.familyJoin);
      await ui.expectMessage(l.familyJoined);
      expect(find.text('Shared Home'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsNothing, reason: 'a member cannot manage others');
    });

    final family = SeededFamily();
    appTest('an owner changes a role, calls, messages and removes a member', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.family);

      await ui.tap(find.byTooltip(l.familyCall));
      await ui.tap(find.byTooltip(l.familyWhatsapp));
      expect(app.platform.urls.launched, ['tel:+91%2098123%2045678', 'https://wa.me/919812345678']);

      await ui.tap(_memberMenu('Rohan Kumar'));
      await ui.tapText(l.familyChangeRole);
      await ui.tapText(l.roleViewer);
      expect(family.people.singleWhere((m) => m.userId == 'u2').role, FamilyRole.viewer);

      await ui.tap(_memberMenu('Rohan Kumar'));
      await ui.tapText(l.familyRemoveFromFamily);
      await ui.tapText(l.familyRemove);
      expect(find.text('Rohan Kumar'), findsNothing);
    }, create: () => E2EApp(family: family));

    final handOver = SeededFamily();
    appTest('an owner hands the family on, and can switch to another family', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.family);

      await ui.tap(_memberMenu('Rohan Kumar'));
      await ui.tapText(l.familyMakeOwner);
      expect(find.text(l.familyMakeOwnerTitle), findsOneWidget);
      await ui.tap(find.widgetWithText(TextButton, l.familyMakeOwner));
      expect(handOver.handedOn, ['u2']);
      expect(handOver.people.singleWhere((m) => m.userId == 'u2').role, FamilyRole.owner);
      expect(handOver.people.singleWhere((m) => m.userId == 'me').role, FamilyRole.admin);

      await ui.tap(find.byTooltip(l.familySwitch));
      await ui.tapText('Mehta Family');
      expect(handOver.switchedTo, 'fam2');
    }, create: () => E2EApp(family: handOver));
  });

  group('profile', () {
    appTest('see stats, change the photo, sign out', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.settings);
      await ui.tapText(l.settingsPersonalInfo);
      expect(ui.location, AppRoutes.profile);
      expect(find.text('3'), findsOneWidget, reason: 'assets');
      expect(find.text('4'), findsOneWidget, reason: 'reminders');

      // Editing name and phone is covered by BUG-03 in known_issues.dart.
      await ui.tapIcon(Icons.photo_camera_outlined);
      await ui.tapText('Choose from gallery');
      expect((await app.query(tester, app.profile.get)).avatarUrl, isNotNull);

      await ui.tapText(l.commonSignOut);
      expect(ui.location, AppRoutes.signIn);
    });

    appTest('a new mobile number is confirmed by the password and a texted code, and can be taken off', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.settings);
      await ui.tapText(l.settingsPersonalInfo);
      await ui.tapText(l.profileEditInfo);

      await ui.enter(ui.field(l.profilePhone), '+91 98123 45678');
      await ui.press(l.commonSave);
      await ui.enter(ui.field(l.securityPasswordLabel), testPassword);
      await ui.tapText(l.commonContinue);
      expect(find.text(l.profilePhoneCodeTitle), findsOneWidget);
      await ui.enter(ui.field(l.mfaCodeLabel), '000000');
      await ui.tapText(l.commonContinue);
      expect((await app.query(tester, app.profile.get)).phone, isNull, reason: 'a wrong code changes nothing');

      await ui.press(l.commonSave);
      await ui.enter(ui.field(l.securityPasswordLabel), testPassword);
      await ui.tapText(l.commonContinue);
      await ui.enter(ui.field(l.mfaCodeLabel), '123456');
      await ui.tapText(l.commonContinue);
      expect((await app.query(tester, app.profile.get)).phone, '+919812345678');

      await ui.tapText(l.profileEditInfo);
      await ui.enter(ui.field(l.profilePhone), '');
      await ui.press(l.commonSave);
      await ui.enter(ui.field(l.securityPasswordLabel), testPassword);
      await ui.tapText(l.commonContinue);
      expect((await app.query(tester, app.profile.get)).phone, isNull);
    });

    appTest('deleting the account asks twice, then signs out', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.settings);
      await ui.tapText(l.settingsPersonalInfo);

      await ui.tapText(l.profileDeleteAccount);
      expect(find.text(l.profileDeleteAccountTitle), findsOneWidget);
      await ui.tap(find.widgetWithText(TextButton, l.commonCancel));
      expect(ui.location, AppRoutes.profile, reason: 'cancelled: nothing happened');

      await ui.tapText(l.profileDeleteAccount);
      await ui.tap(find.widgetWithText(TextButton, l.commonDelete));
      await ui.enter(ui.field(l.securityPasswordLabel), testPassword);
      await ui.tapText(l.commonContinue);
      expect(ui.location, AppRoutes.signIn);
    });
  });

  group('preferences', () {
    appTest('the currency prices are written in can be chosen', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.settings);
      await ui.tapText(l.settingsCurrency);
      await ui.tapText('USD · \$');
      expect(find.text('USD'), findsOneWidget, reason: 'the row says which one is chosen');
    });

    appTest('dark appearance and language are applied and survive a relaunch', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.tab(AppTab.settings);
      await ui.tapText(ui.l.settingsAppearance);
      await ui.tapText(ui.l.appearanceDark);
      Brightness brightness() => Theme.of(tester.element(find.byType(NavigationBar))).brightness;
      expect(brightness(), Brightness.dark);

      await ui.tapText(ui.l.settingsLanguage);
      await ui.tapText(AppLanguage.spanish.nativeName!);
      ui.l = lookupAppLocalizations(const Locale('es'));
      expect(find.text(ui.l.settingsLanguage), findsOneWidget);
      expect(find.text(ui.l.navHome), findsOneWidget);
      // Reminder notifications are re-written in the new language.
      expect(app.notifications.scheduled.last.first.body, isNot(contains('Due')));

      await app.relaunch(tester);
      expect(brightness(), Brightness.dark);
      expect(find.text(ui.l.navHome), findsOneWidget);

      await ui.tab(AppTab.settings);
      await ui.tapText(ui.l.settingsLanguage);
      await ui.tapText(AppLanguage.arabic.nativeName!);
      expect(Directionality.of(tester.element(find.byType(NavigationBar))), TextDirection.rtl);
    });

    appTest('reminder preferences: offsets, quiet hours, test notification', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.settings);
      expect(find.text(l.featureComingSoon), findsNWidgets(3));

      await ui.tapText(l.settingsDefaultOffsets);
      await ui.tapText(l.settingsDaysBefore(60));
      await ui.tapText(l.commonSave);
      expect((await app.query(tester, app.notificationPrefs.get)).defaultOffsets, [60, 30, 7, 1]);

      await ui.tapText(l.settingsQuietHours);
      await ui.tapText('OK');
      await ui.tapText('OK');
      expect((await app.query(tester, app.notificationPrefs.get)).quietStart, '22:00');

      await ui.tapText(l.settingsTestNotification);
      await ui.expectMessage(l.settingsTestNotificationSent);
      expect(app.notifications.tests, 1);

      app.notifications.permission = false;
      await ui.tapText(l.settingsTestNotification);
      await ui.expectMessage(l.errorNotificationsBlocked);

      await ui.tapText(l.settingsRoadmap);
      expect(ui.location, AppRoutes.roadmap);
      await ui.back();

      // A new reminder starts with the chosen offsets.
      await ui.tab(AppTab.assets);
      await ui.tapText('Samsung 340L Fridge');
      await ui.tapText(l.commonAdd);
      await ui.press(l.commonNext);
      await ui.press(l.commonNext);
      final sixty = tester.widget<FilterChip>(find.widgetWithText(FilterChip, l.settingsDaysBefore(60)));
      expect(sixty.selected, isTrue);
    });
  });

  group('security', () {
    final auth = AccountAuth();
    appTest('change password', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.settings);
      await ui.tapText(l.commonChangePassword);

      Future<void> submit(String current, String fresh, String confirm) async {
        await ui.enter(ui.field(l.changePasswordCurrent), current);
        await ui.enter(ui.field(l.authNewPassword), fresh);
        await ui.enter(ui.field(l.changePasswordConfirm), confirm);
        await ui.press(l.changePasswordCta);
      }

      await submit(testPassword, 'short', 'short');
      expect(find.text(l.errorPasswordRequirements), findsOneWidget);
      await submit(testPassword, 'NewSecret#1', 'NewSecret#2');
      expect(find.text(l.errorPasswordMismatch), findsOneWidget);
      await submit('wrong-password', 'NewSecret#1', 'NewSecret#1');
      expect(find.text(l.errorCurrentPasswordIncorrect), findsOneWidget);
      expect(auth.passwordChanges, isEmpty);

      await submit(testPassword, 'NewSecret#1', 'NewSecret#1');
      await ui.expectMessage(l.changePasswordDone);
      expect(auth.passwordChanges, ['NewSecret#1']);
      await ui.signOut();
      await ui.signIn(password: 'NewSecret#1');
      expect(ui.location, AppRoutes.dashboard);
    }, create: () => E2EApp(auth: auth));

    final security = MfaSecurity(enrolled: false);
    appTest('two-factor enrol and disable; sign out other devices', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await ui.tab(AppTab.settings);
      await ui.tapText(l.settingsSecurity);

      // Turning it on asks for the password first, then the first code, and shows the recovery codes once.
      await ui.tap(find.byType(Switch).last);
      expect(find.text(l.securityProofTitle), findsOneWidget);
      await ui.enter(ui.field(l.securityPasswordLabel), testPassword);
      await ui.tapText(l.commonContinue);
      expect(find.text(l.securitySetupTitle), findsOneWidget);
      await ui.enter(ui.field(l.mfaCodeLabel), '12');
      await ui.press(l.securityVerifyEnable);
      expect(find.text(l.errorCodeLength), findsOneWidget);
      await ui.enter(ui.field(l.mfaCodeLabel), '123456');
      await ui.press(l.securityVerifyEnable);
      expect(find.text(l.securityRecoveryTitle), findsOneWidget);
      await ui.tapText(l.commonDone);
      expect(find.text(l.security2faEnabled), findsOneWidget);

      // Turning it off asks again, with a code.
      await ui.tap(find.byType(Switch).last);
      await ui.tapText(l.securityDisable);
      expect(find.text(l.securityProofTitle), findsOneWidget);
      await ui.enter(ui.field(l.securityPasswordLabel), testPassword);
      await ui.enter(ui.field(l.mfaCodeLabel), '123456');
      await ui.tapText(l.commonContinue);
      expect(find.text(l.securityEnable2fa), findsOneWidget);

      await ui.tapText(l.securityActiveSessions);
      await ui.press(l.securitySignOutOthers);
      await ui.expectMessage(l.securityOthersSignedOut);
      expect(security.othersSignedOut, 1);
    }, create: () => E2EApp(security: security));

    appTest('a 2FA account must enter a code after signing in', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      expect(find.byType(MfaChallengeScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await ui.enter(ui.field(l.mfaCodeLabel), '1');
      await ui.press(l.authOtpVerify);
      expect(find.text(l.errorCodeLength), findsOneWidget);

      await ui.enter(ui.field(l.mfaCodeLabel), '123456');
      await ui.press(l.authOtpVerify);
      expect(find.byType(MfaChallengeScreen), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    }, create: () => E2EApp(security: MfaSecurity()));

    appTest('app lock: locks after time away, keeps your place, survives a relaunch', (tester, app) async {
      app.biometrics
        ..available = true
        ..availableKinds = [BiometricKind.fingerprint];
      final ui = await app.launchSignedIn(tester);
      final l = ui.l;
      await enableAppLock(ui, app);
      expect(app.biometrics.prompts, 1);

      await ui.tapText(l.settingsSecurity);
      await ui.tapText(l.securityAutoLock);
      await ui.tapText(l.securityMinutes(5));

      await leaveAndReturn(tester, app, ui, const Duration(minutes: 2));
      expect(find.byType(LockScreen), findsNothing, reason: 'inside the 5-minute window');

      app.biometrics.succeeds = false;
      await leaveAndReturn(tester, app, ui, const Duration(minutes: 6));
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.text(l.securityTitle), findsNothing, reason: 'the app underneath is hidden');

      app.biometrics.succeeds = true;
      await ui.tap(find.byIcon(Icons.fingerprint));
      expect(find.byType(LockScreen), findsNothing);
      expect(ui.location, AppRoutes.security, reason: 'back where we were');

      await app.relaunch(tester);
      expect(find.byType(LockScreen), findsNothing, reason: 'the prompt succeeded straight away');
      app.biometrics.succeeds = false;
      await app.relaunch(tester);
      expect(find.byType(LockScreen), findsOneWidget, reason: 'locked on a cold start');

      await ui.tapText(l.commonSignOut);
      expect(find.byType(LockScreen), findsNothing);
      expect(ui.location, AppRoutes.signIn);
    });

    appTest('app lock offers a way out when the phone loses its screen lock', (tester, app) async {
      app.biometrics.available = true;
      final ui = await app.launchSignedIn(tester);
      await enableAppLock(ui, app);
      app.biometrics.result = BiometricResult.unavailable;
      await leaveAndReturn(tester, app, ui, const Duration(minutes: 20));
      await ui.tapText(ui.l.lockTurnOff);
      // Turning it off cannot require the missing screen lock.
      expect(find.byType(LockScreen), findsNothing);
    });
  });
}
