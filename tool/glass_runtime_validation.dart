// QA-only dispatcher: compile once, verify both real controls and production UI.
// The delivered application is still built separately from lib/main.dart.
import 'dart:io';

import 'application_glass_validation.dart' as application;
import 'interactive_glass_validation.dart' as controls;

Future<void> main() =>
    Platform.environment['COUNTDOWN_GLASS_SCENE'] == 'application'
    ? application.main()
    : controls.main();
