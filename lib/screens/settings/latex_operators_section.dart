import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import '../../services/editor_settings_service.dart';
import '../../widgets/app_snackbar.dart';
import 'settings_widgets.dart';

class _LatexFormulaText extends StatelessWidget {
  final String operatorTex;
  final double fontSize;

  const _LatexFormulaText({
    required this.operatorTex,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return Math.tex(
      operatorTex,
      textStyle: TextStyle(
        fontSize: fontSize,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      mathStyle: MathStyle.display,
      onErrorFallback: (_) => Text(
        operatorTex,
        style: const TextStyle(fontSize: 12),
      ),
    );
  }
}

class LatexOperatorsCard extends StatelessWidget {
  final EditorSettings editorSettings;
  final Future<void> Function(EditorSettings updated) onSettingsUpdated;

  const LatexOperatorsCard({
    super.key,
    required this.editorSettings,
    required this.onSettingsUpdated,
  });

  Future<void> _showAddOperatorDialog(BuildContext context) async {
    final added = await showDialog<String>(
      context: context,
      builder: (_) => const AddOperatorDialog(),
    );
    if (added == null || added.isEmpty) return;
    final current = List<String>.from(editorSettings.latexQuickOperators);
    if (current.contains(added)) {
      if (context.mounted) {
        showAppSnackBar(context, 'Operator already exists');
      }
      return;
    }
    current.add(added);
    await onSettingsUpdated(
      editorSettings.copyWith(latexQuickOperators: current),
    );
  }

  Future<void> _showEditOperatorDialog(BuildContext context, int index) async {
    final operators = editorSettings.latexQuickOperators;
    if (index < 0 || index >= operators.length) return;
    final original = operators[index];
    final edited = await showDialog<String>(
      context: context,
      builder: (_) => AddOperatorDialog(initialText: original),
    );
    if (edited == null || edited.isEmpty || edited == original) return;
    final current = List<String>.from(operators);
    if (current.contains(edited)) {
      if (context.mounted) {
        showAppSnackBar(context, 'Operator already exists');
      }
      return;
    }
    current[index] = edited;
    await onSettingsUpdated(
      editorSettings.copyWith(latexQuickOperators: current),
    );
  }

  Future<void> _showReorderOperatorsSheet(BuildContext context) async {
    final theme = Theme.of(context);
    final reorderedList = List<String>.from(editorSettings.latexQuickOperators);
    var changed = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.75,
                ),
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Icon(Icons.swap_vert_rounded, color: theme.colorScheme.primary),
                          const SizedBox(width: 10),
                          const Text(
                            'Reorder Operators',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          FilledButton.tonal(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('Done'),
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Drag the handle on the right to reorder formula shortcuts',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    ),
                    const Divider(),
                    Expanded(
                      child: ReorderableListView.builder(
                        itemCount: reorderedList.length,
                        onReorderItem: (oldIndex, newIndex) {
                          setSheetState(() {
                            final item = reorderedList.removeAt(oldIndex);
                            reorderedList.insert(newIndex, item);
                            changed = true;
                          });
                        },
                        itemBuilder: (context, index) {
                          final op = reorderedList[index];
                          return ListTile(
                            key: ValueKey('op_reorder_$op'),
                            leading: Container(
                              width: 52,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                                ),
                              ),
                              child: _LatexFormulaText(operatorTex: op, fontSize: 14),
                            ),
                            title: Text(
                              op,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  onPressed: () {
                                    setSheetState(() {
                                      reorderedList.removeAt(index);
                                      changed = true;
                                    });
                                  },
                                ),
                                ReorderableDragStartListener(
                                  index: index,
                                  child: const Padding(
                                    padding: EdgeInsets.all(8.0),
                                    child: Icon(Icons.drag_handle_rounded, color: Colors.grey),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (changed) {
      await onSettingsUpdated(
        editorSettings.copyWith(latexQuickOperators: reorderedList),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final operators = editorSettings.latexQuickOperators;
    return SettingsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              SettingsIconBadge(icon: Icons.functions_rounded),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Math Formula Operators',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Quick shortcuts available when editing formulas • Drag to reorder',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < operators.length; i++)
                  DragTarget<int>(
                    onWillAcceptWithDetails: (details) => details.data != i,
                    onAcceptWithDetails: (details) async {
                      final oldIndex = details.data;
                      final newIndex = i;
                      final updatedList = List<String>.from(operators);
                      final item = updatedList.removeAt(oldIndex);
                      updatedList.insert(newIndex, item);
                      await onSettingsUpdated(
                        editorSettings.copyWith(latexQuickOperators: updatedList),
                      );
                    },
                    builder: (context, candidateData, rejectedData) {
                      final isTargeted = candidateData.isNotEmpty;
                      final chipWidget = InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _showEditOperatorDialog(context, i),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 32),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.drag_indicator_rounded,
                                size: 14,
                                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 6),
                              _LatexFormulaText(operatorTex: operators[i], fontSize: 13),
                              const SizedBox(width: 6),
                              Tooltip(
                                message: 'Delete',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () async {
                                    final updatedList = List<String>.from(operators)..removeAt(i);
                                    await onSettingsUpdated(
                                      editorSettings.copyWith(latexQuickOperators: updatedList),
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );

                      return LongPressDraggable<int>(
                        data: i,
                        delay: const Duration(milliseconds: 180),
                        hapticFeedbackOnStart: true,
                        feedback: Material(
                          elevation: 6,
                          borderRadius: BorderRadius.circular(8),
                          color: Colors.transparent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: theme.colorScheme.primary, width: 1.5),
                              boxShadow: const [
                                BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 3)),
                              ],
                            ),
                            child: _LatexFormulaText(operatorTex: operators[i], fontSize: 14),
                          ),
                        ),
                        childWhenDragging: Opacity(opacity: 0.25, child: chipWidget),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: isTargeted
                                ? Border.all(color: theme.colorScheme.primary, width: 2)
                                : null,
                            color: isTargeted
                                ? theme.colorScheme.primary.withValues(alpha: 0.12)
                                : Colors.transparent,
                          ),
                          child: chipWidget,
                        ),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SettingsActionButton(
                    onPressed: () async {
                      await onSettingsUpdated(
                        editorSettings.copyWith(latexQuickOperators: kDefaultLatexOperators),
                      );
                      if (context.mounted) {
                        showAppSnackBar(context, 'Operators reset to default');
                      }
                    },
                    icon: Icons.restore_rounded,
                    label: 'Reset Defaults',
                    variant: SettingsActionVariant.danger,
                  ),
                  SettingsActionButton(
                    onPressed: () => _showReorderOperatorsSheet(context),
                    icon: Icons.swap_vert_rounded,
                    label: 'Reorder List',
                    variant: SettingsActionVariant.secondary,
                  ),
                  SettingsActionButton(
                    onPressed: () => _showAddOperatorDialog(context),
                    icon: Icons.add_rounded,
                    label: 'Add Operator',
                    variant: SettingsActionVariant.primary,
                  ),
                ],
              ),
            ),
          ],
        ),
    );
  }
}

