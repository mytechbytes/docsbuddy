import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/language_controller.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/providers/core_providers.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../settings/application/settings_providers.dart';
import '../domain/reminder_alerts.dart';

/// Keeps OS-level local notifications in step with the reminder set and the
/// user's quiet hours. Watch it from the signed-in shell to activate.
final reminderNotificationSyncProvider = Provider.autoDispose<void>((ref) {
  // The notifications carry this person's asset names: when the sync ends (signing out), none may stay, whether still
  // scheduled or already shown.
  final service = ref.read(notificationServiceProvider);
  ref.onDispose(service.clearAll);
  // Scheduled notifications are silently dropped without permission, so it is asked for before relying on them (the
  // system shows its prompt once; afterwards this returns the answer without showing anything).
  unawaited(service.requestPermission());

  void reschedule() {
    final reminders = ref.read(upcomingRemindersProvider).value;
    if (reminders == null) return;
    final prefs = ref.read(notificationPrefsProvider).value;
    final l10n = ref.read(appLocalizationsProvider);
    final alerts = buildReminderAlerts(
      reminders,
      dueText: (days) => days == 0 ? l10n.notificationDueToday : l10n.notificationDueInDays(days),
      now: ref.read(clockProvider)(),
      quietStart: prefs?.quietStart,
      quietEnd: prefs?.quietEnd,
    );
    ref.read(notificationServiceProvider).replaceAll(alerts);
  }

  ref.listen(upcomingRemindersProvider, (_, _) => reschedule(), fireImmediately: true);
  ref.listen(notificationPrefsProvider, (_, _) => reschedule());
  // Already-scheduled notifications carry their text, so a language change has
  // to replace them.
  ref.listen(appLocalizationsProvider, (_, _) => reschedule());
});
