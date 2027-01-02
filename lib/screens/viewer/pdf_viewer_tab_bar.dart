import 'package:material_ui/material_ui.dart';
import '../../models/pdf_file_info.dart';

class PdfViewerTabBar extends StatelessWidget {
  final List<PdfFileInfo> tabs;
  final int activeIndex;
  final bool Function(PdfFileInfo file) isTabDirty;
  final bool Function(PdfFileInfo file)? hasOutline;
  final ValueChanged<int> onSelectTab;
  final ValueChanged<int>? onActiveTabTap;
  final ValueChanged<int> onCloseTab;

  const PdfViewerTabBar({
    super.key,
    required this.tabs,
    required this.activeIndex,
    required this.isTabDirty,
    this.hasOutline,
    required this.onSelectTab,
    this.onActiveTabTap,
    required this.onCloseTab,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 42,
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            width: 1,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          children: [
            for (int i = 0; i < tabs.length; i++)
              _buildTabItem(i, tabs[i], i == activeIndex, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildTabItem(int index, PdfFileInfo file, bool isActive, ThemeData theme) {
    final isDirty = isTabDirty(file);
    final showOutlineIcon = !isDirty && (hasOutline?.call(file) ?? false);
    final accentColor = isDirty ? Colors.red.shade600 : theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () {
            if (!isActive) {
              onSelectTab(index);
            } else {
              onActiveTabTap?.call(index);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
            decoration: BoxDecoration(
              color: isActive
                  ? theme.colorScheme.primaryContainer.withValues(alpha: 0.85)
                  : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isActive
                    ? accentColor.withValues(alpha: 0.55)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
                width: isActive ? 1.3 : 0.8,
              ),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.14),
                        blurRadius: 6,
                        offset: const Offset(0, 1.5),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isDirty)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: Colors.red.shade600,
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: Icon(
                        showOutlineIcon
                            ? Icons.format_list_bulleted_rounded
                            : Icons.picture_as_pdf_rounded,
                        key: ValueKey<bool>(showOutlineIcon),
                        size: 14,
                        color: isActive
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      color: isActive
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onCloseTab(index),
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: Center(
                      child: Container(
                        width: 19,
                        height: 19,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isActive
                              ? theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.12)
                              : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.08),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 12,
                          color: isActive
                              ? theme.colorScheme.onPrimaryContainer
                              : theme.colorScheme.onSurfaceVariant,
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
