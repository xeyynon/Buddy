// Host side of `flutter drive` for integration_test/ocr_accuracy_test.dart:
// writes the test's reportData to build/integration_response_data.json.
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
