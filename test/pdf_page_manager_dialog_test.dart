import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfreor/widgets/pdf_page_manager_dialog.dart';

void main() {
  for (final size in [const Size(800, 1280), const Size(1280, 800)]) {
    testWidgets(
      'PdfPageManagerDialog sits below tab bar and spans ~95% available height at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showDialog<PageManagerResult>(
                      context: context,
                      useSafeArea: false,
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
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        const topBarBottom = kToolbarHeight + 42.0;
        final availableHeight = size.height - topBarBottom;
        final dialogCard = find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first;
        final dialogRect = tester.getRect(dialogCard);

        expect(dialogRect.top, closeTo(topBarBottom + 10.0, 0.5));
        expect(dialogRect.height, closeTo(availableHeight * 0.95, 1.0));

        final grid = tester.widget<GridView>(find.byType(GridView));
        final delegate =
            grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        final expectedCols = size.width >= 900 ? 5 : 4;
        expect(delegate.crossAxisCount, expectedCols);
      },
    );
  }
}