class AddOperatorDialog extends StatefulWidget {
  final String? initialText;

  const AddOperatorDialog({super.key, this.initialText});

  @override
  State<AddOperatorDialog> createState() => _AddOperatorDialogState();
}

class _AddOperatorDialogState extends State<AddOperatorDialog> {
  late final TextEditingController _controller;

  bool get _isEditing => widget.initialText != null;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.functions_rounded, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(_isEditing ? 'Edit Math Operator' : 'Add Math Operator'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _isEditing
                ? 'Update the LaTeX operator or formula snippet:'
                : 'Enter a LaTeX operator or formula snippet to add to the quick bar:',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.none,
            style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: r'e.g. \vec{v}, \mathbb{R}, \nabla',
              isDense: true,
            ),
            onSubmitted: (_) {
              final text = _controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(context, text);
              }
            },
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final text = value.text.trim();
              return Container(
                constraints: const BoxConstraints(minHeight: 38),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                alignment: Alignment.center,
                child: text.isEmpty
                    ? Text(
                        'Preview',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      )
                    : Math.tex(
                        text,
                        textStyle: const TextStyle(fontSize: 16),
                        mathStyle: MathStyle.display,
                        onErrorFallback: (_) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: Colors.amber.shade700,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Incomplete syntax (snippet still allowed)',
                                style: TextStyle(
                                  color: Colors.amber.shade700,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              );
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) {
            final text = value.text.trim();
            return FilledButton(
              onPressed: text.isEmpty ? null : () => Navigator.pop(context, text),
              child: Text(_isEditing ? 'Save' : 'Add'),
            );
          },
        ),
      ],
    );
  }
}
