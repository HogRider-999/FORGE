import 'package:integration_test/integration_test.dart';

import '../test/forge_v5_test.dart' as forge_v5_test;
import '../test/sleep_wake_day_test.dart' as wake;

import '../test/nutrition_intelligence_test.dart' as nutrition;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  forge_v5_test.main();
  wake.main();
  nutrition.main();
}
