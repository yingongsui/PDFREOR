import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/editor_settings_service.dart';
import '../services/pdf_scanner_service.dart';
import '../widgets/app_snackbar.dart';
import 'settings/hidden_folders_section.dart';
import 'settings/latex_operators_section.dart';
import 'settings/settings_widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  final PdfScannerService _scannerService = PdfScannerService.instance;
  bool _hasPermission = false;
  bool _isChecking = true;
  EditorSettings _editorSettings = const EditorSettings();
  List<String> _hiddenFolders = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermission();
    _loadHiddenFolders();
    EditorSettingsService.loadSettings().then((s) {
      if (mounted) setState(() => _editorSettings = s);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermission();
    }
  }

  Future<void> _checkPermission() async {
    final granted = await _scannerService.hasStoragePermission();
    if (mounted) {
      setState(() {
        _hasPermission = granted;
        _isChecking = false;
      });
    }
  }

  Future<void> _requestPermission() async {
    final granted = await _scannerService.requestStoragePermission();
    if (mounted) {
      setState(() {
        _hasPermission = granted;
      });
      if (!granted) {
        _scannerService.openSettings();
      }
    }
  }

  Future<void> _updateEditorSettings(EditorSettings updated) async {
    if (mounted) {
      setState(() => _editorSettings = updated);
    }
    await EditorSettingsService.saveSettings(updated);
  }

  Future<void> _loadHiddenFolders() async {
    final hidden = await _scannerService.getHiddenFolders();
    final sorted = hidden.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (mounted) {
      setState(() => _hiddenFolders = sorted);
    }
  }

  Future<void> _addHiddenFolder() async {
    final picked = await _scannerService.pickDirectory();
    if (picked == null) return;
    final added = await _scannerService.addHiddenFolder(picked);
    if (!mounted) return;
    if (added) {
      await _loadHiddenFolders();
    } else {
      final normalized = PdfScannerService.normalizeFolderPath(picked);
      final isRoot = normalized.isEmpty || normalized == '/';
      showAppSnackBar(
        context,
        isRoot ? 'Cannot hide root directory' : 'Folder is already hidden',
      );
    }
  }

  Future<void> _removeHiddenFolder(String folderPath) async {
    await _scannerService.removeHiddenFolder(folderPath);
    await _loadHiddenFolders();
  }

  Future<void> _clearHiddenFolders() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unhide All Folders?'),
        content: const Text(
          'All hidden folders will appear in the library again on the next scan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unhide All'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _scannerService.clearHiddenFolders();
      await _loadHiddenFolders();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // Section: Permissions
          const SettingsSectionHeader(title: 'Permissions', icon: Icons.security_rounded),
          const SizedBox(height: 8),
          SettingsCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SettingsIconBadge(
                      icon: _hasPermission ? Icons.check_circle_rounded : Icons.warning_rounded,
                      color: _hasPermission ? Colors.green : Colors.orange,
                      backgroundColor: _hasPermission
                          ? Colors.green.withValues(alpha: 0.12)
                          : Colors.orange.withValues(alpha: 0.12),
                      iconSize: 24,
                      padding: 10,
                      borderRadius: 12,
                    ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'All-Files Storage Access',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isChecking
                                  ? 'Checking permission status...'
                                  : _hasPermission
                                      ? 'Granted • Device storage scanning enabled'
                                      : 'Not granted • Required to scan and read PDFs',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _hasPermission
                              ? Colors.green.withValues(alpha: 0.15)
                              : Colors.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _hasPermission ? 'GRANTED' : 'REQUIRED',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _hasPermission ? Colors.green.shade800 : Colors.orange.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!_hasPermission)
                        SettingsActionButton(
                          onPressed: _requestPermission,
                          icon: Icons.lock_open_rounded,
                          label: 'Grant Access',
                          variant: SettingsActionVariant.primary,
                        )
                      else
                        SettingsActionButton(
                          onPressed: () => _scannerService.openSettings(),
                          icon: Icons.settings_rounded,
                          label: 'Manage in Settings',
                          variant: SettingsActionVariant.secondary,
                        ),
                    ],
                  ),
                ],
              ),
          ),

          const SizedBox(height: 24),

          // Section: Editor & Text Box Font
          const SettingsSectionHeader(title: 'Editor & Annotation', icon: Icons.edit_note_rounded),
          const SizedBox(height: 8),
          SettingsCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    SettingsIconBadge(icon: Icons.font_download_outlined),
                    SizedBox(width: 12),
                    Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Text Box Font Style',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Font family used during input typing and in the saved PDF',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const spacing = 10.0;
                      final fontOptions = const [
                        (
                          font: AppFontFamily.sansSerif,
                          label: 'Sans-Serif',
                          subtitle: 'Modern',
                          sample: 'Aa',
                        ),
                        (
                          font: AppFontFamily.serif,
                          label: 'Serif',
                          subtitle: 'Classic',
                          sample: 'Aa',
                        ),
                        (
                          font: AppFontFamily.monospace,
                          label: 'Monospace',
                          subtitle: 'Code',
                          sample: 'Aa',
                        ),
                      ];
                      final cardWidth = (constraints.maxWidth - spacing * 2) / 3;
                      return Row(
                        children: [
                          for (int i = 0; i < fontOptions.length; i++) ...[
                            if (i > 0) const SizedBox(width: spacing),
                            SizedBox(
                              width: cardWidth,
                              child: _SelectableOptionCard(
                                selected: _editorSettings.textBoxFont == fontOptions[i].font,
                                onTap: () {
                                  _updateEditorSettings(
                                    _editorSettings.copyWith(textBoxFont: fontOptions[i].font),
                                  );
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      fontOptions[i].sample,
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        fontFamily: fontOptions[i].font.cssFontFamily,
                                        color: _editorSettings.textBoxFont == fontOptions[i].font
                                            ? theme.colorScheme.primary
                                            : theme.colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      fontOptions[i].label,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      fontOptions[i].subtitle,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  // Font Live Preview
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Live Font Preview:',
                          style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'One more time, 1 more chance.',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            fontFamily: _editorSettings.textBoxFont.cssFontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ),

          const SizedBox(height: 12),

          // Math Formula Quick Operators Card
          LatexOperatorsCard(
            editorSettings: _editorSettings,
            onSettingsUpdated: _updateEditorSettings,
          ),

          const SizedBox(height: 12),

          // Annotation Persistence Mode Card
          SettingsCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const SettingsIconBadge(icon: Icons.layers_rounded),
                    const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Annotation Persistence Mode',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'Default format on open and tap-Save (hold Save for options)',
                              style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final options = const [
                        (
                          mode: AnnotationPersistenceMode.fileDefault,
                          icon: Icons.auto_mode_rounded,
                          title: 'Auto (Follow File)',
                          subtitle: 'Reopen Advanced files as editable; keep plain PDFs as Standard.',
                        ),
                        (
                          mode: AnnotationPersistenceMode.alwaysEditable,
                          icon: Icons.edit_document,
                          title: 'Always Advanced',
                          subtitle: 'Embed tagged stream + JSON so edits stay editable after reopen.',
                        ),
                        (
                          mode: AnnotationPersistenceMode.alwaysFlattened,
                          icon: Icons.picture_as_pdf_rounded,
                          title: 'Always Standard',
                          subtitle: 'Bake annotations as plain PDF graphics with no embedded JSON.',
                        ),
                      ];
                      final threeColumns = constraints.maxWidth >= 560;
                      const spacing = 10.0;
                      final cardWidth = threeColumns
                          ? (constraints.maxWidth - spacing * 2) / 3
                          : constraints.maxWidth;

                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final option in options)
                            SizedBox(
                              width: cardWidth,
                              child: _SelectableOptionCard(
                                selected: _editorSettings.annotationPersistenceMode == option.mode,
                                onTap: () {
                                  _updateEditorSettings(
                                    _editorSettings.copyWith(
                                      annotationPersistenceMode: option.mode,
                                    ),
                                  );
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: (_editorSettings.annotationPersistenceMode == option.mode
                                                ? theme.colorScheme.primary
                                                : theme.colorScheme.onSurfaceVariant)
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        option.icon,
                                        size: 18,
                                        color: _editorSettings.annotationPersistenceMode == option.mode
                                            ? theme.colorScheme.primary
                                            : theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      option.title,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      option.subtitle,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: theme.colorScheme.onSurfaceVariant,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
          ),

          const SizedBox(height: 24),

          // Section: Storage & Cache
          const SettingsSectionHeader(title: 'Storage & Maintenance', icon: Icons.storage_rounded),
          const SizedBox(height: 8),
          SettingsCard(
            child: ListTile(
              leading: const SettingsIconBadge(icon: Icons.cleaning_services_rounded),
              title: const Text('Clear Thumbnail Cache', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Free memory and reload document previews'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showClearThumbnailCacheDialog(context),
            ),
          ),
          const SizedBox(height: 12),
          HiddenFoldersCard(
            hiddenFolders: _hiddenFolders,
            onAddFolder: _addHiddenFolder,
            onRemoveFolder: _removeHiddenFolder,
            onClearAll: _clearHiddenFolders,
          ),

          const SizedBox(height: 24),

          // Section: About
          const SettingsSectionHeader(title: 'About', icon: Icons.info_outline_rounded),
          const SizedBox(height: 8),
          SettingsCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: theme.colorScheme.primary.withValues(alpha: 0.2),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset(
                            'assets/app_icon.png',
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PDFREOR',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Version 3.4.0',
                            style: TextStyle(
                              fontSize: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'A fast, responsive PDF reader and annotation editor tailored for Android tablets and active styluses.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Material(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _openGitHubUrl(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            Icon(
                              Icons.code_rounded,
                              color: theme.colorScheme.primary,
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'GitHub Repository',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'https://github.com/yingongsui/PDFREOR',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.colorScheme.primary,
                                      decoration: TextDecoration.underline,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              tooltip: 'Copy link',
                              onPressed: () => _copyGitHubLink(context),
                            ),
                            const Icon(Icons.open_in_new_rounded, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  const SettingsFeatureRow(icon: Icons.tab_rounded, text: 'Multi-tab document management'),
                  const SettingsFeatureRow(icon: Icons.draw_rounded, text: 'Stylus palm rejection & hardware button eraser'),
                  const SettingsFeatureRow(icon: Icons.category_rounded, text: 'Vector shapes, text boxes & ink drawing'),
                  const SettingsFeatureRow(icon: Icons.folder_rounded, text: 'Folder grouping & library organization'),
                ],
              ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }


  static const String _githubUrl = 'https://github.com/yingongsui/PDFREOR';

  Future<void> _copyGitHubLink(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: _githubUrl));
    if (!context.mounted) return;
    showAppSnackBar(context, 'GitHub link copied to clipboard');
  }

  Future<void> _openGitHubUrl(BuildContext context) async {
    try {
      const channel = MethodChannel('com.yin.pdfreor/stylus');
      final success = await channel.invokeMethod<bool>('openUrl', {'url': _githubUrl});
      if (success != true && context.mounted) {
        await _copyGitHubLink(context);
      }
    } catch (_) {
      if (context.mounted) {
        await _copyGitHubLink(context);
      }
    }
  }
}

class _SelectableOptionCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _SelectableOptionCard({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? colorScheme.primaryContainer.withValues(alpha: 0.5)
          : colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.55),
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

