import 'package:docsbuddy/core/notifications/notification_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/test_app.dart';

class _MockPlugin extends Mock implements FlutterLocalNotificationsPlugin {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockPlugin plugin;
  late LocalNotificationService service;

  setUpAll(() => registerFallbackValue(const InitializationSettings()));

  setUp(() {
    plugin = _MockPlugin();
    when(() => plugin.initialize(any(), onDidReceiveNotificationResponse: any(named: 'onDidReceiveNotificationResponse')))
        .thenAnswer((_) async => true);
    when(() => plugin.cancel(any())).thenAnswer((_) async {});
    when(() => plugin.cancelAll()).thenAnswer((_) async {});
    when(() => plugin.pendingNotificationRequests()).thenAnswer((_) async => const [
          PendingNotificationRequest(11, 'Car — Service', 'Due tomorrow', 'asset/1'),
          PendingNotificationRequest(12, 'Car — Insurance', 'Due today', 'asset/1'),
        ]);
    service = LocalNotificationService(plugin, logger: RecordingLogger());
  });

  test('rescheduling cancels only what is still waiting, never what is already on screen', () async {
    await service.replaceAll(const []);

    verify(() => plugin.cancel(11)).called(1);
    verify(() => plugin.cancel(12)).called(1);
    verifyNever(() => plugin.cancelAll());
  });

  test('clearing removes everything, shown notifications included', () async {
    await service.clearAll();

    verify(() => plugin.cancelAll()).called(1);
  });
}
