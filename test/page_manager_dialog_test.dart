import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfreor/widgets/pdf_page_manager_dialog.dart';

void main() {
  testWidgets(
    'PdfPageManagerDialog sizes responsively below top bar and tab bar on desktop',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog<PageManagerResult>(
                  context: context,
                  builder: (_) => const PdfPageManagerDialog(
                    totalPages: 12,
                    currentPage: 1,
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final dialogBox = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(SizedBox),
      ).first;
      final rect = tester.getRect(dialogBox);

      // Positioned below AppBar (56) + TabBar (42) + topGap (10) = 108
      expect(rect.top, closeTo(108.0, 0.5));
      expect(rect.width, closeTo(1180.0, 0.5));
      // Available height = 800 - 98 = 702; usable = 680; 95% of 702 = 666.9
      expect(rect.height, closeTo(702.0 * 0.95, 0.5));
      expect(rect.bottom, lessThanOrEqualTo(800.0 - 12.0));

      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 8);
    },
  );
}
