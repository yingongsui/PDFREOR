import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/pdf_file_info.dart';
import 'shared_pdf_thumbnail.dart';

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

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients || widget.currentPage <= 1) {
        return;
      }
      final screenSize = MediaQuery.sizeOf(context);
      final isTablet = screenSize.shortestSide >= 600;
      final cols = isTablet ? 2 : 1;
      final sidebarWidth = isTablet
          ? math.min(352.0, screenSize.width * 0.44)
          : math.min(152.0, screenSize.width * 0.40);
      final pad = isTablet ? 14.0 : 10.0;
      final crossSpacing = isTablet ? 12.0 : 10.0;
      final mainSpacing = isTablet ? 12.0 : 10.0;
      final itemWidth = (sidebarWidth - pad * 2 - crossSpacing * (cols - 1)) / cols;
      final itemHeight = itemWidth / 0.72;
      final targetRow = (widget.currentPage - 1) ~/ cols;
      final targetOffset = targetRow * (itemHeight + mainSpacing);
      final maxScroll = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(targetOffset.clamp(0.0, maxScroll));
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
    final isDark = theme.brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final isTablet = screenSize.shortestSide >= 600;
    final sidebarWidth = isTablet
        ? math.min(352.0, screenSize.width * 0.44)
        : math.min(152.0, screenSize.width * 0.40);
    final crossAxisCount = isTablet ? 2 : 1;
    final pad = isTablet ? 14.0 : 10.0;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12, right: 12),
      child: Container(
        width: sidebarWidth,
        margin: EdgeInsets.fromLTRB(0, isTablet ? 10 : 8, isTablet ? 10 : 8, isTablet ? 12 : 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: isDark ? 0.94 : 0.97),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.6),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
              blurRadius: 8,
              offset: const Offset(-2, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: EdgeInsets.fromLTRB(
                isTablet ? 14 : 10,
                isTablet ? 12 : 10,
                isTablet ? 12 : 8,
                isTablet ? 12 : 10,
              ),
              child: Row(
                children: [
                  if (isTablet) ...[
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.auto_stories_rounded,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Thumbnails',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      isTablet ? '${widget.totalPages}' : '${widget.totalPages}P',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: 'Close',
                    child: Material(
                      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: widget.onClose,
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),

            // Thumbnails Grid
            Expanded(
              child: GridView.builder(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.all(pad),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: isTablet ? 12 : 10,
                  mainAxisSpacing: isTablet ? 12 : 10,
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
            ),
          ],
        ),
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
    final isDark = theme.brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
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
                  color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.07),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: isDark ? theme.colorScheme.surfaceContainerHigh : Colors.white,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCurrent
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.5 : 0.65),
                width: isCurrent ? 2.2 : 1.0,
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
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
                  ),
                ),
                Positioned(
                  bottom: 6,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? theme.colorScheme.primary
                            : Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Text(
                        '$pageNumber',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
