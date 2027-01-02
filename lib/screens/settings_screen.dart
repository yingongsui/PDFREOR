import 'package:material_ui/material_ui.dart';
import '../services/editor_settings_service.dart';
import '../services/pdf_scanner_service.dart';
import '../widgets/app_snackbar.dart';
import 'settings/hidden_folders_section.dart';
import 'settings/latex_operators_section.dart';
import 'settings/settings_cards.dart';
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
  EditorSettings _editorSettings = EditorSettingsService.settingsNotifier.value;
  List<String> _hiddenFolders = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermission();
    _loadHiddenFolders();
    EditorSettingsService.loadSettings().then((s) {
      if (mounted && !identical(s, _editorSettings)) {
        setState(() => _editorSettings = s);
      }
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          const SettingsSectionHeader(title: 'Permissions', icon: Icons.security_rounded),
          const SizedBox(height: 8),
          PermissionsSettingsCard(
            hasPermission: _hasPermission,
            isChecking: _isChecking,
            onGrantAccess: _requestPermission,
            onOpenSettings: () => _scannerService.openSettings(),
          ),
          const SizedBox(height: 24),
          const SettingsSectionHeader(title: 'Editor & Annotation', icon: Icons.edit_note_rounded),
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
          const SizedBox(height: 24),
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
          const SizedBox(height: 24),
          const SettingsSectionHeader(title: 'About', icon: Icons.info_outline_rounded),
          const SizedBox(height: 8),
          const AboutSettingsCard(),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

