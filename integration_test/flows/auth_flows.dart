// First launch, onboarding, sign-up, sign-in, password reset, sign-out and the route guards.
import 'package:docsbuddy/core/widgets/buttons.dart';
import 'package:docsbuddy/features/devices/data/device_repositories.dart';
import 'package:docsbuddy/features/auth/presentation/widgets/auth_widgets.dart';
import 'package:docsbuddy/routing/app_routes.dart';
import 'package:flutter/material.dart';

import '../support/harness.dart';

void authFlows() {
  group('first launch and sign-up', () {
    appTest('shows startup progress, then onboarding, and creates an account', (tester, app) async {
      final ui = await app.launch(tester);
      final l = ui.l;

      expect(ui.location, AppRoutes.onboarding);
      await ui.press(l.onboardingGetStarted);
      await ui.press(l.commonNext);
      await ui.press(l.commonNext);
      expect(find.text(l.onboardingTitle4), findsOneWidget);
      await ui.press(l.authCreateAccountCta);
      expect(ui.location, AppRoutes.signUp);

      // The terms box starts unticked: consent is never given by default.
      await ui.press(l.authCreateAccountCta);
      await ui.expectMessage(l.errorTermsRequired);
      expect(find.byIcon(Icons.check), findsNothing);
      await ui.tap(find.byKey(const Key('termsCheckbox')));

      // Nothing else filled in: the password rule is the first thing the app checks itself.
      await ui.press(l.authCreateAccountCta);
      await ui.expectMessage(l.errorPasswordRequirements);

      await ui.enter(ui.field(l.authFullName), 'Asha Kumar');
      await ui.enter(ui.field(l.commonEmail), 'not-an-email');
      await ui.enter(ui.field(l.commonPassword), testPassword);
      await ui.press(l.authCreateAccountCta);
      await ui.expectMessage('Enter a valid email address.');

      await ui.enter(ui.field(l.commonEmail), testEmail);
      await ui.enter(ui.field(l.commonPassword), 'short');
      await ui.press(l.authCreateAccountCta);
      await ui.expectMessage(l.errorPasswordRequirements);

      await ui.enter(ui.field(l.commonPassword), testPassword);
      await ui.tap(find.byKey(const Key('termsCheckbox'))); // un-tick: refused
      await ui.press(l.authCreateAccountCta);
      await ui.expectMessage(l.errorTermsRequired);
      expect(ui.location, AppRoutes.signUp);

      await ui.tap(find.byKey(const Key('termsCheckbox')));
      await ui.press(l.authCreateAccountCta);
      expect(ui.location, AppRoutes.dashboard);
      expect(find.text(l.dashboardUpcoming), findsOneWidget);

      // Next launch: straight to the dashboard, no onboarding.
      await app.relaunch(tester);
      expect(ui.location, AppRoutes.dashboard);
    });

    appTest('Skip goes to sign-in and onboarding stays done', (tester, app) async {
      final ui = await app.launch(tester);
      await ui.tapText(ui.l.commonSkip);
      expect(ui.location, AppRoutes.signIn);

      await app.relaunch(tester);
      expect(ui.location, AppRoutes.signIn);
    });

    appTest('onboarding can be replayed from Settings', (tester, app) async {
      final ui = await app.launchSignedIn(tester);
      await ui.tab(AppTab.settings);
      await ui.tapText(ui.l.settingsReplayOnboarding);
      expect(ui.location, AppRoutes.onboarding);

      await ui.tapText(ui.l.commonSkip);
      expect(ui.location, AppRoutes.dashboard, reason: 'still signed in');
    });
  });

  group('sign-in and sign-out', () {
    appTest('rejects bad credentials, signs in, signs out', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});

      await ui.signIn(email: 'nope', password: testPassword);
      await ui.expectMessage('Enter a valid email address.');
      await ui.signIn(password: '123');
      await ui.expectMessage('Incorrect email or password.');
      expect(ui.location, AppRoutes.signIn);

      await ui.signIn();
      expect(ui.location, AppRoutes.dashboard);

      await ui.signOut();
      expect(ui.location, AppRoutes.signIn);
      expect(app.auth.isSignedIn, isFalse);
      expect(app.notifications.cleared, 1, reason: 'the last person’s notifications were left on the phone');

      await app.relaunch(tester);
      expect(ui.location, AppRoutes.signIn);
    });

    appTest('a sign-in restored at launch starts push and reminders again', (tester, app) async {
      app.push
        ..available = true
        ..currentToken = 'phone-token';
      final devices = app.backend.createDeviceRepository() as FakeDeviceRepository;
      final ui = await app.launchSignedIn(tester);
      expect(devices.registered, contains('phone-token'));

      devices.registered.clear();
      final askedBefore = app.notifications.permissionRequests;
      await app.relaunch(tester);

      expect(ui.location, AppRoutes.dashboard);
      expect(devices.registered, contains('phone-token'), reason: 'the phone was not registered for push again');
      expect(app.notifications.permissionRequests, greaterThan(askedBefore), reason: 'reminders were not set up again');
    });

    appTest('Google sign-in works; Apple and Microsoft are switched off', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      for (final provider in [SocialProvider.apple, SocialProvider.microsoft]) {
        final button = tester.widget<OutlinedButton>(find.descendant(
          of: find.byWidgetPredicate((w) => w is SocialButton && w.provider == provider),
          matching: find.byWidgetPredicate((w) => w is OutlinedButton),
        ));
        expect(button.onPressed, isNull, reason: '$provider is not live yet');
      }
      await ui.tapText(ui.l.authContinueWithGoogle);
      expect(ui.location, AppRoutes.dashboard);
    });

    appTest('guards: signed out cannot reach the app, signed in cannot reach sign-in', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      for (final path in [AppRoutes.dashboard, AppRoutes.asset('a_0'), AppRoutes.profile, AppRoutes.security]) {
        await ui.open(path);
        expect(ui.location, AppRoutes.signIn, reason: path);
      }
      await ui.signIn();
      for (final path in [AppRoutes.signIn, AppRoutes.signUp, AppRoutes.onboarding]) {
        await ui.open(path);
        expect(ui.location, AppRoutes.dashboard, reason: path);
      }
    });
  });

  group('password reset', () {
    appTest('email → code → new password → sign in', (tester, app) async {
      final ui = await app.launch(tester, prefs: {'onboarding_complete': true});
      final l = ui.l;
      await ui.tapText(l.commonForgotPassword);

      await ui.enter(ui.field(l.commonEmail), 'bad');
      await ui.press(l.authForgotSendCode);
      await ui.expectMessage('Enter a valid email address.');

      await ui.enter(ui.field(l.commonEmail), testEmail);
      await ui.press(l.authForgotSendCode);
      expect(ui.location, AppRoutes.verifyOtpPattern);
      expect(find.text(l.authOtpSubtitle(testEmail)), findsOneWidget);

      // Resend is offered once the countdown runs out.
      expect(find.text(l.authOtpResend), findsNothing);
      await tester.pump(const Duration(seconds: 61));
      await ui.tapText(l.authOtpResend);
      expect(find.text(l.authOtpResend), findsNothing, reason: 'the countdown restarted');

      await tester.enterText(find.byType(TextField).hitTestable(at: Alignment.center).first, '123');
      await ui.press(l.authOtpVerify);
      await ui.expectMessage('Enter the 6-digit code.');

      await tester.enterText(find.byType(TextField).first, '123456');
      await ui.press(l.authOtpVerify);
      expect(ui.location, AppRoutes.resetPassword);

      await ui.enter(ui.field(l.authNewPassword), 'password');
      await ui.enter(ui.field(l.authConfirmPassword), 'password');
      await ui.press(l.authResetCta);
      await ui.expectMessage(l.errorPasswordRequirements);

      await ui.enter(ui.field(l.authNewPassword), 'Password1');
      await ui.enter(ui.field(l.authConfirmPassword), 'Password2');
      await ui.press(l.authResetCta);
      await ui.expectMessage(l.errorPasswordMismatch);

      await ui.enter(ui.field(l.authConfirmPassword), 'Password1');
      await ui.press(l.authResetCta);
      expect(ui.location, AppRoutes.signIn);
      expect(find.byType(PrimaryButton), findsOneWidget);
    });
  });
}
