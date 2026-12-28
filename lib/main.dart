import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'screens/home_screen.dart';
import 'services/editor_settings_service.dart';
import 'services/pdf_scanner_service.dart';
import 'services/pdf_system_font_service.dart';
import 'services/pdf_tab_manager.dart';
import 'services/reading_progress_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Future.wait([
    pdfrxFlutterInitialize()
        .then((_) => PdfSystemFontService.instance.init())
        .catchError((e) => debugPrint('Font service init warning: $e')),
    PdfScannerService.instance
        .loadLibraryBootstrap()
        .then<void>((_) {})
        .catchError((e) => debugPrint('Library bootstrap init warning: $e')),
    PdfTabManager.instance
        .init()
        .catchError((e) => debugPrint('Tab manager init warning: $e')),
    ReadingProgressService.instance
        .init()
        .catchError((e) => debugPrint('Reading progress init warning: $e')),
    EditorSettingsService.loadSettings()
        .then<void>((_) {})
        .catchError((e) => debugPrint('Settings init warning: $e')),
  ]);
  runApp(const PDFREORApp());
}

class PDFREORApp extends StatelessWidget {
  const PDFREORApp({super.key});

  static const Color _dodgerBlue = Color(0xFF1E90FF);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final seeded = ColorScheme.fromSeed(
      seedColor: _dodgerBlue,
      brightness: brightness,
    );
    final colorScheme = seeded.copyWith(
      primary: isDark ? const Color(0xFF5CAEFF) : _dodgerBlue,
      onPrimary: isDark ? const Color(0xFF002F5C) : Colors.white,
    );
    final overlayBrightness = isDark ? Brightness.light : Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarIconBrightness: overlayBrightness,
          systemNavigationBarIconBrightness: overlayBrightness,
        ),
      ),
      cardTheme: const CardThemeData(
        clipBehavior: Clip.antiAlias,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PDFREOR',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}
