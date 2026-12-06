import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:url_launcher/url_launcher.dart';

/// Takes the person to a sign-in page in the system's browser and waits for it to send them back to the app.
abstract interface class OAuthBrowser {
  /// Opens [start]; completes with the address the browser returned to, or throws if it was not.
  Future<Uri> authenticate(Uri start, {required String returnTo, Duration wait = const Duration(minutes: 10)});
}

/// Opens the page with the system browser and listens for the app's own address, which the browser is sent to.
class SystemOAuthBrowser implements OAuthBrowser {
  SystemOAuthBrowser({AppLinks? links}) : _links = links ?? AppLinks();

  final AppLinks _links;

  @override
  Future<Uri> authenticate(Uri start, {required String returnTo, Duration wait = const Duration(minutes: 10)}) async {
    final back = Uri.parse(returnTo);
    final arrived = Completer<Uri>();
    final sub = _links.uriLinkStream.listen((uri) {
      if (uri.scheme == back.scheme && uri.host == back.host && uri.path == back.path && !arrived.isCompleted) {
        arrived.complete(uri);
      }
    });
    try {
      if (!await launchUrl(start, mode: LaunchMode.externalApplication)) {
        throw StateError('The browser could not be opened.');
      }
      return await arrived.future.timeout(wait);
    } finally {
      await sub.cancel();
      // Close the browser tab the sign-in left open.
      try {
        await closeInAppWebView();
      } catch (_) {
        // Not an in-app view: nothing to close.
      }
    }
  }
}
