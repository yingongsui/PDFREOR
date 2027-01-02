import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfreor/main.dart';
import 'package:pdfreor/screens/settings/settings_cards.dart';
import 'package:pdfreor/screens/settings/settings_widgets.dart';
import 'package:pdfreor/screens/settings_screen.dart';
import 'package:pdfreor/services/editor_settings_service.dart';

void main() {
  test('PDFREORApp uses Dodger Blue (#1E90FF) as primary theme color', () {
    expect(PDFREORApp.kDodgerBlue, const Color(0xFF1E90FF));
  });

  testWidgets('SettingsScreen renders Dodger Blue card UI without check icons and shows v1.6.2', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: PDFREORApp.kDodgerBlue,
          ).copyWith(primary: PDFREORApp.kDodgerBlue),
        ),
        home: Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: const SettingsPanelContent(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Editor & Annotation'), findsOneWidget);
    expect(find.text('Permissions'), findsNothing);
    expect(find.text('Local File Access'), findsNothing);

    // Font & Annotation Mode cards use pure highlight selection (no checkmark / radio icons)
    expect(find.byType(SelectableSettingsOptionCard), findsWidgets);
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    expect(find.byIcon(Icons.radio_button_checked_rounded), findsNothing);

    // Unified SettingsActionButton used across LatexOperatorsCard, ThumbnailCacheCard, HiddenFoldersCard
    await tester.scrollUntilVisible(
      find.text('Add Operator'),
      250,
      scrollable: find.byType(Scrollable),
    );
    expect(find.widgetWithText(SettingsActionButton, 'Add Operator'), findsOneWidget);
    expect(find.widgetWithText(SettingsActionButton, 'Reorder List'), findsOneWidget);
    expect(find.widgetWithText(SettingsActionButton, 'Reset Defaults'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Clear Cache'),
      150,
      scrollable: find.byType(Scrollable),
    );
    expect(find.widgetWithText(SettingsActionButton, 'Clear Cache'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Add Folder'),
      150,
      scrollable: find.byType(Scrollable),
    );
    expect(find.widgetWithText(SettingsActionButton, 'Add Folder'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Version 1.6.2'),
      300,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Version 1.6.2'), findsOneWidget);
    expect(find.textContaining('Stylus palm rejection'), findsNothing);
  });

  testWidgets('SettingsScreen updates Live Font Preview and Annotation Mode via selectable cards', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SettingsPanelContent()),
      ),
    );
    await tester.pump();

    Text previewText() => tester.widget<Text>(
          find.text('One more time, 1 more chance.'),
        );

    expect(previewText().style?.fontFamily, AppFontFamily.sansSerif.fontFamily);

    await tester.tap(find.text('Serif'));
    await tester.pump();
    expect(previewText().style?.fontFamily, AppFontFamily.serif.fontFamily);
    expect(
      previewText().style?.fontFamilyFallback,
      AppFontFamily.serif.fontFamilyFallback,
    );

    await tester.tap(find.text('Monospace'));
    await tester.pump();
    expect(previewText().style?.fontFamily, AppFontFamily.monospace.fontFamily);
    expect(
      previewText().style?.fontFamilyFallback,
      AppFontFamily.monospace.fontFamilyFallback,
    );

    await tester.scrollUntilVisible(
      find.text('Always Advanced'),
      220,
      scrollable: find.byType(Scrollable),
    );
    await tester.ensureVisible(find.text('Always Advanced'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Always Advanced'));
    await tester.pump();
    final modeCard = tester.widget<AnnotationPersistenceModeCard>(
      find.byType(AnnotationPersistenceModeCard),
    );
    expect(modeCard.selectedMode, AnnotationPersistenceMode.alwaysEditable);
  });
}
