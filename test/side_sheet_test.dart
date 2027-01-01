import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfreor/models/pdf_file_info.dart';
import 'package:pdfreor/screens/home/home_models.dart';
import 'package:pdfreor/screens/home/home_sort_sheet.dart';
import 'package:pdfreor/screens/settings_screen.dart';
import 'package:pdfreor/screens/viewer/pdf_viewer_tab_bar.dart';
import 'package:pdfreor/widgets/pdf_thumbnails_sidebar.dart';
import 'package:pdfreor/widgets/side_sheet.dart';

void main() {
  testWidgets('showSettingsSideSheet opens right-aligned panel and closes on Escape',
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
              onPressed: () => showSettingsSideSheet(context),
              child: const Text('Open Settings'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    final panelFinder = find.byType(RightSideSheetPanel);
    expect(panelFinder, findsOneWidget);
    final rect = tester.getRect(panelFinder);
    expect(rect.right, closeTo(1280.0 - RightSideSheetPanel.outerMargin, 0.5));
    expect(rect.top, closeTo(RightSideSheetPanel.outerMargin, 0.5));
    expect(rect.bottom, closeTo(800.0 - RightSideSheetPanel.outerMargin, 0.5));
    expect(rect.width, closeTo(460.0, 0.5));
    expect(find.text('Editor & Annotation'), findsOneWidget);

    final panelMaterial = tester.widget<Material>(
      find.descendant(of: panelFinder, matching: find.byType(Material)).first,
    );
    final shape = panelMaterial.shape as RoundedRectangleBorder;
    expect(
      shape.borderRadius,
      BorderRadius.circular(RightSideSheetPanel.cornerRadius),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(panelFinder, findsNothing);
  });

  testWidgets('showHomeSortOptionsSheet opens right-aligned panel and updates sort callbacks',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    FolderSortType? chosenFolderSort;
    SortType? chosenFileSort;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showHomeSortOptionsSheet(
                context,
                initialFolderSort: FolderSortType.nameAsc,
                initialFileSort: SortType.dateDesc,
                onFolderSortChanged: (v) => chosenFolderSort = v,
                onFileSortChanged: (v) => chosenFileSort = v,
              ),
              child: const Text('Open Sort'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Sort'));
    await tester.pumpAndSettle();

    final panelFinder = find.byType(RightSideSheetPanel);
    expect(panelFinder, findsOneWidget);
    final rect = tester.getRect(panelFinder);
    expect(rect.right, closeTo(1280.0 - RightSideSheetPanel.outerMargin, 0.5));
    expect(rect.width, closeTo(460.0, 0.5));
    // Compact floating window hugs its content instead of stretching full height.
    expect(rect.top, greaterThan(RightSideSheetPanel.outerMargin));
    expect(rect.bottom, lessThan(800.0 - RightSideSheetPanel.outerMargin));
    expect(find.text('Folder Sorting'), findsOneWidget);
    expect(find.text('File Sorting'), findsOneWidget);

    await tester.tap(find.text('Files: Most First'));
    await tester.pump();
    expect(chosenFolderSort, FolderSortType.fileCountDesc);

    // All folder and file sort options fit visibly in the 2-column grid at 1280x800
    await tester.tap(find.text('Size: Largest First'));
    await tester.pump();
    expect(chosenFileSort, SortType.sizeDesc);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(panelFinder, findsNothing);
  });

  testWidgets('PdfThumbnailsSidebar floats cleanly below PdfViewerTabBar without overflowing',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sampleFile = PdfFileInfo(
      name: 'sample.pdf',
      path: '/tmp/sample.pdf',
      sizeInBytes: 1024,
      lastModified: DateTime(2027, 1, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: const Text('sample.pdf'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(42),
              child: PdfViewerTabBar(
                tabs: [sampleFile],
                activeIndex: 0,
                isTabDirty: (_) => false,
                onSelectTab: (_) {},
                onCloseTab: (_) {},
              ),
            ),
          ),
          body: Stack(
            children: [
              const Positioned.fill(child: ColoredBox(color: Colors.grey)),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(RightSideSheetPanel.outerMargin),
                  child: Align(
                    alignment: Alignment.topRight,
                    child: PdfThumbnailsSidebar(
                      file: sampleFile,
                      totalPages: 4,
                      currentPage: 1,
                      onPageSelected: (_) {},
                      onClose: () {},
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final tabBarRect = tester.getRect(find.byType(PdfViewerTabBar));
    final panelRect = tester.getRect(find.byType(RightSideSheetPanel));
    expect(
      panelRect.top,
      closeTo(tabBarRect.bottom + RightSideSheetPanel.outerMargin, 0.5),
    );
    expect(
      panelRect.right,
      closeTo(1280.0 - RightSideSheetPanel.outerMargin, 0.5),
    );
    expect(
      panelRect.bottom,
      closeTo(800.0 - RightSideSheetPanel.outerMargin, 0.5),
    );
    expect(panelRect.width, closeTo(356.0, 0.5));
  });
}
