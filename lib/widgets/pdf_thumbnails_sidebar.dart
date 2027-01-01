import 'package:material_ui/material_ui.dart';
import '../models/pdf_file_info.dart';
import 'shared_pdf_thumbnail.dart';
import 'side_sheet.dart';

class PdfThumbnailsSidebar extends StatefulWidget {
  final PdfFileInfo file;
  final int totalPages;
  final int currentPage;
  final ValueChanged<int> onPageSelected;
  final VoidCallback onClose;

  const PdfThumbnailsSidebar({
    super.key,
    required this.file,
    required this.totalPages,
    required this.currentPage,
    required this.onPageSelected,
    required this.onClose,
  });

  @override
  State<PdfThumbnailsSidebar> createState() => _PdfThumbnailsSidebarState();
}

class _PdfThumbnailsSidebarState extends State<PdfThumbnailsSidebar> {
  late ScrollController _scrollController;

  static const int _crossAxisCount = 2;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients && widget.currentPage > 1) {
        final targetRow = (widget.currentPage - 1) ~/ _crossAxisCount;
        final targetOffset = targetRow * 190.0;
        final maxScroll = _scrollController.position.maxScrollExtent;
        _scrollController.jumpTo(targetOffset.clamp(0.0, maxScroll));
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return RightSideSheetPanel(
      icon: Icons.auto_stories_rounded,
      title: 'Thumbnails',
      maxWidth: 356.0,
      maxHeight: 860.0,
      onClose: widget.onClose,
      titleBadge: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '${widget.totalPages}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onPrimaryContainer,
          ),
        ),
      ),
      child: GridView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _crossAxisCount,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.72,
        ),
        itemCount: widget.totalPages,
        itemBuilder: (context, index) {
          final pageNumber = index + 1;
          final isCurrent = pageNumber == widget.currentPage;

          return _ThumbnailCard(
            key: ValueKey('thumb_${widget.file.path}_$pageNumber'),
            filePath: widget.file.path,
            lastModifiedMillis: widget.file.lastModified.millisecondsSinceEpoch,
            pageNumber: pageNumber,
            isCurrent: isCurrent,
            onTap: () => widget.onPageSelected(pageNumber),
          );
        },
      ),
    );
  }
}

class _ThumbnailCard extends StatelessWidget {
  final String filePath;
  final int lastModifiedMillis;
  final int pageNumber;
  final bool isCurrent;
  final VoidCallback onTap;

  const _ThumbnailCard({
    super.key,
    required this.filePath,
    required this.lastModifiedMillis,
    required this.pageNumber,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isCurrent
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            width: isCurrent ? 2.2 : 1.0,
          ),
          boxShadow: isCurrent
              ? [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: SharedPdfThumbnail.page(
                filePath: filePath,
                lastModifiedMillis: lastModifiedMillis,
                pageNumber: pageNumber,
                cacheWidth: 260,
                spinnerSize: 18,
                fallbackBuilder: (_) => Center(
                  child: Icon(
                    Icons.description_outlined,
                    size: 32,
                    color: theme.colorScheme.outlineVariant,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? theme.colorScheme.primary.withValues(alpha: 0.94)
                        : Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    '$pageNumber',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
