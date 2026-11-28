// End-to-end tests on a device or simulator:
//   flutter test integration_test/app_test.dart -d <device id>
// The same flows run without a device from test/e2e/app_e2e_test.dart. See docs/e2e-testing.md.
import 'package:integration_test/integration_test.dart';

import 'flows/all_flows.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  allFlows();
}
