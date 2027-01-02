import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfreor/widgets/app_snackbar.dart';

void main() {
  testWidgets('showAppSnackBar renders centered compact bottom capsule with icon and action', (
    tester,
  ) async {
    var undoCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showAppSnackBar(
                    context,
                    'Saved as Advanced (Editable)!',
                    backgroundColor: Colors.green,
                    icon: Icons.check_circle_rounded,
                  ),
                  child: const Text('Show Save'),
                ),
                TextButton(
                  onPressed: () => showAppSnackBar(
                    context,
                    'Hid "Notes"',
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () => undoCount++,
                    ),
                  ),
                  child: const Text('Show Undo'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show Save'));
    await tester.pumpAndSettle();

    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.behavior, SnackBarBehavior.floating);
    expect(snackBar.backgroundColor, Colors.transparent);
    expect(snackBar.elevation, 0);

    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('Saved as Advanced (Editable)!'), findsOneWidget);

    final capsuleFinder = find.byWidgetPredicate(
      (w) =>
          w is Material &&
          w.elevation == 0 &&
          w.shape is RoundedRectangleBorder &&
          (w.shape as RoundedRectangleBorder).borderRadius == BorderRadius.circular(26) &&
          (w.shape as RoundedRectangleBorder).side.color == Colors.green.withValues(alpha: 0.40),
    );
    expect(capsuleFinder, findsOneWidget);

    final capsuleSize = tester.getSize(capsuleFinder);
    final screenSize = tester.getSize(find.byType(Scaffold));
    expect(capsuleSize.width, lessThan(screenSize.width * 0.75));

    await tester.tap(find.text('Show Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Hid "Notes"'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undoCount, 1);
  });
}
