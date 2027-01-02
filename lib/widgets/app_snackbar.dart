import 'package:material_ui/material_ui.dart';

/// Displays a floating capsule-shaped notification pill near the bottom center
/// of the nearest [ScaffoldMessenger].
void showAppSnackBar(
  BuildContext context,
  String message, {
  Color? backgroundColor,
  IconData? icon,
  Duration duration = const Duration(seconds: 2),
  bool replaceCurrent = true,
  SnackBarAction? action,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  if (replaceCurrent) {
    messenger.hideCurrentSnackBar();
  }

  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final accentColor = backgroundColor ?? theme.colorScheme.primary;
  final pillColor =
      theme.colorScheme.surface.withValues(alpha: isDark ? 0.94 : 0.97);
  final foregroundColor = theme.colorScheme.onSurface;
  final borderColor = backgroundColor != null
      ? accentColor.withValues(alpha: isDark ? 0.48 : 0.40)
      : theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65);
  final actionColor = action?.textColor ?? accentColor;

  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      duration: duration,
      content: Align(
        alignment: Alignment.center,
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            color: pillColor,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(
                color: borderColor,
                width: 1.0,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                9,
                action != null ? 8 : 16,
                9,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: accentColor, size: 16),
                    ),
                    const SizedBox(width: 9),
                  ] else if (backgroundColor != null) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: accentColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 9),
                  ],
                  Flexible(
                    child: Text(
                      message,
                      textAlign: (icon == null && action == null)
                          ? TextAlign.center
                          : TextAlign.start,
                      style: TextStyle(
                        color: foregroundColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: () {
                        messenger.hideCurrentSnackBar();
                        action.onPressed();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: actionColor,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        action.label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
