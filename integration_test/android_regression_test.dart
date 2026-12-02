import 'package:integration_test/integration_test.dart';

import '../test/app_shell_test.dart' as app_shell_test;
import '../test/app_test.dart' as app_test;
import '../test/backup_export_test.dart' as backup_export_test;
import '../test/backup_page_test.dart' as backup_page_test;
import '../test/backup_restore_test.dart' as backup_restore_test;
import '../test/database_test.dart' as database_test;
import '../test/empty_state_test.dart' as empty_state_test;
import '../test/exercise_page_test.dart' as exercise_page_test;
import '../test/exercise_repository_test.dart' as exercise_repository_test;
import '../test/program_page_test.dart' as program_page_test;
import '../test/program_repository_test.dart' as program_repository_test;
import '../test/rest_timer_test.dart' as rest_timer_test;
import '../test/workout_page_test.dart' as workout_page_test;
import '../test/workout_repository_test.dart' as workout_repository_test;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  app_shell_test.main();
  app_test.main();
  backup_export_test.main();
  backup_page_test.main();
  backup_restore_test.main();
  database_test.main();
  empty_state_test.main();
  exercise_page_test.main();
  exercise_repository_test.main();
  program_page_test.main();
  program_repository_test.main();
  rest_timer_test.main();
  workout_page_test.main();
  workout_repository_test.main();
}
