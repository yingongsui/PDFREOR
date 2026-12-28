import 'package:material_ui/material_ui.dart';
import '../../services/pdf_thumbnail_service.dart';
import '../../widgets/app_snackbar.dart';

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
    this.padding,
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
        color: backgroundColor ?? effectiveColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(icon, color: effectiveColor, size: iconSize),
    );
  }
}

enum SettingsActionVariant { primary, secondary, subtle, danger }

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
    this.variant = SettingsActionVariant.secondary,
  });

  static const _buttonPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
  static const _buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  static const _textStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
  );

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final iconWidget = Icon(icon, size: 16);
    final labelWidget = Text(label);

    switch (variant) {
      case SettingsActionVariant.primary:
        return FilledButton.tonalIcon(
          onPressed: onPressed,
          icon: iconWidget,
          label: labelWidget,
          style: FilledButton.styleFrom(
            elevation: 0,
            minimumSize: const Size(0, 40),
            padding: _buttonPadding,
            textStyle: _textStyle,
            backgroundColor: colorScheme.primary.withValues(alpha: 0.12),
            foregroundColor: colorScheme.primary,
            shape: _buttonShape.copyWith(
              side: BorderSide(
                color: colorScheme.primary.withValues(alpha: 0.28),
              ),
            ),
          ),
        );
      case SettingsActionVariant.secondary:
        return OutlinedButton.icon(
          onPressed: onPressed,
          icon: iconWidget,
          label: labelWidget,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 40),
            padding: _buttonPadding,
            textStyle: _textStyle,
            backgroundColor: colorScheme.surfaceContainerLow,
            foregroundColor: colorScheme.onSurface,
            side: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.8),
            ),
            shape: _buttonShape,
          ),
        );
      case SettingsActionVariant.subtle:
        return TextButton.icon(
          onPressed: onPressed,
          icon: iconWidget,
          label: labelWidget,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 40),
            padding: _buttonPadding,
            textStyle: _textStyle,
            foregroundColor: colorScheme.onSurfaceVariant,
            shape: _buttonShape,
          ),
        );
      case SettingsActionVariant.danger:
        return TextButton.icon(
          onPressed: onPressed,
          icon: iconWidget,
          label: labelWidget,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 40),
            padding: _buttonPadding,
            textStyle: _textStyle,
            foregroundColor: colorScheme.error,
            shape: _buttonShape,
          ),
        );
    }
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
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: colorScheme.primary),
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
            showAppSnackBar(hostContext, 'Thumbnail cache cleared successfully');
          },
          child: const Text('Clear'),
        ),
      ],
    ),
  );
}
