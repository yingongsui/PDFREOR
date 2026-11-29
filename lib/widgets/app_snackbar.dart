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
  final pillColor = backgroundColor ?? theme.colorScheme.inverseSurface;
  final foregroundColor = backgroundColor != null
      ? Colors.white
      : theme.colorScheme.onInverseSurface;
  final actionColor = action?.textColor ??
      (backgroundColor == null ? theme.colorScheme.inversePrimary : Colors.white);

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
            elevation: 6,
            shadowColor: Colors.black38,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(
                color: foregroundColor.withValues(alpha: 0.12),
                width: 0.8,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                action != null ? 8 : 16,
                10,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: foregroundColor, size: 18),
                    const SizedBox(width: 8),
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
                        fontWeight: FontWeight.w500,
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
