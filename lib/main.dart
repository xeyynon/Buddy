import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/app.dart';
import 'app/app_state.dart';
import 'core/storage/key_value_store.dart';
import 'core/storage/timetable_repository.dart';
import 'features/import/ocr/ocr_screenshot_importer.dart';
import 'features/import/seed_templates.dart';
import 'features/import/slot_template.dart';
import 'features/reminders/local_reminder_service.dart';
import 'features/reminders/plugin_notification_platform.dart';
import 'features/settings/reminder_settings_store.dart';

/// Composition root: the one place real services are chosen (DEC-021).
/// Reminders: [LocalReminderService] (DEC-022). Screenshots: [OcrScreenshotImporter]
/// with ML Kit on the phone (DEC-025).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SharedPreferencesStore.open();

  List<SlotTemplate> layouts;
  try {
    layouts = await SeedTemplates.load(rootBundle);
  } on Object {
    // A broken shipped file is a build error caught by tests; the copy-page
    // import still works from the page's own times without the cross-check.
    layouts = const [];
  }

  final state = AppState(
    repository: TimetableRepository(store),
    settingsStore: ReminderSettingsStore(store),
    reminders: LocalReminderService(PluginNotificationPlatform()),
    screenshots: OcrScreenshotImporter(),
    layouts: layouts,
  );
  await state.loadAppearance();
  runApp(FasdApp(state: state));
  await state.start();
}
