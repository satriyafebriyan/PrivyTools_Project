import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/theme/theme_controller.dart';
import 'features/history/history_service.dart';
import 'features/notes/notes_service.dart';
import 'features/shopping/shopping_service.dart';
import 'features/word_to_pdf/word_to_pdf_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = ThemeController();
  await Future.wait([
    themeController.load(),
    WordToPdfPreferences.instance.load(),
    HistoryService.instance.load(),
    NotesService.instance.load(),
    ShoppingService.instance.load(),
  ]);

  runApp(
    PrivyToolsApp(
      themeController: themeController,
      wordToPdfPreferences: WordToPdfPreferences.instance,
    ),
  );
}
