import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'settings_widgets.dart';

class HiddenFoldersCard extends StatelessWidget {
  final List<String> hiddenFolders;
  final VoidCallback onAddFolder;
  final ValueChanged<String> onRemoveFolder;
  final VoidCallback onClearAll;

  const HiddenFoldersCard({
    super.key,
    required this.hiddenFolders,
    required this.onAddFolder,
    required this.onRemoveFolder,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = hiddenFolders.length;

    return SettingsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SettingsIconBadge(icon: Icons.folder_off_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hidden Folders',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      count == 0
                          ? 'Hide folders with unwanted PDFs from the library'
                          : '$count hidden ${count == 1 ? 'folder' : 'folders'} • Subfolders also excluded',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hiddenFolders.isNotEmpty) ...[
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final twoColumns = constraints.maxWidth >= 520;
                const spacing = 10.0;
                final cardWidth = twoColumns
                    ? (constraints.maxWidth - spacing) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final path in hiddenFolders)
                      SizedBox(
                        width: cardWidth,
                        child: _HiddenFolderCardTile(
                          folderPath: path,
                          onUnhide: () => onRemoveFolder(path),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (hiddenFolders.isNotEmpty) ...[
                SettingsActionButton(
                  onPressed: onClearAll,
                  icon: Icons.clear_all_rounded,
                  label: 'Clear All',
                  variant: SettingsActionVariant.danger,
                ),
                const SizedBox(width: 8),
              ],
              SettingsActionButton(
                onPressed: onAddFolder,
                icon: Icons.create_new_folder_outlined,
                label: 'Add Folder',
                variant: SettingsActionVariant.primary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HiddenFolderCardTile extends StatelessWidget {
  final String folderPath;
  final VoidCallback onUnhide;

  const _HiddenFolderCardTile({
    required this.folderPath,
    required this.onUnhide,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final baseName = p.basename(folderPath);
    final displayName = baseName.isNotEmpty ? baseName : folderPath;

    return Material(
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.folder_off_outlined,
                size: 18,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayName,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    folderPath,
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.visibility_rounded, size: 18),
              tooltip: 'Unhide folder',
              visualDensity: VisualDensity.compact,
              color: colorScheme.primary,
              onPressed: onUnhide,
            ),
          ],
        ),
      ),
    );
  }
}
