import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../services/editor_settings_service.dart';
import '../../widgets/app_snackbar.dart';
import 'settings_widgets.dart';

class PermissionsSettingsCard extends StatelessWidget {
  final bool hasPermission;
  final bool isChecking;
  final VoidCallback onGrantAccess;
  final VoidCallback onOpenSettings;

  const PermissionsSettingsCard({
    super.key,
    required this.hasPermission,
    required this.isChecking,
    required this.onGrantAccess,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SettingsIconBadge(
                icon: hasPermission ? Icons.check_circle_rounded : Icons.warning_rounded,
                color: hasPermission ? Colors.green : Colors.orange,
                backgroundColor: hasPermission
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
                      isChecking
                          ? 'Checking permission status...'
                          : hasPermission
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
                  color: isChecking
                      ? theme.colorScheme.surfaceContainerHighest
                      : (hasPermission
                          ? Colors.green.withValues(alpha: 0.15)
                          : Colors.orange.withValues(alpha: 0.15)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isChecking
                      ? 'CHECKING'
                      : (hasPermission ? 'GRANTED' : 'REQUIRED'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isChecking
                        ? theme.colorScheme.onSurfaceVariant
                        : (hasPermission ? Colors.green.shade800 : Colors.orange.shade900),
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
              if (isChecking)
                const SizedBox(
                  height: 40,
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (!hasPermission)
                SettingsActionButton(
                  onPressed: onGrantAccess,
                  icon: Icons.lock_open_rounded,
                  label: 'Grant Access',
                  variant: SettingsActionVariant.primary,
                )
              else
                SettingsActionButton(
                  onPressed: onOpenSettings,
                  icon: Icons.settings_rounded,
                  label: 'Manage in Settings',
                  variant: SettingsActionVariant.secondary,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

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
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SettingsIconBadge(icon: Icons.font_download_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Text Box Font Style',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Font family used during input typing and in the saved PDF',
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
              const spacing = 10.0;
              final cardWidth = (constraints.maxWidth - spacing * 2) / 3;
              return Row(
                children: [
                  for (int i = 0; i < _fontOptions.length; i++) ...[
                    if (i > 0) const SizedBox(width: spacing),
                    SizedBox(
                      width: cardWidth,
                      child: _SelectableOptionCard(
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
                                fontFamily: _fontOptions[i].font.cssFontFamily,
                                color: selectedFont == _fontOptions[i].font
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _fontOptions[i].label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              _fontOptions[i].subtitle,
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
                    fontFamily: selectedFont.cssFontFamily,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsCard(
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
              final threeColumns = constraints.maxWidth >= 560;
              const spacing = 10.0;
              final cardWidth = threeColumns
                  ? (constraints.maxWidth - spacing * 2) / 3
                  : constraints.maxWidth;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final option in _options)
                    SizedBox(
                      width: cardWidth,
                      child: _SelectableOptionCard(
                        selected: selectedMode == option.mode,
                        onTap: () => onModeSelected(option.mode),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: (selectedMode == option.mode
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                option.icon,
                                size: 18,
                                color: selectedMode == option.mode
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
    final peakMb = maxMountedCleanTabs * perTabMemoryCacheMb;
    final isHighMemory = peakMb >= 512;

    return SettingsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SettingsIconBadge(icon: Icons.memory_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Memory & Render Cache',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      'Clean tabs kept in memory and per-tab PDF bitmap cache',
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
                _SelectableOptionCard(
                  selected: maxMountedCleanTabs == count,
                  onTap: () => onMaxTabsChanged(count),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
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
                _SelectableOptionCard(
                  selected: perTabMemoryCacheMb == mb,
                  onTap: () => onCacheMbChanged(mb),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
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
                  isHighMemory ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
                  size: 16,
                  color: isHighMemory
                      ? Colors.orange.shade800
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isHighMemory
                        ? 'Peak clean cache: $maxMountedCleanTabs × $perTabMemoryCacheMb MB = $peakMb MB (recommended for 8 GB+ RAM devices)'
                        : 'Peak clean cache: $maxMountedCleanTabs × $perTabMemoryCacheMb MB = $peakMb MB • Unsaved tabs are never evicted',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isHighMemory
                          ? Colors.orange.shade900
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
  const AboutSettingsCard({super.key});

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
                    'Version 3.5.2',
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
          const SettingsFeatureRow(icon: Icons.tab_rounded, text: 'Multi-tab document management'),
          const SettingsFeatureRow(icon: Icons.draw_rounded, text: 'Stylus palm rejection & hardware button eraser'),
          const SettingsFeatureRow(icon: Icons.category_rounded, text: 'Vector shapes, text boxes & ink drawing'),
          const SettingsFeatureRow(icon: Icons.folder_rounded, text: 'Folder grouping & library organization'),
        ],
      ),
    );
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
