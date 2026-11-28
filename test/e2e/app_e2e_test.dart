// The end-to-end flows in integration_test/, run headless so `flutter test` (and CI) covers them without a device.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/flows/all_flows.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The real typeface, so text takes the room it takes on a phone.
    final font = FontLoader('PlusJakartaSans')
      ..addFont(File('assets/fonts/PlusJakartaSans-Variable.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    await font.load();
  });

  allFlows();
}
