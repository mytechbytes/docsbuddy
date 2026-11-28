import 'account_flows.dart';
import 'asset_flows.dart';
import 'known_issues.dart';
import 'auth_flows.dart';
import 'browse_flows.dart';
import 'resilience_flows.dart';
import '../support/harness.dart';

/// Every end-to-end flow. Shared by the on-device runner and the headless one.
void allFlows() {
  group('auth', authFlows);
  group('assets', assetFlows);
  group('browse', browseFlows);
  group('account', accountFlows);
  group('resilience', resilienceFlows);
  group('known issues', knownIssues);
}
