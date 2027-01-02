import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;

class PdfOutlineSidebar extends StatefulWidget {
  final List<pdfrx.PdfOutlineNode> nodes;
  final int currentPage;
  final ValueChanged<pdfrx.PdfOutlineNode> onNodeSelected;
  final VoidCallback onClose;

  const PdfOutlineSidebar({
    super.key,
    required this.nodes,
    required this.currentPage,
    required this.onNodeSelected,
    required this.onClose,
  });

  @override
  State<PdfOutlineSidebar> createState() => _PdfOutlineSidebarState();
}

class _OutlineRow {
  final pdfrx.PdfOutlineNode node;
  final int depth;
  final String keyPath;
  final bool hasChildren;
  final bool isExpanded;

  const _OutlineRow({
    required this.node,
    required this.depth,
    required this.keyPath,
    required this.hasChildren,
    required this.isExpanded,
  });
}

class _PdfOutlineSidebarState extends State<PdfOutlineSidebar> {
  final Set<String> _expandedKeys = <String>{};
  late final int _totalNodeCount;
  String? _activeKeyPath;

  @override
  void initState() {
    super.initState();
    _totalNodeCount = _countNodes(widget.nodes);
    // Expand top-level nodes by default for immediate scanability
    for (int i = 0; i < widget.nodes.length; i++) {
      if (widget.nodes[i].children.isNotEmpty) {
        _expandedKeys.add('$i');
      }
    }
    _activeKeyPath = _findActiveKeyPath(widget.nodes, widget.currentPage);
  }

  @override
  void didUpdateWidget(covariant PdfOutlineSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentPage != widget.currentPage ||
        !identical(oldWidget.nodes, widget.nodes)) {
      _activeKeyPath = _findActiveKeyPath(widget.nodes, widget.currentPage);
    }
  }

  static int _countNodes(List<pdfrx.PdfOutlineNode> list) {
    int count = 0;
    for (final node in list) {
      count++;
      if (node.children.isNotEmpty) {
        count += _countNodes(node.children);
      }
    }
    return count;
  }

  /// Finds the deepest outline node whose destination page is the latest page <= [currentPage].
  static String? _findActiveKeyPath(
    List<pdfrx.PdfOutlineNode> nodes,
    int currentPage,
  ) {
    String? bestKey;
    int bestPage = -1;
    void walk(List<pdfrx.PdfOutlineNode> list, String prefix) {
      for (int i = 0; i < list.length; i++) {
        final node = list[i];
        final key = prefix.isEmpty ? '$i' : '$prefix.$i';
        final p = node.dest?.pageNumber;
        if (p != null && p >= 1 && p <= currentPage && p >= bestPage) {
          bestPage = p;
          bestKey = key;
        }
        if (node.children.isNotEmpty) {
          walk(node.children, key);
        }
      }
    }

    walk(nodes, '');
    return bestKey;
  }

  List<_OutlineRow> _buildVisibleRows() {
    final rows = <_OutlineRow>[];
    void walk(List<pdfrx.PdfOutlineNode> list, int depth, String prefix) {
      for (int i = 0; i < list.length; i++) {
        final node = list[i];
        final key = prefix.isEmpty ? '$i' : '$prefix.$i';
        final hasChildren = node.children.isNotEmpty;
        final isExpanded = hasChildren && _expandedKeys.contains(key);
        rows.add(
          _OutlineRow(
            node: node,
            depth: depth,
            keyPath: key,
            hasChildren: hasChildren,
            isExpanded: isExpanded,
          ),
        );
        if (isExpanded) {
          walk(node.children, depth + 1, key);
        }
      }
    }

    walk(widget.nodes, 0, '');
    return rows;
  }

  void _toggleExpanded(String keyPath) {
    setState(() {
      if (!_expandedKeys.add(keyPath)) {
        _expandedKeys.remove(keyPath);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final isTablet = screenSize.shortestSide >= 600;
    final panelWidth = isTablet
        ? math.min(352.0, screenSize.width * 0.46)
        : math.min(280.0, screenSize.width * 0.80);
    final visibleRows = _buildVisibleRows();

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12, right: 12),
      child: Container(
        width: panelWidth,
        margin: EdgeInsets.fromLTRB(
          0,
          isTablet ? 10 : 8,
          isTablet ? 10 : 8,
          isTablet ? 12 : 8,
        ),
        constraints: BoxConstraints(
          maxHeight: math.min(screenSize.height * 0.78, 720.0),
        ),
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
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Contents',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$_totalNodeCount',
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

            // Collapsible Outline List
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                itemCount: visibleRows.length,
                itemBuilder: (context, index) {
                  final row = visibleRows[index];
                  final node = row.node;
                  final isActive = row.keyPath == _activeKeyPath;
                  final pageNumber = node.dest?.pageNumber;
                  final canJump = pageNumber != null && pageNumber >= 1;
                  final indent = math.min(row.depth, 5) * 14.0;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: Material(
                      color: isActive
                          ? theme.colorScheme.primary.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          if (canJump) {
                            widget.onNodeSelected(node);
                          } else if (row.hasChildren) {
                            _toggleExpanded(row.keyPath);
                          }
                        },
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(6 + indent, 7, 10, 7),
                          child: Row(
                            children: [
                              if (row.hasChildren)
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _toggleExpanded(row.keyPath),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: AnimatedRotation(
                                      turns: row.isExpanded ? 0.25 : 0.0,
                                      duration: const Duration(milliseconds: 160),
                                      child: Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: isActive
                                            ? theme.colorScheme.primary
                                            : theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                const SizedBox(width: 24),
                              Expanded(
                                child: Text(
                                  node.title.trim().isEmpty
                                      ? '(Untitled)'
                                      : node.title.trim(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: row.depth == 0 ? 13.5 : 12.5,
                                    fontWeight: isActive
                                        ? FontWeight.w700
                                        : (row.depth == 0
                                            ? FontWeight.w600
                                            : FontWeight.w400),
                                    color: isActive
                                        ? theme.colorScheme.primary
                                        : (canJump
                                            ? theme.colorScheme.onSurface
                                            : theme.colorScheme.onSurfaceVariant),
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              if (canJump) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.surfaceContainerHighest
                                            .withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$pageNumber',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: isActive
                                          ? theme.colorScheme.onPrimary
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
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
