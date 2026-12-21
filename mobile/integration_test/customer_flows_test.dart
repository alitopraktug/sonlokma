// Emülatör/cihaz açıkken: flutter test integration_test/customer_flows_test.dart
import 'package:integration_test/integration_test.dart';

import '../test/e2e/customer_flows.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  customerFlows();
}
