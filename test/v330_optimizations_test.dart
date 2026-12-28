import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfreor/controllers/drawing_controller.dart';
import 'package:pdfreor/models/editor_models.dart';
import 'package:pdfreor/models/pdf_file_info.dart';
import 'package:pdfreor/services/editor_settings_service.dart';
import 'package:pdfreor/services/pdf_export_service.dart';
import 'package:pdfreor/services/pdf_scanner_service.dart';
import 'package:pdfreor/widgets/canvas/image_canvas_item.dart';
import 'package:pdfreor/widgets/canvas/shape_canvas_item.dart';
import 'package:pdfreor/widgets/canvas/text_box_canvas_item.dart';
import 'package:pdfreor/widgets/pdf_editor_canvas.dart';
import 'package:pdfreor/widgets/pdf_floating_toolbar.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Minimal valid 1x1 transparent PNG
final Uint8List _kTinyPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

void main() {
  group('v3.3.0 Mobile Optimizations', () {
    test('PdfFileInfo JSON round-trip and PdfScannerService.areFileListsIdentical', () {
      final f1 = PdfFileInfo(
        path: '/storage/emulated/0/Docs/a.pdf',
        name: 'a.pdf',
        sizeInBytes: 4096,
        lastModified: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      final restored = PdfFileInfo.fromJson(f1.toJson());
      expect(restored.path, f1.path);
      expect(restored.name, f1.name);
      expect(restored.sizeInBytes, f1.sizeInBytes);
      expect(restored.lastModified, f1.lastModified);

      final f2 = PdfFileInfo(
        path: '/storage/emulated/0/Docs/b.pdf',
        name: 'b.pdf',
        sizeInBytes: 8192,
        lastModified: DateTime.fromMillisecondsSinceEpoch(1700000005000),
      );

      expect(PdfScannerService.areFileListsIdentical([f1, f2], [f2, f1]), isTrue);

      final f1Modified = PdfFileInfo(
        path: f1.path,
        name: f1.name,
        sizeInBytes: 9999,
        lastModified: f1.lastModified,
      );
      expect(PdfScannerService.areFileListsIdentical([f1, f2], [f1Modified, f2]), isFalse);
    });

    test('DrawingController redo() restores strokes, shapes, textBoxes, images, and clears on new action', () {
      final controller = DrawingController();
      addTearDown(controller.dispose);

      // 1. Add and move stroke
      controller.startStroke(const Offset(10, 10), 1.0);
      controller.addStrokePoint(const Offset(50, 50), 1.0);
      controller.endStroke(Colors.blue, 3.0, 1);
      final stroke = controller.strokes.single;

      controller.moveStroke(stroke, const Offset(20, 10));
      controller.recordStrokeMove(stroke, const Offset(20, 10));
      expect(stroke.points.first.offset, const Offset(30, 20));
      expect(controller.canRedo, isFalse);

      // Undo stroke move, then undo stroke creation
      controller.undo();
      expect(stroke.points.first.offset, const Offset(10, 10));
      expect(controller.canRedo, isTrue);

      controller.undo();
      expect(controller.strokes, isEmpty);

      // Redo stroke creation, then redo stroke move
      controller.redo();
      expect(controller.strokes.length, 1);
      expect(stroke.points.first.offset, const Offset(10, 10));

      controller.redo();
      expect(stroke.points.first.offset, const Offset(30, 20));
      expect(controller.canRedo, isFalse);

      // 2. Shape add -> modify -> delete -> undo x3 -> redo x3
      controller.startShape(const Offset(20, 20));
      controller.updateShape(const Offset(120, 100));
      controller.endShape(ShapeType.rectangle, Colors.red, 2.0, 1);
      final shape = controller.shapes.single;

      final oldStart = shape.start;
      final oldEnd = shape.end;
      shape.start = const Offset(40, 40);
      shape.end = const Offset(140, 120);
      controller.recordShapeModification(shape, oldStart, oldEnd);

      controller.deleteDrawnShape(shape.id);
      expect(controller.shapes, isEmpty);

      controller.undo(); // undelete
      expect(controller.shapes.length, 1);
      expect(shape.start, const Offset(40, 40));

      controller.undo(); // unmodify
      expect(shape.start, const Offset(20, 20));

      controller.redo(); // remodify
      expect(shape.start, const Offset(40, 40));

      controller.redo(); // redelete
      expect(controller.shapes, isEmpty);

      // 3. New action clears redo history
      controller.undo(); // undelete shape -> canRedo == true
      expect(controller.canRedo, isTrue);

      controller.addTextBox(
        DrawnTextBox(
          id: 'tb_1',
          text: 'Hello',
          position: const Offset(50, 50),
          color: Colors.black,
          pageNumber: 1,
        ),
      );
      expect(controller.canRedo, isFalse);
    });

    testWidgets('PdfFloatingToolbar enables Redo button and triggers onRedo', (tester) async {
      var redoTapped = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                PdfFloatingToolbar(
                  activeTool: EditorTool.pen,
                  activeShape: ShapeType.rectangle,
                  activeColor: Colors.black,
                  activeStrokeWidth: 3.0,
                  isStylusDetected: false,
                  stylusOnlyMode: false,
                  canUndo: true,
                  canRedo: true,
                  onToolSelected: (_) {},
                  onShapeSelected: (_) {},
                  onColorSelected: (_) {},
                  onStrokeWidthSelected: (_) {},
                  onStylusOnlyModeToggled: (_) {},
                  onUndo: () {},
                  onRedo: () => redoTapped++,
                  onManagePages: () {},
                  onSave: () => true,
                ),
              ],
            ),
          ),
        ),
      );

      final redoFinder = find.byTooltip('Redo');
      expect(redoFinder, findsOneWidget);
      await tester.ensureVisible(redoFinder);
      await tester.pumpAndSettle();
      await tester.tap(redoFinder);
      await tester.pump();
      expect(redoTapped, 1);
    });

    testWidgets('PdfEditorCanvas culls far off-screen items while preserving selected/editing items', (
      tester,
    ) async {
      final controller = DrawingController();
      final transformController = TransformationController();
      addTearDown(() {
        transformController.dispose();
        controller.dispose();
      });

      // Near items (Page 1: y ~ 100)
      controller.addTextBox(
        DrawnTextBox(
          id: 'tb_near',
          text: 'Near Text',
          position: const Offset(80, 100),
          color: Colors.black,
          pageNumber: 1,
        ),
      );
      controller.addImage(
        DrawnImage(
          id: 'img_near',
          imageBytes: _kTinyPng,
          position: const Offset(80, 220),
          width: 100,
          height: 80,
          pageNumber: 1,
        ),
      );

      // Far off-screen items (Page 30: y ~ 25000)
      controller.addTextBox(
        DrawnTextBox(
          id: 'tb_far',
          text: 'Far Text',
          position: const Offset(80, 25000),
          color: Colors.black,
          pageNumber: 30,
        ),
      );
      controller.addImage(
        DrawnImage(
          id: 'img_far',
          imageBytes: _kTinyPng,
          position: const Offset(80, 25200),
          width: 100,
          height: 80,
          pageNumber: 30,
        ),
      );
      controller.startShape(const Offset(80, 25400));
      controller.updateShape(const Offset(200, 25500));
      controller.endShape(ShapeType.rectangle, Colors.blue, 2.0, 30);

      String? selectedImgId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: StatefulBuilder(
                builder: (context, setState) {
                  return PdfEditorCanvas(
                    controller: controller,
                    transformationController: transformController,
                    activeTool: EditorTool.select,
                    activeShape: ShapeType.rectangle,
                    activeColor: Colors.black,
                    activeStrokeWidth: 2.0,
                    currentPage: 1,
                    stylusOnlyMode: false,
                    selectedImageId: selectedImgId,
                    onSelectedImageChanged: (id) => setState(() => selectedImgId = id),
                    onAddTextBoxRequested: (_) {},
                  );
                },
              ),
            ),
          ),
        ),
      );

      // At y=0..600: near items are mounted; far items at y=25000 are culled
      expect(find.byType(TextBoxCanvasItem), findsOneWidget);
      expect(find.byType(ImageCanvasItem), findsOneWidget);
      expect(find.byType(ShapeCanvasItem), findsNothing);

      // Selecting far image exempts it from culling even while scrolled at top
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: PdfEditorCanvas(
                controller: controller,
                transformationController: transformController,
                activeTool: EditorTool.select,
                activeShape: ShapeType.rectangle,
                activeColor: Colors.black,
                activeStrokeWidth: 2.0,
                currentPage: 1,
                stylusOnlyMode: false,
                selectedImageId: 'img_far',
                onSelectedImageChanged: (_) {},
                onAddTextBoxRequested: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ImageCanvasItem), findsNWidgets(2));

      // Scrolling camera to y=24900..25500 culls page 1 items and mounts page 30 items
      transformController.value = Matrix4.translationValues(0.0, -24900.0, 0.0);
      await tester.pump();

      expect(find.byType(TextBoxCanvasItem), findsOneWidget);
      expect(find.byType(ShapeCanvasItem), findsOneWidget);
    });

    test('PdfExportService streaming marker check skips plain PDFs and detects Advanced PDFs across chunk boundaries', () async {
      final tempDir = await Directory.systemTemp.createTemp('pdfreor_sniff_');
      try {
        final doc = sf.PdfDocument();
        doc.pages.add().graphics.drawString(
          'Plain textbook page',
          sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 14),
        );
        final plainBytes = Uint8List.fromList(doc.saveSync());
        doc.dispose();

        final plainFile = File(p.join(tempDir.path, 'plain.pdf'));
        await plainFile.writeAsBytes(plainBytes);

        expect(PdfExportService.fileContainsEditableMarkerSync(plainFile, chunkSize: 96), isFalse);
        final plainInspected = await PdfExportService.inspectPdfFile(
          plainFile,
          prepareCleanBaseForEditable: true,
        );
        expect(plainInspected.hasEditablePayload, isFalse);

        final controller = DrawingController();
        controller.startStroke(const Offset(30, 40), 1.0);
        controller.addStrokePoint(const Offset(120, 90), 1.0);
        controller.endStroke(Colors.green, 3.0, 1);

        final editableFile = File(p.join(tempDir.path, 'editable.pdf'));
        await PdfExportService.exportToFile(
          file: editableFile,
          baseBytes: plainBytes,
          drawingController: controller,
          viewportWidth: 600,
          textBoxFont: AppFontFamily.sansSerif,
          embedEditableData: true,
        );
        controller.dispose();

        // Force tiny chunks (96 bytes) to verify overlap boundary matching
        expect(
          PdfExportService.fileContainsEditableMarkerSync(editableFile, chunkSize: 96),
          isTrue,
        );
        final editableInspected = await PdfExportService.inspectPdfFile(
          editableFile,
          prepareCleanBaseForEditable: true,
        );
        expect(editableInspected.hasEditablePayload, isTrue);
        expect(editableInspected.bundle?.strokes.length, 1);
        expect(editableInspected.cleanBaseBytes, isNotNull);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('DrawingController clears hasUnsavedChanges when edits are undone back to saved/restored baseline', () {
      final controller = DrawingController();
      addTearDown(controller.dispose);

      // 1. Simulate opening an Advanced PDF with 1 existing saved stroke
      final initialStroke = DrawingStroke(
        id: 'st_saved',
        points: const [
          StrokePoint(offset: Offset(20, 20)),
          StrokePoint(offset: Offset(80, 60)),
        ],
        color: Colors.black,
        strokeWidth: 3.0,
        pageNumber: 1,
      );
      controller.restorePersistedAnnotations(
        strokes: [initialStroke],
        shapes: const [],
        textBoxes: const [],
        images: const [],
        textAnnotations: const [],
      );
      expect(controller.hasUnsavedChanges, isFalse);

      // Draw a new stroke, then undo it -> must return to clean!
      controller.startStroke(const Offset(100, 100), 1.0);
      controller.addStrokePoint(const Offset(160, 140), 1.0);
      controller.endStroke(Colors.red, 2.0, 1);
      expect(controller.hasUnsavedChanges, isTrue);

      controller.undo();
      expect(controller.hasUnsavedChanges, isFalse);

      // Redo -> dirty again; markSaved() -> clean at new baseline!
      controller.redo();
      expect(controller.hasUnsavedChanges, isTrue);
      controller.markSaved();
      expect(controller.hasUnsavedChanges, isFalse);

      // Erase a saved stroke -> dirty; undo erase -> clean again!
      expect(controller.eraseAt(const Offset(20, 20), 1), isTrue);
      expect(controller.hasUnsavedChanges, isTrue);
      controller.undo();
      expect(controller.hasUnsavedChanges, isFalse);

      // Create text box, type inside it, then undo creation -> clean again!
      final tb = DrawnTextBox(
        id: 'tb_temp',
        text: '',
        position: const Offset(40, 40),
        color: Colors.blue,
        pageNumber: 1,
      );
      controller.addTextBox(tb);
      tb.text = 'Temporary note';
      controller.updateTextBox(tb);
      expect(controller.hasUnsavedChanges, isTrue);

      controller.undo();
      expect(controller.textBoxes, isEmpty);
      expect(controller.hasUnsavedChanges, isFalse);

      // In-place color modification on saved stroke marks dirty (no silent data loss)
      initialStroke.color = Colors.green;
      controller.updateStroke(initialStroke);
      expect(controller.hasUnsavedChanges, isTrue);
    });
  });
}
