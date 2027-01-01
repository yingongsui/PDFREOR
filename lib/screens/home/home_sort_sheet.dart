import 'package:material_ui/material_ui.dart';
import '../../widgets/side_sheet.dart';
import '../settings/settings_widgets.dart';
import 'home_models.dart';

class _SortOption<T> {
  final T value;
  final String label;
  final IconData icon;

  const _SortOption(this.value, this.label, this.icon);
}

const List<_SortOption<FolderSortType>> _folderSortOptions = [
  _SortOption(FolderSortType.nameAsc, 'Name: A to Z', Icons.sort_by_alpha_rounded),
  _SortOption(FolderSortType.nameDesc, 'Name: Z to A', Icons.sort_by_alpha_rounded),
  _SortOption(FolderSortType.pathAsc, 'Path: A to Z', Icons.folder_open_rounded),
  _SortOption(FolderSortType.pathDesc, 'Path: Z to A', Icons.folder_open_rounded),
  _SortOption(FolderSortType.fileCountDesc, 'Files: Most First', Icons.format_list_numbered_rounded),
  _SortOption(FolderSortType.fileCountAsc, 'Files: Fewest First', Icons.format_list_numbered_rounded),
  _SortOption(FolderSortType.dateDesc, 'Date: Newest First', Icons.calendar_today_rounded),
  _SortOption(FolderSortType.dateAsc, 'Date: Oldest First', Icons.history_rounded),
];

const List<_SortOption<SortType>> _fileSortOptions = [
  _SortOption(SortType.dateDesc, 'Date: Newest First', Icons.calendar_today_rounded),
  _SortOption(SortType.dateAsc, 'Date: Oldest First', Icons.history_rounded),
  _SortOption(SortType.nameAsc, 'Name: A to Z', Icons.sort_by_alpha_rounded),
  _SortOption(SortType.nameDesc, 'Name: Z to A', Icons.sort_by_alpha_rounded),
  _SortOption(SortType.sizeDesc, 'Size: Largest First', Icons.storage_rounded),
  _SortOption(SortType.sizeAsc, 'Size: Smallest First', Icons.data_usage_rounded),
];

Future<void> showHomeSortOptionsSheet(
  BuildContext context, {
  required FolderSortType initialFolderSort,
  required SortType initialFileSort,
  required ValueChanged<FolderSortType> onFolderSortChanged,
  required ValueChanged<SortType> onFileSortChanged,
}) {
  var currentFolderSort = initialFolderSort;
  var currentFileSort = initialFileSort;

  return showRightSideSheet<void>(
    context: context,
    barrierLabel: 'Close Sort Options',
    builder: (sheetContext) {
      return RightSideSheetPanel(
        icon: Icons.tune_rounded,
        title: 'Sort Options',
        maxWidth: 460.0,
        fitContent: true,
        onClose: () => Navigator.of(sheetContext).pop(),
        child: StatefulBuilder(
          builder: (context, setSheetState) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SettingsSectionHeader(
                    title: 'Folder Sorting',
                    icon: Icons.folder_rounded,
                  ),
                  const SizedBox(height: 8),
                  SettingsCard(
                    padding: const EdgeInsets.all(10),
                    child: _SortOptionGrid<FolderSortType>(
                      options: _folderSortOptions,
                      current: currentFolderSort,
                      onSelected: (val) {
                        currentFolderSort = val;
                        onFolderSortChanged(val);
                        setSheetState(() {});
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  const SettingsSectionHeader(
                    title: 'File Sorting',
                    icon: Icons.description_rounded,
                  ),
                  const SizedBox(height: 8),
                  SettingsCard(
                    padding: const EdgeInsets.all(10),
                    child: _SortOptionGrid<SortType>(
                      options: _fileSortOptions,
                      current: currentFileSort,
                      onSelected: (val) {
                        currentFileSort = val;
                        onFileSortChanged(val);
                        setSheetState(() {});
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

class _SortOptionGrid<T> extends StatelessWidget {
  final List<_SortOption<T>> options;
  final T current;
  final ValueChanged<T> onSelected;

  const _SortOptionGrid({
    required this.options,
    required this.current,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final twoColumns = constraints.maxWidth >= 300;
        final itemWidth = twoColumns
            ? (constraints.maxWidth - spacing) / 2
            : constraints.maxWidth;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final option in options)
              SizedBox(
                width: itemWidth,
                child: Builder(
                  builder: (_) {
                    final isSelected = current == option.value;
                    final fgColor = isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurface;
                    final iconColor = isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? colorScheme.primary.withValues(alpha: isDark ? 0.18 : 0.10)
                            : colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.outlineVariant.withValues(alpha: 0.55),
                          width: isSelected ? 1.6 : 1.0,
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onSelected(option.value),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: iconColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(option.icon, size: 15, color: iconColor),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    option.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: fgColor,
                                    ),
                                  ),
                                ),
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
        );
      },
    );
  }
}
