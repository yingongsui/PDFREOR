import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Shows a desktop-friendly panel sliding in from the right edge of the window.
/// Shared by Settings, Sort Options, and PDF Thumbnails for a unified look and motion.
Future<T?> showRightSideSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String barrierLabel = 'Close panel',
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, anim1, anim2) {
      return Align(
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
      );
    },
    transitionBuilder: (context, anim1, anim2, child) {
      final curved = CurvedAnimation(
        parent: anim1,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1.0, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

/// Shared visual container and header chrome for right-side slide-out panels.
class RightSideSheetPanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? titleBadge;
  final double maxWidth;
  final VoidCallback onClose;
  final Widget child;
  final Color? backgroundColor;

  const RightSideSheetPanel({
    super.key,
    required this.icon,
    required this.title,
    this.titleBadge,
    this.maxWidth = 420.0,
    required this.onClose,
    required this.child,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final panelWidth = math.min(maxWidth, screenSize.width * 0.92);
    final effectiveBg = backgroundColor ??
        (isDark ? const Color(0xFF13171D) : const Color(0xFFF6F8FC));

    return Material(
      color: effectiveBg,
      child: Container(
        width: panelWidth,
        height: screenSize.height,
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.48 : 0.16),
              blurRadius: 24,
              offset: const Offset(-6, 0),
            ),
          ],
        ),
        child: SafeArea(
          left: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Unified Header Bar
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                color: colorScheme.surface,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        icon,
                        size: 19,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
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
                                letterSpacing: -0.1,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (titleBadge != null) ...[
                            const SizedBox(width: 8),
                            titleBadge!,
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
