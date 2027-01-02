import 'package:material_ui/material_ui.dart';

/// Flat translucent capsule shared by transient toasts, the home scan status
/// pill, and the canvas one-shot shape banner.
class FloatingStatusPill extends StatelessWidget {
  final Color? accentColor;
  final EdgeInsetsGeometry padding;
  final BoxConstraints? constraints;
  final Widget? leading;
  final Widget child;
  final Widget? trailing;

  const FloatingStatusPill({
    super.key,
    this.accentColor,
    this.padding = const EdgeInsets.fromLTRB(10, 8, 16, 8),
    this.constraints,
    this.leading,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor =
        theme.colorScheme.surface.withValues(alpha: isDark ? 0.94 : 0.97);
    final borderColor = accentColor != null
        ? accentColor!.withValues(alpha: isDark ? 0.55 : 0.45)
        : theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.5 : 0.65);

    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: constraints,
        padding: padding,
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 9),
            ],
            Flexible(child: child),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Soft rounded icon container used as the leading badge inside [FloatingStatusPill].
class FloatingStatusIconBadge extends StatelessWidget {
  final Color accentColor;
  final Widget child;

  const FloatingStatusIconBadge({
    super.key,
    required this.accentColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}
