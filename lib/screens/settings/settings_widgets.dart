import 'package:material_ui/material_ui.dart';
import '../../services/pdf_thumbnail_service.dart';
import '../../widgets/app_toast.dart';

class SettingsSectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const SettingsSectionHeader({
    super.key,
    required this.title,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}

class SettingsCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const SettingsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );
  }
}

class SettingsIconBadge extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final Color? backgroundColor;
  final double iconSize;
  final double padding;
  final double borderRadius;

  const SettingsIconBadge({
    super.key,
    required this.icon,
    this.color,
    this.backgroundColor,
    this.iconSize = 22,
    this.padding = 8,
    this.borderRadius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveColor = color ?? theme.colorScheme.primary;
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: backgroundColor ?? effectiveColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(icon, color: effectiveColor, size: iconSize),
    );
  }
}

class SettingsCardHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final double titleFontSize;
  final Widget? trailing;

  const SettingsCardHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.titleFontSize = 16,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SettingsIconBadge(icon: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: titleFontSize, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 12),
          trailing!,
        ],
      ],
    );
  }
}

/// Selectable option card with pure highlight styling (no corner checkmark icon).
class SelectableSettingsOptionCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const SelectableSettingsOptionCard({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = selected
        ? colorScheme.primary.withValues(alpha: isDark ? 0.18 : 0.10)
        : colorScheme.surfaceContainerLow;
    final borderColor = selected
        ? colorScheme.primary
        : colorScheme.outlineVariant.withValues(alpha: 0.55);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor,
          width: selected ? 1.8 : 1.0,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: isDark ? 0.14 : 0.10),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: child,
          ),
        ),
      ),
    );
  }
}

enum SettingsActionVariant { primary, neutral, danger }

/// Unified settings action button sharing identical capsule-card geometry, border weight,
/// soft surface tint, icon/text typography, and hover feedback across all variants.
class SettingsActionButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final SettingsActionVariant variant;

  const SettingsActionButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.variant = SettingsActionVariant.neutral,
  });

  static const _padding = EdgeInsets.symmetric(horizontal: 14, vertical: 9);
  static const _radius = BorderRadius.all(Radius.circular(11));
  static const _textStyle = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final Color fgColor;
    final Color baseBg;
    final Color hoverBg;
    final Color borderColor;

    switch (variant) {
      case SettingsActionVariant.primary:
        fgColor = colorScheme.primary;
        baseBg = colorScheme.primary.withValues(alpha: isDark ? 0.18 : 0.10);
        hoverBg = colorScheme.primary.withValues(alpha: isDark ? 0.26 : 0.16);
        borderColor = colorScheme.primary.withValues(alpha: isDark ? 0.48 : 0.34);
        break;
      case SettingsActionVariant.neutral:
        fgColor = colorScheme.onSurface;
        baseBg = colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.38 : 0.46);
        hoverBg = colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.56 : 0.70);
        borderColor = colorScheme.outlineVariant.withValues(alpha: 0.80);
        break;
      case SettingsActionVariant.danger:
        fgColor = colorScheme.error;
        baseBg = colorScheme.error.withValues(alpha: isDark ? 0.16 : 0.08);
        hoverBg = colorScheme.error.withValues(alpha: isDark ? 0.24 : 0.14);
        borderColor = colorScheme.error.withValues(alpha: isDark ? 0.42 : 0.28);
        break;
    }

    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 15.5),
      label: Text(label),
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 38)),
        padding: const WidgetStatePropertyAll(_padding),
        textStyle: const WidgetStatePropertyAll(_textStyle),
        elevation: const WidgetStatePropertyAll(0),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colorScheme.onSurface.withValues(alpha: 0.38);
          }
          return fgColor;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colorScheme.surfaceContainerHighest.withValues(alpha: 0.18);
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)) {
            return hoverBg;
          }
          return baseBg;
        }),
        overlayColor: WidgetStatePropertyAll(fgColor.withValues(alpha: 0.06)),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              width: 1.0,
            );
          }
          return BorderSide(
            color: states.contains(WidgetState.hovered)
                ? fgColor.withValues(alpha: variant == SettingsActionVariant.neutral ? 0.36 : 0.58)
                : borderColor,
            width: 1.1,
          );
        }),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: _radius),
        ),
      ),
    );
  }
}

class SettingsFeatureRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const SettingsFeatureRow({
    super.key,
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

void showClearThumbnailCacheDialog(BuildContext hostContext) {
  showDialog(
    context: hostContext,
    builder: (dialogContext) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.cleaning_services_rounded, color: Colors.orange),
          SizedBox(width: 8),
          Text('Clear Thumbnail Cache'),
        ],
      ),
      content: const Text(
        'This will clear cached PDF thumbnails. Thumbnails will be regenerated automatically as you browse files.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            Navigator.pop(dialogContext);
            await PdfThumbnailService.instance.clearAllCache();
            if (!hostContext.mounted) return;
            AppToast.show(
              hostContext,
              'Thumbnail cache cleared successfully',
              icon: Icons.check_circle_outline_rounded,
            );
          },
          child: const Text('Clear'),
        ),
      ],
    ),
  );
}
