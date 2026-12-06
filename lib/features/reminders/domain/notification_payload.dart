import '../../../routing/app_routes.dart';

/// The payload of a reminder notification: the asset it is about (`asset/<id>`), as `reminder_alerts.dart` writes it.
String assetPayload(String assetId) => 'asset/$assetId';

/// Where tapping a notification with [payload] goes; null for one that names nothing.
String? locationForPayload(String? payload) {
  if (payload == null || !payload.startsWith('asset/')) return null;
  final id = payload.substring('asset/'.length);
  return id.isEmpty ? null : AppRoutes.asset(id);
}
