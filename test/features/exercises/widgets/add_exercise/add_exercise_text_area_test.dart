/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c)  2026 wger Team
 *
 * wger Workout Manager is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/features/exercises/widgets/add_exercise/add_exercise_text_area.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  Widget makeTestable({required Widget child}) {
    return testApp(Scaffold(body: child));
  }

  testWidgets('inserts markers when no selection', (tester) async {
    await tester.pumpWidget(
      makeTestable(
        child: MarkdownEditor(initialValue: '', onChanged: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    final textFieldFinder = find.byType(TextFormField);
    expect(textFieldFinder, findsOneWidget);

    // Ensure initial is empty and then tap Bold button
    await tester.enterText(textFieldFinder, '');
    await tester.pump();

    final boldButton = find.widgetWithIcon(IconButton, Icons.format_bold);
    expect(boldButton, findsOneWidget);

    await tester.tap(boldButton);
    await tester.pump();

    final tf = tester.widget<TextFormField>(textFieldFinder);
    final controller = tf.controller!;

    expect(controller.text, '****');
    expect(controller.selection.isCollapsed, isTrue);
    expect(controller.selection.baseOffset, 2);
  });

  testWidgets('wraps selected text when selection exists', (tester) async {
    await tester.pumpWidget(
      makeTestable(
        child: MarkdownEditor(initialValue: '', onChanged: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    final textFieldFinder = find.byType(TextFormField);
    expect(textFieldFinder, findsOneWidget);

    // Enter text and set selection
    await tester.enterText(textFieldFinder, 'hello');
    await tester.pump();

    final tf = tester.widget<TextFormField>(textFieldFinder);
    final controller = tf.controller!;

    // select whole text
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    await tester.pump();

    final boldButton = find.widgetWithIcon(IconButton, Icons.format_bold);
    expect(boldButton, findsOneWidget);

    await tester.tap(boldButton);
    await tester.pump();

    expect(controller.text, '**hello**');
    // selection should cover the inner text (shifted by left.length)
    expect(controller.selection.baseOffset, 2);
    expect(controller.selection.extentOffset, 7);
  });

  testWidgets('a new initial value from a rebuild replaces the text without echoing it', (
    tester,
  ) async {
    // As when the wizard is cleared after submitting: the value comes from the
    // state, so reporting it back would write to that state during the build
    final value = ValueNotifier('old text');
    addTearDown(value.dispose);
    final changes = <String>[];
    await tester.pumpWidget(
      makeTestable(
        child: Form(
          child: ValueListenableBuilder<String>(
            valueListenable: value,
            builder: (context, text, _) =>
                MarkdownEditor(initialValue: text, onChanged: changes.add),
          ),
        ),
      ),
    );

    value.value = '';
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, '');
    expect(changes, isEmpty);

    // Typing is still reported
    await tester.enterText(find.byType(TextFormField), 'typed');
    expect(changes.last, 'typed');
  });
}
