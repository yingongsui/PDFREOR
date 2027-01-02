import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../models/pdf_file_info.dart';
import '../../services/pdf_scanner_service.dart';
import '../../services/platform_bridge.dart';
import '../../widgets/app_toast.dart';

String folderDisplayName(String folderPath) =>
    PdfScannerService.folderDisplayName(folderPath);

class _ContextMenuAction {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _ContextMenuAction({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });
}

void _showContextMenuSheet(
  BuildContext context, {
  required IconData headerIcon,
  required String title,
  required String subtitle,
  required List<_ContextMenuAction> actions,
}) {
  final theme = Theme.of(context);
  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 10, 10),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          headerIcon,
                          color: theme.colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                const SizedBox(height: 4),
                for (final action in actions)
                  ListTile(
                    leading: Icon(action.icon, size: 20),
                    title: Text(action.title, style: const TextStyle(fontSize: 14)),
                    subtitle: action.subtitle != null
                        ? Text(action.subtitle!, style: const TextStyle(fontSize: 12))
                        : null,
                    onTap: () {
                      Navigator.pop(dialogContext);
                      action.onTap();
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<String?> showRenamePdfDialog(
  BuildContext context, {
  required String initialName,
  required String extensionText,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => RenameFileDialog(
      initialName: initialName,
      extensionText: extensionText,
    ),
  );
}

void showAddPdfOptionsSheet(
  BuildContext context, {
  required VoidCallback onAddFiles,
  required VoidCallback onAddFolder,
}) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 10, 10),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color: theme.colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Add to Library',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                const SizedBox(height: 4),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.note_add_rounded, color: theme.colorScheme.primary),
                  ),
                  title: const Text('Add PDF Files'),
                  subtitle: const Text('Pick one or more PDF files to add to library'),
                  onTap: () {
                    Navigator.pop(dialogContext);
                    onAddFiles();
                  },
                ),
                const SizedBox(height: 4),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.create_new_folder_rounded,
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                  title: const Text('Add Folder'),
                  subtitle: const Text('Scan and add all PDFs from a selected folder'),
                  onTap: () {
                    Navigator.pop(dialogContext);
                    onAddFolder();
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

void showPdfFileDetailsDialog(BuildContext context, PdfFileInfo file) {
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.info_outline, color: Theme.of(dialogContext).colorScheme.primary),
          const SizedBox(width: 8),
          const Text('File Details'),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDetailRow('File Name', file.name),
            const Divider(),
            _buildDetailRow('File Size', file.formattedSize),
            const Divider(),
            _buildDetailRow('Last Modified', file.formattedDateTimeFull),
            const Divider(),
            _buildDetailRow('Full Path', file.path),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: file.path));
            AppToast.show(
              dialogContext,
              'Path copied to clipboard',
              icon: Icons.check_circle_outline_rounded,
            );
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy Path'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

Widget _buildDetailRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        SelectableText(
          value,
          style: const TextStyle(fontSize: 14),
        ),
      ],
    ),
  );
}

/// Shared file action descriptor used by both the selection overflow menu
/// and the long-press/right-click context menu.
typedef PdfFileActionSpec = ({String id, IconData icon, String label});

List<PdfFileActionSpec> buildPdfFileActionSpecs({required int selectedCount}) {
  final openLabel = selectedCount > 1 ? 'Open Reader ($selectedCount)' : 'Open Reader';
  if (selectedCount > 1) {
    return [
      (id: 'open', icon: Icons.visibility_outlined, label: openLabel),
    ];
  }
  return [
    (id: 'open', icon: Icons.visibility_outlined, label: openLabel),
    (id: 'rename', icon: Icons.drive_file_rename_outline_rounded, label: 'Rename'),
    (id: 'external', icon: Icons.open_in_new_rounded, label: 'Open with External App'),
    (id: 'reveal', icon: Icons.folder_open_rounded, label: PlatformBridge.revealInFolderLabel),
    (id: 'details', icon: Icons.info_outline, label: 'File Info'),
  ];
}

void showPdfFileContextMenu(
  BuildContext context, {
  required PdfFileInfo file,
  required int selectedCount,
  required VoidCallback onOpenReader,
  required VoidCallback onRename,
  required VoidCallback onOpenExternal,
  required VoidCallback onRevealInFolder,
  required VoidCallback onShowDetails,
}) {
  final callbacks = <String, VoidCallback>{
    'open': onOpenReader,
    'rename': onRename,
    'external': onOpenExternal,
    'reveal': onRevealInFolder,
    'details': onShowDetails,
  };
  _showContextMenuSheet(
    context,
    headerIcon: Icons.picture_as_pdf_rounded,
    title: file.name,
    subtitle: '${file.formattedSize} • ${file.parentDirectoryName}',
    actions: [
      for (final spec in buildPdfFileActionSpecs(selectedCount: selectedCount))
        _ContextMenuAction(
          icon: spec.icon,
          title: spec.label,
          onTap: callbacks[spec.id]!,
        ),
    ],
  );
}

class RenameFileDialog extends StatefulWidget {
  final String initialName;
  final String extensionText;

  const RenameFileDialog({
    super.key,
    required this.initialName,
    required this.extensionText,
  });

  @override
  State<RenameFileDialog> createState() => _RenameFileDialogState();
}

class _RenameFileDialogState extends State<RenameFileDialog> {
  late final TextEditingController _controller;
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(
            Icons.drive_file_rename_outline_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          const Text('Rename PDF'),
        ],
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter new name for the document:',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'File Name',
                suffixText: widget.extensionText,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                filled: true,
              ),
              validator: (val) {
                final trimmed = val?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'File name cannot be empty';
                }
                if (trimmed.contains(RegExp(r'[\\/:*?"<>|]'))) {
                  return 'Cannot contain \\ / : * ? " < > |';
                }
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Rename'),
        ),
      ],
    );
  }
}

void showFolderContextMenu(
  BuildContext context, {
  required String folderName,
  required String folderPath,
  required int fileCount,
  required bool isCollapsed,
  required VoidCallback onToggleCollapse,
  required VoidCallback onHideFolder,
}) {
  _showContextMenuSheet(
    context,
    headerIcon: Icons.folder_rounded,
    title: folderName,
    subtitle: '$fileCount ${fileCount == 1 ? 'file' : 'files'} • $folderPath',
    actions: [
      _ContextMenuAction(
        icon: isCollapsed ? Icons.unfold_more_rounded : Icons.unfold_less_rounded,
        title: isCollapsed ? 'Expand Folder' : 'Collapse Folder',
        onTap: onToggleCollapse,
      ),
      _ContextMenuAction(
        icon: Icons.visibility_off_outlined,
        title: 'Hide Folder',
        subtitle: 'Stop showing PDFs in this folder on the home screen',
        onTap: onHideFolder,
      ),
    ],
  );
}
