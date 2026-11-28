// How a test "uses" the app: find things the way a person would, tap them, and wait for the app to settle.
// Copy comes from AppLocalizations, so rewording a string does not break the flows.
import 'package:docsbuddy/app.dart';
import 'package:docsbuddy/core/l10n/l10n.dart';
import 'package:docsbuddy/core/widgets/app_text_field.dart';
import 'package:docsbuddy/core/widgets/buttons.dart';
import 'package:docsbuddy/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Bottom navigation, in order.
enum AppTab { home, rooms, assets, family, settings }

const testEmail = 'asha@example.com';
const testPassword = 'Secret#123';

class Robot {
  Robot(this.tester);

  final WidgetTester tester;

  /// The strings the app is currently showing.
  AppLocalizations l = lookupAppLocalizations(const Locale('en'));

  // ── waiting ──

  /// Pumps until nothing is loading and no frame has been pending for a little longer than the slowest simulated
  /// backend call.
  Future<void> idle({Duration timeout = const Duration(seconds: 90)}) async {
    const step = Duration(milliseconds: 100);
    var quiet = 0;
    for (var elapsed = Duration.zero; elapsed < timeout; elapsed += step) {
      await tester.pump(step);
      final busy = tester.binding.hasScheduledFrame || find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
      quiet = busy ? 0 : quiet + 1;
      if (quiet >= 9) return;
    }
    fail('The app was still busy after $timeout.');
  }

  // ── finding and touching ──

  /// Scrolls the current screen until [target] is built and can be hit.
  Future<void> reveal(Finder target) async {
    if (target.evaluate().isEmpty) {
      // On a device the keyboard can cover most of a form; put it away before looking further down.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 600));
      final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
      for (final dy in const [-250.0, 250.0]) {
        for (var i = 0; i < 20 && target.evaluate().isEmpty && vertical.evaluate().isNotEmpty; i++) {
          await tester.drag(vertical.last, Offset(0, dy), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
    }
    expect(target, findsWidgets, reason: 'Nothing on screen matches $target');
    if (target.hitTestable().evaluate().isEmpty) {
      _messenger?.removeCurrentSnackBar();
      await tester.ensureVisible(target.first);
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> tap(Finder target, {bool settle = true}) async {
    await reveal(target);
    expect(target.hitTestable(), findsWidgets, reason: '$target is on screen but cannot be tapped');
    await tester.tap(target.hitTestable().first);
    if (settle) {
      await idle();
    } else {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapText(String text, {bool settle = true}) => tap(find.text(text), settle: settle);

  Future<void> tapIcon(IconData icon) => tap(find.byIcon(icon));

  /// The app's main call-to-action button with [label].
  Future<void> press(String label) => tap(find.widgetWithText(PrimaryButton, label));

  /// An [AppTextField] by the label above it.
  Finder field(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
        matching: find.byType(TextField),
      );

  /// Any text field by its placeholder.
  Finder hinted(String hint) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

  Future<void> enter(Finder target, String text) async {
    await reveal(target);
    await tester.enterText(target.first, text);
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Long-press drag, e.g. reordering a list.
  Future<void> drag(Finder target, Offset by) async {
    final gesture = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(by / 10);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await idle();
  }

  // ── navigation ──

  Future<void> tab(AppTab tab) => tap(find.byType(NavigationDestination).at(tab.index));

  /// The system back button / gesture.
  Future<void> systemBack() async {
    await tester.binding.handlePopRoute();
    await idle();
  }

  /// The back arrow in the app bar.
  Future<void> back() => tap(find.byWidgetPredicate((w) => w is BackButton || (w is Icon && w.icon == Icons.arrow_back)));

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(DocsBuddyApp)), listen: false);

  GoRouter get router => container.read(routerProvider);

  /// The route of the screen on top, as declared in [AppRoutes] (`/asset/:id`, not `/asset/42`).
  String get location => router.routerDelegate.currentConfiguration.last.route.path;

  /// Follows a link to [path], as a notification or app link would.
  Future<void> open(String path) async {
    router.go(path);
    await idle();
  }

  /// Opens [path] on top of the current screen, as tapping a row that leads there would.
  Future<void> visit(String path, {Object? extra}) async {
    router.push<void>(path, extra: extra).ignore();
    await idle();
  }

  // ── messages ──

  ScaffoldMessengerState? get _messenger {
    final found = find.byType(ScaffoldMessenger);
    return found.evaluate().isEmpty ? null : tester.state<ScaffoldMessengerState>(found.last);
  }

  Future<void> clearMessages() async {
    _messenger?.clearSnackBars();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder snack(String text) => find.descendant(of: find.byType(SnackBar), matching: find.text(text));

  /// A snackbar saying [text] is showing; it is then dismissed so the next one can be told apart.
  Future<void> expectMessage(String text) async {
    expect(snack(text), findsOneWidget);
    await clearMessages();
  }

  // ── common journeys ──

  Future<void> signIn({String email = testEmail, String password = testPassword}) async {
    await enter(field(l.commonEmail), email);
    await enter(field(l.commonPassword), password);
    await press(l.authSignInCta);
  }

  Future<void> signOut() async {
    await tab(AppTab.settings);
    await tapText(l.commonSignOut);
  }
}
