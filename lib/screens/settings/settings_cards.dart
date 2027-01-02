import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../services/editor_settings_service.dart';
import '../../services/platform_bridge.dart';
import '../../widgets/app_toast.dart';
import 'settings_widgets.dart';

class TextBoxFontCard extends StatelessWidget {
  final AppFontFamily selectedFont;
  final ValueChanged<AppFontFamily> onFontSelected;

  const TextBoxFontCard({
    super.key,
    required this.selectedFont,
    required this.onFontSelected,
  });

  static const _fontOptions = [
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SettingsCardHeader(
            icon: Icons.font_download_outlined,
            title: 'Text Box Font Style',
            subtitle: 'Font family used during input typing and in the saved PDF',
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < _fontOptions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: SelectableSettingsOptionCard(
                      selected: selectedFont == _fontOptions[i].font,
                      onTap: () => onFontSelected(_fontOptions[i].font),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _fontOptions[i].sample,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              fontFamily: _fontOptions[i].font.fontFamily,
                              fontFamilyFallback:
                                  _fontOptions[i].font.fontFamilyFallback,
                              color: selectedFont == _fontOptions[i].font
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _fontOptions[i].label,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: selectedFont == _fontOptions[i].font
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _fontOptions[i].subtitle,
                            style: TextStyle(
                              fontSize: 11.5,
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
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.36),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Live Font Preview:',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'One more time, 1 more chance.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    fontFamily: selectedFont.fontFamily,
                    fontFamilyFallback: selectedFont.fontFamilyFallback,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AnnotationPersistenceModeCard extends StatelessWidget {
  final AnnotationPersistenceMode selectedMode;
  final ValueChanged<AnnotationPersistenceMode> onModeSelected;

  const AnnotationPersistenceModeCard({
    super.key,
    required this.selectedMode,
    required this.onModeSelected,
  });

  static const _options = [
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

  Widget _buildModeOptionCard(
    ThemeData theme,
    ({
      AnnotationPersistenceMode mode,
      IconData icon,
      String title,
      String subtitle,
    }) option,
  ) {
    final isSelected = selectedMode == option.mode;
    final accent = isSelected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return SelectableSettingsOptionCard(
      selected: isSelected,
      onTap: () => onModeSelected(option.mode),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(option.icon, size: 18, color: accent),
          ),
          const SizedBox(height: 9),
          Text(
            option.title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            option.subtitle,
            style: TextStyle(
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.32,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SettingsCardHeader(
            icon: Icons.layers_rounded,
            title: 'Annotation Persistence Mode',
            subtitle: 'Default format on open and Save (right-click Save for options)',
            titleFontSize: 15,
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 560) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < _options.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _buildModeOptionCard(theme, _options[i]),
                        ),
                      ],
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < _options.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _buildModeOptionCard(theme, _options[i]),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class ThumbnailCacheCard extends StatelessWidget {
  const ThumbnailCacheCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsCard(
      child: SettingsCardHeader(
        icon: Icons.cleaning_services_rounded,
        title: 'Thumbnail Cache',
        subtitle: 'Free memory and reload document cover previews',
        titleFontSize: 15,
        trailing: SettingsActionButton(
          onPressed: () => showClearThumbnailCacheDialog(context),
          icon: Icons.delete_sweep_outlined,
          label: 'Clear Cache',
          variant: SettingsActionVariant.neutral,
        ),
      ),
    );
  }
}

class MemoryPerformanceCard extends StatelessWidget {
  final int maxMountedCleanTabs;
  final int perTabMemoryCacheMb;
  final ValueChanged<int> onMaxTabsChanged;
  final ValueChanged<int> onCacheMbChanged;

  const MemoryPerformanceCard({
    super.key,
    required this.maxMountedCleanTabs,
    required this.perTabMemoryCacheMb,
    required this.onMaxTabsChanged,
    required this.onCacheMbChanged,
  });

  static const _tabOptions = [3, 5, 8, 10];
  static const _cacheMbOptions = [32, 64, 96, 128, 192];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final peakMb = maxMountedCleanTabs * perTabMemoryCacheMb;
    final isHighMemory = peakMb >= 512;

    return SettingsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SettingsCardHeader(
            icon: Icons.memory_rounded,
            title: 'Memory & Render Cache',
            subtitle: 'Clean tabs kept in memory and per-tab PDF bitmap cache',
            titleFontSize: 15,
          ),
          const SizedBox(height: 14),
          Text(
            'Clean Tabs Kept in Memory',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final count in _tabOptions)
                SelectableSettingsOptionCard(
                  selected: maxMountedCleanTabs == count,
                  onTap: () => onMaxTabsChanged(count),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      count == 1 ? '1 tab' : '$count tabs',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: maxMountedCleanTabs == count
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Per-Tab Render Cache',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mb in _cacheMbOptions)
                SelectableSettingsOptionCard(
                  selected: perTabMemoryCacheMb == mb,
                  onTap: () => onCacheMbChanged(mb),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '$mb MB',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: perTabMemoryCacheMb == mb
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isHighMemory
                  ? Colors.orange.withValues(alpha: 0.12)
                  : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isHighMemory
                    ? Colors.orange.withValues(alpha: 0.45)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isHighMemory
                      ? Icons.warning_amber_rounded
                      : Icons.info_outline_rounded,
                  size: 16,
                  color: isHighMemory
                      ? (isDark ? Colors.orange.shade300 : Colors.orange.shade800)
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isHighMemory
                        ? 'Estimated clean peak: $maxMountedCleanTabs × $perTabMemoryCacheMb MB = $peakMb MB (recommended for 8 GB+ RAM). Unsaved tabs stay pinned.'
                        : 'Estimated clean peak: $maxMountedCleanTabs × $perTabMemoryCacheMb MB = $peakMb MB. Unsaved tabs stay pinned in memory.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isHighMemory
                          ? (isDark ? Colors.orange.shade200 : Colors.orange.shade900)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AboutSettingsCard extends StatelessWidget {
  final String versionLabel;

  const AboutSettingsCard({
    super.key,
    required this.versionLabel,
  });

  static const String _githubUrl = 'https://github.com/yingongsui/PDFREOR';

  Future<void> _copyGitHubLink(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: _githubUrl));
    if (!context.mounted) return;
    AppToast.show(
      context,
      'GitHub link copied to clipboard',
      icon: Icons.check_circle_outline_rounded,
    );
  }

  Future<void> _openGitHubUrl(BuildContext context) async {
    final success = await PlatformBridge.openUrl(_githubUrl);
    if (!success && context.mounted) {
      await _copyGitHubLink(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsCard(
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
                    versionLabel,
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
            'A fast, responsive PDF reader and annotation editor for desktop.',
            style: TextStyle(
              fontSize: 13.5,
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Material(
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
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
                            _githubUrl,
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
          const SettingsFeatureRow(
            icon: Icons.tab_rounded,
            text: 'Multi-tab document management & fast in-PDF search',
          ),
          const SettingsFeatureRow(
            icon: Icons.category_rounded,
            text: 'Vector shapes, text boxes, LaTeX math & ink annotation',
          ),
          const SettingsFeatureRow(
            icon: Icons.layers_rounded,
            text: 'Editable (Advanced) & flattened (Standard) PDF saving',
          ),
          const SettingsFeatureRow(
            icon: Icons.folder_rounded,
            text: 'Folder grouping & instant library organization',
          ),
          SettingsFeatureRow(
            icon: Icons.mouse_rounded,
            text:
                'Mouse text selection, right-click context menus & ${Platform.isMacOS ? 'Cmd' : 'Ctrl'} + Scroll zoom',
          ),
          const SettingsFeatureRow(
            icon: Icons.keyboard_rounded,
            text: 'Keyboard shortcuts (Find, Save, Close Tab, Undo/Redo, Copy/Paste & Delete)',
          ),
          const SettingsFeatureRow(
            icon: Icons.content_paste_rounded,
            text: 'Clipboard image & text paste with resize and quick delete',
          ),
        ],
      ),
    );
  }
}
