import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_controller.dart';
import '../features/word_to_pdf/word_to_pdf_preferences.dart';
import 'router.dart';

/// Root widget for PrivyTools configured with Material Design 3 and GoRouter.
class PrivyToolsApp extends StatefulWidget {
  const PrivyToolsApp({
    super.key,
    required this.themeController,
    this.wordToPdfPreferences,
    this.showSplash = true,
  });

  final ThemeController themeController;
  final WordToPdfPreferences? wordToPdfPreferences;
  final bool showSplash;

  @override
  State<PrivyToolsApp> createState() => _PrivyToolsAppState();
}

class _PrivyToolsAppState extends State<PrivyToolsApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = createAppRouter(
      themeController: widget.themeController,
      wordToPdfPreferences:
          widget.wordToPdfPreferences ?? WordToPdfPreferences.instance,
      showSplash: widget.showSplash,
    );
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.themeController,
      builder: (context, _) {
        return MaterialApp.router(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: widget.themeController.themeMode,
          routerConfig: _router,
        );
      },
    );
  }
}
