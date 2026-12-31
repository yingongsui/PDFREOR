import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfreor/controllers/drawing_controller.dart';
import 'package:pdfreor/models/editor_models.dart';
import 'package:pdfreor/services/editor_settings_service.dart';
import 'package:pdfreor/services/pdf_export_service.dart';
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

  test('Incremental active stroke path batches match full build and reset on end', () {
    final controller = DrawingController();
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

  test('Zero-rerecord stroke drag updates transient offset and commits once on end', () {
    final controller = DrawingController();
    controller.startStroke(const Offset(10, 10), 1.0, strokeWidth: 3.0);
    controller.addStrokePoint(const Offset(40, 40), 1.0, strokeWidth: 3.0);
    controller.endStroke(Colors.blue, 3.0, 1);
    controller.markSaved();

    final stroke = controller.strokes.first;
    final initialVersion = controller.mutationVersion;
    final initialPageRev = controller.savedPageVersions[1];

    controller.beginStrokeDrag(stroke.id);
    expect(controller.draggingStrokeId, stroke.id);
    expect(controller.savedPageVersions[1], initialPageRev! + 1);

    // Mid-drag updates must NOT bump savedPageVersions or mutate stroke points
    controller.updateStrokeDrag(const Offset(12, 8));
    controller.updateStrokeDrag(const Offset(25, 15));
    expect(controller.draggingStrokeOffset, const Offset(25, 15));
    expect(controller.savedPageVersions[1], initialPageRev + 1);
    expect(controller.mutationVersion, initialVersion);
    expect(stroke.points.first.offset, const Offset(10, 10));

    controller.endStrokeDrag();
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

    // Undo the remaining delete actions: newest two (24 MB <= 32 MB) restore,
    // oldest two (evicted along with their addImage refs) stay gone.
    controller.undo();
    controller.undo();
    expect(controller.images.map((im) => im.id).toSet(), {'img_2', 'img_3'});

    controller.undo();
    controller.undo();
    // After undoing the remaining addImage actions, evicted images do not resurrect.
    expect(controller.images, isEmpty);
    expect(controller.canUndo, isFalse);
  });

  test('buildExportResult returns bundle and clean base bytes directly for structural Advanced save', () async {
    final baseBytes = _makePdf(pages: 2);
    final controller = DrawingController();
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
}
