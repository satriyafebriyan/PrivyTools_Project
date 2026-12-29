import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/theme/theme_controller.dart';
import 'features/word_to_pdf/word_to_pdf_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = ThemeController();
  await themeController.load();
  await WordToPdfPreferences.instance.load();

  runApp(
    PrivyToolsApp(
      themeController: themeController,
      wordToPdfPreferences: WordToPdfPreferences.instance,
    ),
  );
}
