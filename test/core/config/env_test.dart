import 'package:docsbuddy/core/config/env.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('a sign-in in the browser returns through the custom scheme on every platform', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(Env.authRedirectUrl, Env.authRedirectScheme);
    }
  });

  test('without an address for the server the in-memory backend is used', () {
    expect(Env.hasApi, isFalse);
    expect(Env.backend, BackendKind.fake);
  });
}
