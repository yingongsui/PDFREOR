import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Shared entrance/exit transition for floating right-side windows.
Widget buildFloatingPanelTransition(Animation<double> animation, Widget child) {
  return FadeTransition(
    opacity: animation,
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.06, 0.0),
        end: Offset.zero,
      ).animate(animation),
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.96, end: 1.0).animate(animation),
        alignment: Alignment.centerRight,
        child: child,
      ),
    ),
  );
}

/// Shows a desktop-friendly rounded floating window anchored near the right edge.
/// Shared by Settings, Sort Options, and Reorder Operators.
Future<T?> showRightSideSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String barrierLabel = 'Close panel',
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: 0.24),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, anim1, anim2) {
      final screenWidth = MediaQuery.sizeOf(dialogContext).width;
      final outerMargin = screenWidth < 520 ? 10.0 : RightSideSheetPanel.outerMargin;

      return SafeArea(
        child: Padding(
          padding: EdgeInsets.all(outerMargin),
          child: Align(
            alignment: Alignment.centerRight,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  Navigator.of(dialogContext).maybePop();
                },
              },
              child: Focus(
                autofocus: true,
                child: Material(
                  color: Colors.transparent,
                  child: builder(dialogContext),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, anim1, anim2, child) {
      final curved = CurvedAnimation(
        parent: anim1,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return buildFloatingPanelTransition(curved, child);
    },
  );
}

/// Shared floating rounded-rectangle window container and header chrome.
class RightSideSheetPanel extends StatelessWidget {
  static const double outerMargin = 16.0;
  static const double cornerRadius = 20.0;

  final IconData icon;
  final String title;
  final int? badgeCount;
  final Widget? titleBadge;
  final double maxWidth;
  final double? maxHeight;
  final bool fitContent;
  final VoidCallback onClose;
  final Widget child;
  final Color? backgroundColor;

  const RightSideSheetPanel({
    super.key,
    required this.icon,
    required this.title,
    this.badgeCount,
    this.titleBadge,
    this.maxWidth = 420.0,
    this.maxHeight,
    this.fitContent = false,
    required this.onClose,
    required this.child,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final radius = BorderRadius.circular(cornerRadius);
    final effectiveBg = backgroundColor ??
        (isDark ? const Color(0xFF161B22) : const Color(0xFFF8FAFD));
    final borderColor =
        colorScheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.65);

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                if (titleBadge != null || badgeCount != null) ...[
                  const SizedBox(width: 8),
                  titleBadge ??
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$badgeCount',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              backgroundColor: colorScheme.surfaceContainerHighest
                  .withValues(alpha: isDark ? 0.45 : 0.65),
              foregroundColor: colorScheme.onSurfaceVariant,
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
              shape: const CircleBorder(),
            ),
            onPressed: onClose,
          ),
        ],
      ),
    );

    final bodyDivider = Divider(
      height: 1,
      thickness: 1,
      color: colorScheme.outlineVariant.withValues(alpha: isDark ? 0.26 : 0.38),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final fallbackMargin = media.size.width < 520 ? 10.0 : outerMargin;
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : math.max(0.0, media.size.width - fallbackMargin * 2);
        final availableHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : math.max(
                0.0,
                media.size.height - media.padding.vertical - fallbackMargin * 2,
              );
        final panelWidth = math.min(maxWidth, availableWidth);
        final resolvedMaxHeight = maxHeight != null
            ? math.min(maxHeight!, availableHeight)
            : availableHeight;

        return Container(
          width: panelWidth,
          height: fitContent ? null : resolvedMaxHeight,
          constraints: fitContent
              ? BoxConstraints(maxHeight: resolvedMaxHeight)
              : null,
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.52 : 0.14),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: effectiveBg,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(color: borderColor, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: fitContent ? MainAxisSize.min : MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                bodyDivider,
                if (fitContent)
                  Flexible(
                    fit: FlexFit.loose,
                    child: child,
                  )
                else
                  Expanded(child: child),
              ],
            ),
          ),
        );
      },
    );
  }
}
