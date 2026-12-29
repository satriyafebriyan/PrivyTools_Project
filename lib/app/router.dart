import 'package:go_router/go_router.dart';

import '../core/theme/theme_controller.dart';
import '../features/background_remover/background_remover_screen.dart';
import '../features/compressor/compressor_screen.dart';
import '../features/document_scanner/document_scanner_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/image_resizer/image_resizer_screen.dart';
import '../features/image_to_pdf/image_to_pdf_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/ocr/ocr_screen.dart';
import '../features/qr_tools/qr_tools_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shopping/shopping_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/word_to_pdf/word_to_pdf_preferences.dart';
import '../features/word_to_pdf/word_to_pdf_screen.dart';
import '../models/tool_item.dart';
import '../shared/widgets/app_shell.dart';

/// Creates the application router with splash loading, bottom navigation, and all 8 tool routes.
GoRouter createAppRouter({
  required ThemeController themeController,
  WordToPdfPreferences? wordToPdfPreferences,
  bool showSplash = true,
}) {
  final pdfPrefs = wordToPdfPreferences ?? WordToPdfPreferences.instance;
  return GoRouter(
    initialLocation: showSplash ? '/splash' : '/home',
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => SettingsScreen(
                  themeController: themeController,
                  wordToPdfPreferences: pdfPrefs,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: ToolCatalog.imageCompressor.route,
        builder: (context, state) => const CompressorScreen(),
      ),
      GoRoute(
        path: ToolCatalog.imageToPdf.route,
        builder: (context, state) => const ImageToPdfScreen(),
      ),
      GoRoute(
        path: ToolCatalog.backgroundRemover.route,
        builder: (context, state) => const BackgroundRemoverScreen(),
      ),
      GoRoute(
        path: ToolCatalog.wordToPdf.route,
        builder: (context, state) => WordToPdfScreen(preferences: pdfPrefs),
      ),
      GoRoute(
        path: ToolCatalog.imageResizer.route,
        builder: (context, state) => const ImageResizerScreen(),
      ),
      GoRoute(
        path: ToolCatalog.ocrText.route,
        builder: (context, state) => const OcrScreen(),
      ),
      GoRoute(
        path: ToolCatalog.documentScanner.route,
        builder: (context, state) => const DocumentScannerScreen(),
      ),
      GoRoute(
        path: ToolCatalog.qrTools.route,
        builder: (context, state) => const QrToolsScreen(),
      ),
      GoRoute(
        path: ToolCatalog.notes.route,
        builder: (context, state) => const NotesScreen(),
      ),
      GoRoute(
        path: ToolCatalog.shopping.route,
        builder: (context, state) => const ShoppingScreen(),
      ),
    ],
  );
}
