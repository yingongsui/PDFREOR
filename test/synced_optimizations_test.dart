import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfreor/controllers/drawing_controller.dart';
import 'package:pdfreor/models/editor_models.dart';
import 'package:pdfreor/screens/settings/latex_operators_section.dart';
import 'package:pdfreor/screens/settings/settings_cards.dart';
import 'package:pdfreor/screens/settings_screen.dart';
import 'package:pdfreor/services/atomic_file_store.dart';
import 'package:pdfreor/services/editor_settings_service.dart';
import 'package:pdfreor/services/export/pdf_export_geometry.dart';
import 'package:pdfreor/services/pdf_export_service.dart';
import 'package:pdfreor/widgets/canvas/editor_canvas_painters.dart';
import 'package:pdfreor/widgets/canvas/text_box_canvas_item.dart';
import 'package:pdfreor/widgets/pdf_editor_canvas.dart';
import 'package:pdfreor/widgets/pdf_floating_toolbar.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

Uint8List _makePdf({int pages = 2}) {
  final doc = sf.PdfDocument();
  for (int i = 0; i < pages; i++) {
    final page = doc.pages.add();
    page.graphics.drawString(
      'Page ${i + 1}',
      sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 14),
      bounds: const Rect.fromLTWH(24, 24, 150, 24),
    );
  }
  final bytes = Uint8List.fromList(doc.saveAsBytesSync());
  doc.dispose();
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Streaming marker pre-check skips plain PDFs and detects Advanced PDFs across chunk boundaries',
      () async {
    final dir = await Directory.systemTemp.createTemp('pdfreor_marker_check_');
    try {
      final plainBytes = _makePdf(pages: 2);
      final plainFile = File(p.join(dir.path, 'plain.pdf'));
      await plainFile.writeAsBytes(plainBytes);

      expect(
        PdfExportService.fileContainsEditableMarkerSync(plainFile, chunkSize: 128),
        isFalse,
      );
      final plainInspect = await PdfExportService.inspectPdfFile(
        plainFile,
        prepareCleanBaseForEditable: true,
      );
      expect(plainInspect.hasEditablePayload, isFalse);

      final controller = DrawingController()
        ..startStroke(const Offset(30, 30), 1.0, strokeWidth: 3.0)
        ..addStrokePoint(const Offset(90, 90), 1.0, strokeWidth: 3.0)
        ..endStroke(Colors.blue, 3.0, 1);

      final advBytes = await PdfExportService.buildExportBytes(
        baseBytes: plainBytes,
        drawingController: controller,
        viewportWidth: 400,
        textBoxFont: AppFontFamily.sansSerif,
        embedEditableData: true,
      );
      final advFile = File(p.join(dir.path, 'advanced.pdf'));
      await advFile.writeAsBytes(advBytes);

      expect(
        PdfExportService.fileContainsEditableMarkerSync(advFile, chunkSize: 64),
        isTrue,
      );
      final advInspect = await PdfExportService.inspectPdfFile(
        advFile,
        prepareCleanBaseForEditable: true,
      );
      expect(advInspect.hasEditablePayload, isTrue);
      expect(advInspect.cleanBaseBytes, isNotNull);
    } finally {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  });

  test('Incremental active stroke path batches match full build and reset on end', () {
    final controller = DrawingController();
    addTearDown(controller.dispose);

    controller.startStroke(const Offset(10, 10), 0.5, strokeWidth: 4.0);
    controller.addStrokePoint(const Offset(20, 15), 0.5, strokeWidth: 4.0);
    controller.addStrokePoint(const Offset(35, 22), 0.5, strokeWidth: 4.0);
    controller.addStrokePoint(const Offset(50, 40), 1.0, strokeWidth: 4.0);

    final activeBatches = controller.activeStrokeBatches;
    final referenceBatches = DrawingStroke.buildStrokePathBatches(
      controller.activeStrokePoints!,
      4.0,
    );
    expect(activeBatches.length, referenceBatches.length);
    for (int i = 0; i < activeBatches.length; i++) {
      expect(activeBatches[i].strokeWidth, referenceBatches[i].strokeWidth);
      expect(activeBatches[i].path.getBounds(), referenceBatches[i].path.getBounds());
    }

    controller.endStroke(Colors.black, 4.0, 1);
    expect(controller.activeStrokeBatches, isEmpty);
    expect(controller.strokes.length, 1);
    expect(controller.strokes.first.getPathBatches().length, referenceBatches.length);
  });

  test('Zero-rerecord stroke drag updates transient offset without mid-drag Picture builds', () {
    final controller = DrawingController();
    final cache = SavedLayerPictureCache();
    addTearDown(() {
      cache.dispose();
      controller.dispose();
    });

    controller.startStroke(const Offset(10, 10), 1.0, strokeWidth: 3.0);
    controller.addStrokePoint(const Offset(40, 40), 1.0, strokeWidth: 3.0);
    controller.endStroke(Colors.blue, 3.0, 1);
    controller.markSaved();

    cache.getOrBuild(controller);
    expect(cache.debugTotalPageBuilds, 1);

    final stroke = controller.strokes.first;
    final initialVersion = controller.mutationVersion;
    final initialPageRev = controller.savedPageRevisions[1]!;

    controller.beginStrokeDrag(stroke.id);
    expect(controller.draggingStrokeId, stroke.id);
    expect(controller.savedPageRevisions[1], greaterThan(initialPageRev));

    // Static cache drops the single dragged stroke without recording a new Picture
    cache.getOrBuild(controller);
    final buildsAtDragStart = cache.debugTotalPageBuilds;

    // Mid-drag updates must NOT bump savedPageRevisions, Picture builds, or stroke points
    for (int i = 1; i <= 10; i++) {
      controller.updateStrokeDrag(Offset(i * 2.5, i * 1.5));
      cache.getOrBuild(controller);
    }
    expect(cache.debugTotalPageBuilds, buildsAtDragStart);
    expect(controller.draggingStrokeOffset, const Offset(25, 15));
    expect(controller.mutationVersion, initialVersion);
    expect(stroke.points.first.offset, const Offset(10, 10));

    controller.endStrokeDrag();
    cache.getOrBuild(controller);
    expect(cache.debugTotalPageBuilds, buildsAtDragStart + 1);
    expect(controller.draggingStrokeId, isNull);
    expect(controller.draggingStrokeOffset, Offset.zero);
    expect(stroke.points.first.offset, const Offset(35, 25));
    expect(controller.hasUnsavedChanges, isTrue);

    controller.undo();
    expect(stroke.points.first.offset, const Offset(10, 10));
    expect(controller.hasUnsavedChanges, isFalse);

    controller.redo();
    expect(stroke.points.first.offset, const Offset(35, 25));
    expect(controller.hasUnsavedChanges, isTrue);
  });

  test('Deleted image undo history enforces 32 MB cap while keeping newest delete', () {
    final controller = DrawingController();
    addTearDown(controller.dispose);

    for (int i = 0; i < 4; i++) {
      controller.addImage(
        DrawnImage(
          id: 'img_$i',
          imageBytes: Uint8List(12 * 1024 * 1024), // 12 MB each
          position: Offset(i * 10.0, 0),
          width: 100,
          height: 100,
          pageNumber: 1,
        ),
      );
    }
    for (int i = 0; i < 4; i++) {
      controller.deleteImage('img_$i');
    }

    controller.undo();
    controller.undo();
    expect(controller.images.map((im) => im.id).toSet(), {'img_2', 'img_3'});

    controller.undo();
    controller.undo();
    expect(controller.images, isEmpty);
    expect(controller.canUndo, isFalse);
  });

  test('buildExportResult returns bundle and clean base bytes directly for structural Advanced save',
      () async {
    final baseBytes = _makePdf(pages: 2);
    final controller = DrawingController();
    addTearDown(controller.dispose);

    controller.startStroke(const Offset(50, 50), 1.0, strokeWidth: 3.0);
    controller.addStrokePoint(const Offset(120, 80), 1.0, strokeWidth: 3.0);
    controller.endStroke(Colors.red, 3.0, 1);

    final result = await PdfExportService.buildExportResult(
      baseBytes: baseBytes,
      drawingController: controller,
      viewportWidth: 400.0,
      textBoxFont: AppFontFamily.sansSerif,
      deletedZeroIndexedPages: const [1],
      addedPagesCount: 1,
      embedEditableData: true,
      returnCleanBaseBytes: true,
    );

    expect(result.pdfBytes.isNotEmpty, isTrue);
    expect(result.bundle, isNotNull);
    expect(result.bundle!.isEmpty, isFalse);
    expect(result.cleanBaseBytes, isNotNull);

    final cleanInspect = await PdfExportService.inspectPdfDocument(
      result.cleanBaseBytes!,
      prepareCleanBaseForEditable: false,
    );
    expect(cleanInspect.hasEditablePayload, isFalse);

    final savedInspect = await PdfExportService.inspectPdfDocument(
      result.pdfBytes,
      prepareCleanBaseForEditable: false,
    );
    expect(savedInspect.hasEditablePayload, isTrue);
  });

  test('findShapeOrigPageIndex uses vertical midpoint and AtomicFileStore respects shouldWrite',
      () async {
    const bounds = [
      Rect.fromLTWH(0, 0, 400, 500),
      Rect.fromLTWH(0, 510, 400, 500),
    ];
    expect(findShapeOrigPageIndex(bounds, 480, 720), 1);
    expect(findShapeOrigPageIndex(bounds, 100, 550), 0);

    final controller = DrawingController();
    addTearDown(controller.dispose);
    final v0 = controller.mutationVersion;
    controller.updateShape(const Offset(100, 200));
    expect(controller.activeShapeStart, isNull);
    expect(controller.mutationVersion, v0);

    final dir = await Directory.systemTemp.createTemp('pdfreor_atomic_guard_');
    try {
      final target = File(p.join(dir.path, 'thumb.png'));
      await AtomicFileStore.writeBytes(
        target,
        const [1, 2, 3],
        shouldWrite: () => false,
      );
      expect(await target.exists(), isFalse);

      await AtomicFileStore.writeBytes(
        target,
        const [4, 5, 6],
        shouldWrite: () => true,
      );
      expect(await target.exists(), isTrue);
    } finally {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  });

  testWidgets('PdfFloatingToolbar shows checkmark only when onSave returns true', (tester) async {
    bool saveSucceeded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              PdfFloatingToolbar(
                activeTool: EditorTool.pen,
                activeShape: ShapeType.rectangle,
                activeColor: Colors.black,
                activeStrokeWidth: 2.0,
                canUndo: false,
                onToolSelected: (_) {},
                onShapeSelected: (_) {},
                onColorSelected: (_) {},
                onStrokeWidthSelected: (_) {},
                onUndo: () {},
                onManagePages: () {},
                onSave: () async => saveSucceeded,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final saveBtn = find.byIcon(Icons.save_rounded);
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);

    saveSucceeded = true;
    await tester.tap(find.byIcon(Icons.save_rounded));
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('One-shot shape banner close button cancels without starting a shape', (tester) async {
    final controller = DrawingController();
    addTearDown(controller.dispose);
    var cancelled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 600,
            child: PdfEditorCanvas(
              controller: controller,
              activeTool: EditorTool.select,
              activeShape: ShapeType.rectangle,
              activeColor: Colors.red,
              activeStrokeWidth: 2.0,
              currentPage: 1,
              oneShotShape: ShapeType.rectangle,
              onCancelOneShotShape: () => cancelled = true,
              onAddTextBoxRequested: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();

    expect(cancelled, isTrue);
    expect(controller.shapes, isEmpty);
  });

  testWidgets('LaTeX editor supports smart placeholder insertion, light-ink contrast, and operator editing',
      (tester) async {
    final box = DrawnTextBox(
      id: 'latex_edit',
      text: '',
      position: Offset.zero,
      color: Colors.yellow,
      fontSize: 18.0,
      pageNumber: 1,
      width: 180.0,
      isLatex: true,
    );

    String latestText = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: TextBoxCanvasItem(
                  textBox: box,
                  isEditing: true,
                  onStartEditing: () {},
                  onFinishEditing: () {},
                  onUpdate: (t, _, _, _) => latestText = t,
                  onLayoutModificationCommitted: (_, _) {},
                  onDelete: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.getSize(find.byType(TextBoxCanvasItem)).width, greaterThanOrEqualTo(300.0));
    final textField = tester.widget<TextField>(find.byType(TextField));
    expect(textField.autocorrect, isFalse);
    expect(textField.enableSuggestions, isFalse);
    expect(find.text('Preview'), findsOneWidget);

    await tester.tap(find.byTooltip(r'\frac{a}{b}'));
    await tester.pump();
    expect(latestText, r'\frac{a}{b}');
    final ctrl = textField.controller!;
    expect(ctrl.selection.textInside(ctrl.text), 'a');

    // Tapping an operator chip in LatexOperatorsCard opens Edit Math Operator dialog
    EditorSettings? updatedSettings;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LatexOperatorsCard(
              editorSettings: const EditorSettings(
                latexQuickOperators: [r'\neq', r'\leq'],
              ),
              onSettingsUpdated: (updated) async => updatedSettings = updated,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(Math).first);
    await tester.pumpAndSettle();
    expect(find.text('Edit Math Operator'), findsOneWidget);
    await tester.enterText(find.byType(TextField), r'\approx');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(updatedSettings?.latexQuickOperators, [r'\approx', r'\leq']);
  });

  testWidgets('SettingsScreen initializes synchronously from settingsNotifier without Auto flicker',
      (tester) async {
    final prev = EditorSettingsService.settingsNotifier.value;
    EditorSettingsService.settingsNotifier.value = prev.copyWith(
      annotationPersistenceMode: AnnotationPersistenceMode.alwaysEditable,
    );
    addTearDown(() {
      EditorSettingsService.settingsNotifier.value = prev;
    });

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SettingsPanelContent())),
    );
    // Check immediately on frame 0 BEFORE async loadSettings completes
    final modeCard = tester.widget<AnnotationPersistenceModeCard>(
      find.byType(AnnotationPersistenceModeCard),
    );
    expect(modeCard.selectedMode, AnnotationPersistenceMode.alwaysEditable);
  });
}
