import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/l10n.dart';
import 'core/l10n/language_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/settings/application/appearance_controller.dart';
import 'features/shell/application/signed_in_services.dart';
import 'features/settings/domain/appearance.dart';
import 'features/security/presentation/app_lock_gate.dart';
import 'routing/app_router.dart';

class DocsBuddyApp extends ConsumerWidget {
  const DocsBuddyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(signedInServicesProvider);
    return MaterialApp.router(
      title: 'DocsBuddy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: switch (ref.watch(appearanceProvider)) {
        AppearanceMode.system => ThemeMode.system,
        AppearanceMode.light => ThemeMode.light,
        AppearanceMode.dark => ThemeMode.dark,
      },
      // Null (automatic) follows the device and falls back to English when the
      // device language isn't one we translate.
      locale: ref.watch(languageProvider).locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: ref.watch(routerProvider),
      // Above the Navigator, so the app lock covers every screen.
      builder: (context, child) => AppLockGate(child: child ?? const SizedBox.shrink()),
    );
  }
}
