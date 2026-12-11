import 'package:integration_test/integration_test.dart';

import '../test/forge_v5_test.dart' as forge_v5_test;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  forge_v5_test.main();
}
