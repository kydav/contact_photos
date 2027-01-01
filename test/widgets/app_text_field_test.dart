import 'package:contact_photos/ui/app_text_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late TextEditingController controller;

  setUp(() => controller = TextEditingController());
  tearDown(() => controller.dispose());

  Future<Rect> pumpField(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: AppTextField(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.getRect(find.byType(AppTextField));
  }

  bool focused(WidgetTester tester) => tester
      .state<EditableTextState>(find.byType(EditableText))
      .widget
      .focusNode
      .hasFocus;

  testWidgets('tapping near any edge focuses the field', (tester) async {
    final rect = await pumpField(tester);
    expect(rect.height, 52);

    for (final point in [
      rect.topCenter + const Offset(0, 3),
      rect.bottomCenter - const Offset(0, 3),
      rect.centerLeft + const Offset(4, 0),
      rect.centerRight - const Offset(4, 0),
    ]) {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(focused(tester), isFalse);

      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(focused(tester), isTrue, reason: 'tap at $point');

      // A second tap on the padding must not close the keyboard.
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(focused(tester), isTrue, reason: 'second tap at $point');
    }
  });

  testWidgets('tapping outside still closes the keyboard', (tester) async {
    final rect = await pumpField(tester);
    await tester.tapAt(rect.center);
    await tester.pumpAndSettle();
    expect(focused(tester), isTrue);

    await tester.tapAt(rect.bottomCenter + const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(focused(tester), isFalse);
  });

  testWidgets('clear button works across its whole 48 point area', (
    tester,
  ) async {
    final rect = await pumpField(tester);
    expect(find.byIcon(Icons.cancel), findsNothing);

    for (final point in [
      rect.centerRight - const Offset(3, 0),
      rect.centerRight - const Offset(45, 0),
      rect.topRight + const Offset(-24, 4),
      rect.bottomRight + const Offset(-24, -4),
    ]) {
      controller.text = 'Acme';
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.cancel), findsOneWidget);

      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty, reason: 'tap at $point');
      expect(focused(tester), isTrue);
    }
  });
}
