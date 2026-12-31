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
      scaffoldBackgroundColor: isDark
          ? const Color(0xFF101318)
          : const Color(0xFFF6F8FC),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1.5,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: colorScheme.onSurface,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarIconBrightness: overlayBrightness,
          systemNavigationBarIconBrightness: overlayBrightness,
        ),
      ),
      cardTheme: CardThemeData(
        clipBehavior: Clip.antiAlias,
        color: isDark ? const Color(0xFF181C22) : Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        elevation: 6,
        color: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        thickness: 1,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        textStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2B313B) : const Color(0xFF1F242D),
          borderRadius: BorderRadius.circular(8),
        ),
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
