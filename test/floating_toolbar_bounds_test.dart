import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfreor/models/editor_models.dart';
import 'package:pdfreor/widgets/pdf_floating_toolbar.dart';

void main() {
  testWidgets(
    'PdfFloatingToolbar clamps to actual available area bounds and passes through empty taps',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      int backgroundTaps = 0;

      Widget buildHost({
        required Offset initialPos,
        required bool collapsed,
      }) {
        return MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: const Text('Viewer')),
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => backgroundTaps++,
                    child: const SizedBox.expand(),
                  ),
                ),
                PdfFloatingToolbar(
                  activeTool: EditorTool.pen,
                  activeShape: ShapeType.rectangle,
                  activeColor: Colors.black,
                  activeStrokeWidth: 3.0,
                  isStylusDetected: false,
                  stylusOnlyMode: false,
                  canUndo: false,
                  initialPosition: initialPos,
                  initialIsCollapsed: collapsed,
                  onToolSelected: (_) {},
                  onShapeSelected: (_) {},
                  onColorSelected: (_) {},
                  onStrokeWidthSelected: (_) {},
                  onStylusOnlyModeToggled: (_) {},
                  onUndo: () {},
                  onManagePages: () {},
                  onSave: () => true,
                ),
              ],
            ),
          ),
        );
      }

      // 1. Top clamp allows reaching 8px below AppBar (not stuck at 50px).
      await tester.pumpWidget(
        buildHost(initialPos: const Offset(12, 0), collapsed: false),
      );
      await tester.pumpAndSettle();

      final bodyRect = tester.getRect(find.byType(PdfFloatingToolbar));
      final toolbarCardFinder = find
          .descendant(
            of: find.byType(PdfFloatingToolbar),
            matching: find.byType(Material),
          )
          .first;
      final toolbarRectTop = tester.getRect(toolbarCardFinder);
      expect(toolbarRectTop.top - bodyRect.top, closeTo(8.0, 0.5));

      // 2. Empty area tap passes right through to underlying viewer layer.
      await tester.tapAt(Offset(bodyRect.right - 40, bodyRect.center.dy));
      await tester.pump();
      expect(backgroundTaps, 1);

      // 3. Collapsed toolbar near bottom stays 8px above bottom, and expanding pulls it up.
      await tester.pumpWidget(
        buildHost(initialPos: const Offset(12, 2000), collapsed: true),
      );
      await tester.pumpAndSettle();

      final collapsedRect = tester.getRect(toolbarCardFinder);
      expect(bodyRect.bottom - collapsedRect.bottom, closeTo(8.0, 0.5));

      await tester.tap(find.byIcon(Icons.edit_note_rounded));
      await tester.pumpAndSettle();

      final expandedRect = tester.getRect(toolbarCardFinder);
      expect(bodyRect.bottom - expandedRect.bottom, closeTo(8.0, 0.5));
      expect(expandedRect.top, greaterThanOrEqualTo(bodyRect.top + 8.0 - 0.5));
    },
  );
}
