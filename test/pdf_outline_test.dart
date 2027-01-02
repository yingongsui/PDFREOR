import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import 'package:pdfreor/models/pdf_file_info.dart';
import 'package:pdfreor/screens/viewer/pdf_viewer_tab_bar.dart';
import 'package:pdfreor/services/reading_progress_service.dart';
import 'package:pdfreor/widgets/pdf_outline_sidebar.dart';
import 'package:pdfreor/widgets/side_sheet.dart';

PdfFileInfo _fakeFile(String name) => PdfFileInfo(
      path: '/tmp/$name',
      name: name,
      sizeInBytes: 1024,
      lastModified: DateTime(2027, 1, 2),
    );

void main() {
  testWidgets('PdfViewerTabBar shows list icon for tabs with outline regardless of active state', (tester) async {
    final files = [_fakeFile('with_toc.pdf'), _fakeFile('plain.pdf'), _fakeFile('inactive_toc.pdf')];
    int? activeTapped;
    int? closedIdx;
    int? selectedIdx;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PdfViewerTabBar(
            tabs: files,
            activeIndex: 0,
            isTabDirty: (_) => false,
            hasOutline: (f) => f.name != 'plain.pdf',
            onSelectTab: (i) => selectedIdx = i,
            onActiveTabTap: (i) => activeTapped = i,
            onCloseTab: (i) => closedIdx = i,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.format_list_bulleted_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.picture_as_pdf_rounded), findsOneWidget);

    // Tapping close button on active tab must NOT trigger onActiveTabTap
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pump();
    expect(closedIdx, 0);
    expect(activeTapped, isNull);

    // Tapping active tab title triggers onActiveTabTap
    await tester.tap(find.text('with_toc.pdf'));
    await tester.pump();
    expect(activeTapped, 0);

    // Tapping inactive tab triggers onSelectTab
    await tester.tap(find.text('plain.pdf'));
    await tester.pump();
    expect(selectedIdx, 1);
  });

  testWidgets('PdfOutlineSidebar uses RightSideSheetPanel and renders collapsible tree', (tester) async {
    const child = pdfrx.PdfOutlineNode(
      title: 'Section 1.1',
      dest: pdfrx.PdfDest(5, pdfrx.PdfDestCommand.fit, null),
      children: [],
    );
    const root = pdfrx.PdfOutlineNode(
      title: 'Chapter 1',
      dest: pdfrx.PdfDest(1, pdfrx.PdfDestCommand.fit, null),
      children: [child],
    );
    pdfrx.PdfOutlineNode? picked;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: PdfOutlineSidebar(
              nodes: const [root],
              currentPage: 5,
              onNodeSelected: (n) => picked = n,
              onClose: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.byType(RightSideSheetPanel), findsOneWidget);
    // Top-level node is expanded by default
    expect(find.text('Chapter 1'), findsOneWidget);
    expect(find.text('Section 1.1'), findsOneWidget);

    // Collapse top-level node
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Section 1.1'), findsNothing);

    // Expand again and tap child
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Section 1.1'));
    await tester.pump();
    expect(picked, child);
  });

  test('ReadingProgressService persists, renames, and removes cached hasOutline flags', () async {
    final dir = await Directory.systemTemp.createTemp('outline_cache_test');
    try {
      final s1 = ReadingProgressService.forTesting();
      await s1.init(storageDirOverride: dir);
      expect(s1.getHasOutline('/a.pdf'), isNull);

      s1.saveHasOutline('/a.pdf', true);
      s1.saveHasOutline('/b.pdf', false);
      await s1.flush();

      final s2 = ReadingProgressService.forTesting();
      await s2.init(storageDirOverride: dir);
      expect(s2.getHasOutline('/a.pdf'), isTrue);
      expect(s2.getHasOutline('/b.pdf'), isFalse);

      s2.renamePath('/a.pdf', '/a_renamed.pdf');
      expect(s2.getHasOutline('/a.pdf'), isNull);
      expect(s2.getHasOutline('/a_renamed.pdf'), isTrue);

      s2.removePath('/b.pdf');
      expect(s2.getHasOutline('/b.pdf'), isNull);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
