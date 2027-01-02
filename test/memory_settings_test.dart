import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfreor/screens/settings/settings_cards.dart';
import 'package:pdfreor/services/editor_settings_service.dart';

void main() {
  test('EditorSettings round-trips and clamps memory cache settings', () {
    const settings = EditorSettings(
      maxMountedCleanTabs: 5,
      perTabMemoryCacheMb: 128,
    );
    final restored = EditorSettings.fromJson(settings.toJson());
    expect(restored.maxMountedCleanTabs, 5);
    expect(restored.perTabMemoryCacheMb, 128);

    // Defaults when absent from legacy JSON
    final legacy = EditorSettings.fromJson(const {});
    expect(legacy.maxMountedCleanTabs, 3);
    expect(legacy.perTabMemoryCacheMb, 64);

    // Out-of-range values clamped safely
    final clampedLow = EditorSettings.fromJson(const {
      'maxMountedCleanTabs': 0,
      'perTabMemoryCacheMb': 4,
    });
    expect(clampedLow.maxMountedCleanTabs, 1);
    expect(clampedLow.perTabMemoryCacheMb, 32);

    final clampedHigh = EditorSettings.fromJson(const {
      'maxMountedCleanTabs': 99,
      'perTabMemoryCacheMb': 9999,
    });
    expect(clampedHigh.maxMountedCleanTabs, 10);
    expect(clampedHigh.perTabMemoryCacheMb, 256);
  });

  testWidgets('MemoryPerformanceCard updates tabs, cache MB, and shows peak summary', (tester) async {
    int? selectedTabs;
    int? selectedCache;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MemoryPerformanceCard(
            maxMountedCleanTabs: 3,
            perTabMemoryCacheMb: 64,
            onMaxTabsChanged: (v) => selectedTabs = v,
            onCacheMbChanged: (v) => selectedCache = v,
          ),
        ),
      ),
    );

    expect(find.textContaining('3 × 64 MB = 192 MB'), findsOneWidget);

    await tester.tap(find.text('5 tabs'));
    await tester.pump();
    expect(selectedTabs, 5);

    await tester.tap(find.text('128 MB'));
    await tester.pump();
    expect(selectedCache, 128);
  });
}
