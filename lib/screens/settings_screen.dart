import 'package:material_ui/material_ui.dart';
import '../services/editor_settings_service.dart';
import '../services/pdf_scanner_service.dart';
import '../widgets/app_toast.dart';
import '../widgets/side_sheet.dart';
import 'settings/hidden_folders_section.dart';
import 'settings/latex_operators_section.dart';
import 'settings/settings_cards.dart';
import 'settings/settings_widgets.dart';

/// Opens Settings as a desktop-friendly right-side slide-out panel.
Future<void> showSettingsSideSheet(
  BuildContext context, {
  Future<void> Function()? onHiddenFoldersChanged,
}) {
  return showRightSideSheet<void>(
    context: context,
    barrierLabel: 'Close Settings',
    builder: (sheetContext) {
      return RightSideSheetPanel(
        icon: Icons.settings_rounded,
        title: 'Settings',
        maxWidth: 460.0,
        maxHeight: 860.0,
        onClose: () => Navigator.of(sheetContext).pop(),
        child: SettingsPanelContent(
          onHiddenFoldersChanged: onHiddenFoldersChanged,
        ),
      );
    },
  );
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: const SettingsPanelContent(),
    );
  }
}

class SettingsPanelContent extends StatefulWidget {
  final Future<void> Function()? onHiddenFoldersChanged;

  const SettingsPanelContent({
    super.key,
    this.onHiddenFoldersChanged,
  });

  @override
  State<SettingsPanelContent> createState() => _SettingsPanelContentState();
}

class _SettingsPanelContentState extends State<SettingsPanelContent> {
  final PdfScannerService _scannerService = PdfScannerService.instance;
  EditorSettings _editorSettings = EditorSettingsService.settingsNotifier.value;
  List<String> _hiddenFolders = [];

  @override
  void initState() {
    super.initState();
    EditorSettingsService.loadSettings().then((s) {
      if (mounted && !identical(s, _editorSettings)) {
        setState(() => _editorSettings = s);
      }
    });
    _loadHiddenFolders();
  }

  Future<void> _loadHiddenFolders() async {
    final hidden = await _scannerService.getHiddenFolders();
    final sorted = hidden.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (mounted) {
      setState(() => _hiddenFolders = sorted);
    }
  }

  Future<void> _updateEditorSettings(EditorSettings updated) async {
    if (mounted) {
      setState(() => _editorSettings = updated);
    }
    await EditorSettingsService.saveSettings(updated);
  }

  Future<void> _addHiddenFolder() async {
    final picked = await _scannerService.pickDirectory();
    if (picked == null) return;
    final added = await _scannerService.addHiddenFolder(picked);
    if (!mounted) return;
    if (added) {
      await _loadHiddenFolders();
      await widget.onHiddenFoldersChanged?.call();
    } else {
      final normalized = PdfScannerService.normalizeFolderPath(picked);
      final isRoot = normalized.isEmpty ||
          normalized == '/' ||
          RegExp(r'^[A-Za-z]:[\\/]?$').hasMatch(normalized);
      AppToast.show(
        context,
        isRoot ? 'Cannot hide root directory' : 'Folder is already hidden',
        icon: Icons.info_outline_rounded,
      );
    }
  }

  Future<void> _removeHiddenFolder(String folderPath) async {
    await _scannerService.removeHiddenFolder(folderPath);
    await _loadHiddenFolders();
    await widget.onHiddenFoldersChanged?.call();
  }

  Future<void> _clearHiddenFolders() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unhide All Folders?'),
        content: const Text(
          'All hidden folders will appear in the library again.',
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
      await widget.onHiddenFoldersChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        // Section: Editor & Annotation
        const SettingsSectionHeader(
          title: 'Editor & Annotation',
          icon: Icons.edit_note_rounded,
        ),
        const SizedBox(height: 8),
        TextBoxFontCard(
          selectedFont: _editorSettings.textBoxFont,
          onFontSelected: (font) => _updateEditorSettings(
            _editorSettings.copyWith(textBoxFont: font),
          ),
        ),
        const SizedBox(height: 12),
        AnnotationPersistenceModeCard(
          selectedMode: _editorSettings.annotationPersistenceMode,
          onModeSelected: (mode) => _updateEditorSettings(
            _editorSettings.copyWith(annotationPersistenceMode: mode),
          ),
        ),
        const SizedBox(height: 12),
        LatexOperatorsCard(
          editorSettings: _editorSettings,
          onSettingsUpdated: _updateEditorSettings,
        ),

        const SizedBox(height: 22),

        // Section: Storage & Maintenance
        const SettingsSectionHeader(
          title: 'Storage & Maintenance',
          icon: Icons.storage_rounded,
        ),
        const SizedBox(height: 8),
        const ThumbnailCacheCard(),
        const SizedBox(height: 12),
        HiddenFoldersCard(
          hiddenFolders: _hiddenFolders,
          onAddFolder: _addHiddenFolder,
          onRemoveFolder: _removeHiddenFolder,
          onClearAll: _clearHiddenFolders,
        ),
        const SizedBox(height: 12),
        MemoryPerformanceCard(
          maxMountedCleanTabs: _editorSettings.maxMountedCleanTabs,
          perTabMemoryCacheMb: _editorSettings.perTabMemoryCacheMb,
          onMaxTabsChanged: (count) => _updateEditorSettings(
            _editorSettings.copyWith(maxMountedCleanTabs: count),
          ),
          onCacheMbChanged: (mb) => _updateEditorSettings(
            _editorSettings.copyWith(perTabMemoryCacheMb: mb),
          ),
        ),

        const SizedBox(height: 22),

        // Section: About
        const SettingsSectionHeader(
          title: 'About',
          icon: Icons.info_outline_rounded,
        ),
        const SizedBox(height: 8),
        const AboutSettingsCard(versionLabel: 'Version 1.6.2'),
        const SizedBox(height: 24),
      ],
    );
  }
}
