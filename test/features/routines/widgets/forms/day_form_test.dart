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
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/error_dialogs.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/widgets/form_submit_button.dart';
import 'package:wger/features/routines/models/day.dart';
import 'package:wger/features/routines/providers/routines_repository.dart';
import 'package:wger/features/routines/widgets/forms/day.dart';

import '../../../../../test_data/routines.dart';
import '../../../../helpers/pump_app.dart';
import '../../helpers/routine_form_test_overrides.dart';
import 'day_form_test.mocks.dart';

@GenerateMocks([RoutinesRepository])
void main() {
  late MockRoutinesRepository mockRoutinesRepository;

  setUp(() {
    mockRoutinesRepository = MockRoutinesRepository();
    when(mockRoutinesRepository.editDayServer(any)).thenAnswer((_) async => {});
    when(
      mockRoutinesRepository.fetchAndSetRoutineFullServer(any),
    ).thenAnswer((_) => Future.value(getTestRoutine()));
  });

  Widget renderWidget({bool isOnline = true}) {
    return testApp(
      Scaffold(
        body: SingleChildScrollView(child: DayFormWidget(day: getTestRoutine().days[0])),
      ),
      overrides: [
        routinesRepositoryProvider.overrideWithValue(mockRoutinesRepository),
        networkStatusProvider.overrideWithValue(isOnline),
        ...routineFormAmbientOverrides(),
      ],
      locale: const Locale('en'),
    );
  }

  group('DayFormWidget test', () {
    testWidgets('Fields are disabled for rest days', (WidgetTester tester) async {
      await tester.pumpWidget(renderWidget());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('field-is-rest-day')));
      await tester.pump();

      final nameField = find.byKey(const Key('field-name'));
      final TextFormField nameTextField = tester.widget(nameField);
      expect(nameTextField.enabled, isFalse);

      final descriptionField = find.byKey(const Key('field-description'));
      final TextFormField descriptionTextField = tester.widget(descriptionField);
      expect(descriptionTextField.enabled, isFalse);

      final switchListTileFinder = find.byKey(const Key('field-need-logs-to-advance'));
      final SwitchListTile switchListTile = tester.widget(switchListTileFinder);
      expect(switchListTile.onChanged, isNull);
    });

    testWidgets('Call server', (WidgetTester tester) async {
      await tester.pumpWidget(renderWidget());
      await tester.pumpAndSettle();

      final nameField = find.byKey(const Key('field-name'));
      await tester.enterText(nameField, '');
      await tester.enterText(nameField, 'Day 1');

      final descriptionField = find.byKey(const Key('field-description'));
      await tester.enterText(descriptionField, '');
      await tester.enterText(descriptionField, 'Day 1 description');

      await tester.tap(find.byKey(const Key('field-day-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('day-type-option-hiit')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pumpAndSettle();

      verify(
        mockRoutinesRepository.editDayServer(
          argThat(
            isA<Day>()
                .having((d) => d.routineId, 'routineId', 1)
                .having((d) => d.id, 'id', 1)
                .having((d) => d.name, 'name', 'Day 1')
                .having((d) => d.description, 'description', 'Day 1 description')
                .having((d) => d.type, 'type', DayType.hiit),
          ),
        ),
      );
    });

    testWidgets('Submit is disabled and editDay is not called when offline', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(renderWidget(isOnline: false));
      await tester.pumpAndSettle();

      final button = tester.widget<FormSubmitButton>(
        find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)),
      );
      expect(button.enabled, isFalse);

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)), warnIfMissed: false);
      await tester.pump();
      verifyNever(mockRoutinesRepository.editDayServer(any));
    });
  });

  group('ReorderableDaysList', () {
    /// The ids [ReorderableDaysList.onDaySelected] was called with.
    late List<int> selected;

    Future<List<Day>> pumpList(WidgetTester tester, {bool isOnline = true}) async {
      selected = [];
      final days = getTestRoutine().days;
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: ReorderableDaysList(
              routineId: 1,
              days: days,
              selectedDayId: null,
              onDaySelected: selected.add,
            ),
          ),
        ),
        overrides: [
          routinesRepositoryProvider.overrideWithValue(mockRoutinesRepository),
          networkStatusProvider.overrideWithValue(isOnline),
          ...routineFormAmbientOverrides(),
        ],
        locale: const Locale('en'),
      );
      return days;
    }

    testWidgets('moving a day renumbers all days and saves each one', (tester) async {
      await pumpList(tester);

      tester.widget<ReorderableListView>(find.byType(ReorderableListView)).onReorderItem!(0, 1);
      await tester.pumpAndSettle();

      final saved = verify(
        mockRoutinesRepository.editDayServer(captureAny),
      ).captured.cast<Day>();
      expect([for (final d in saved) (d.id, d.order)], [(2, 1), (1, 2)]);
      expect(find.byType(FormHttpErrorsWidget), findsNothing);
    });

    testWidgets('a new day goes last, is numbered and gets selected', (tester) async {
      when(mockRoutinesRepository.addDayServer(any)).thenAnswer(
        (inv) async => (inv.positionalArguments.first as Day).copyWith(id: 42),
      );
      await pumpList(tester);

      await tester.tap(find.byKey(const ValueKey('add-day')));
      await tester.pumpAndSettle();

      final added =
          verify(
                mockRoutinesRepository.addDayServer(captureAny),
              ).captured.single
              as Day;
      expect((added.routineId, added.name, added.order), (1, 'New day 3', 3));
      expect(selected, [42]);
    });

    testWidgets('deleting a day asks first, then deletes it on the server', (tester) async {
      when(mockRoutinesRepository.deleteDayServer(any)).thenAnswer((_) async {});
      final days = await pumpList(tester);

      await tester.tap(find.byIcon(Icons.delete).first);
      await tester.pumpAndSettle();
      verifyNever(mockRoutinesRepository.deleteDayServer(any));

      await tester.tap(find.byKey(const ValueKey('delete-button')));
      await tester.pumpAndSettle();

      verify(mockRoutinesRepository.deleteDayServer(1)).called(1);
      expect(days.map((d) => d.id), [2]);
    });

    testWidgets('cancelling the delete keeps the day', (tester) async {
      final days = await pumpList(tester);

      await tester.tap(find.byIcon(Icons.delete).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cancel-button')));
      await tester.pumpAndSettle();

      verifyNever(mockRoutinesRepository.deleteDayServer(any));
      expect(days.map((d) => d.id), [1, 2]);
    });

    testWidgets('offline, days can neither be added, deleted nor moved', (tester) async {
      await pumpList(tester, isOnline: false);

      final add = tester.widget<ListTile>(find.byKey(const ValueKey('add-day')));
      expect(add.enabled, isFalse);
      final deletes = tester.widgetList<IconButton>(
        find.ancestor(of: find.byIcon(Icons.delete), matching: find.byType(IconButton)),
      );
      expect(deletes.map((b) => b.onPressed), everyElement(isNull));
      expect(find.byType(ReorderableDragStartListener), findsNothing);
    });

    testWidgets('shows the server error when saving the new order fails', (tester) async {
      when(
        mockRoutinesRepository.editDayServer(any),
      ).thenThrow(WgerHttpException.fromMap({'order': 'reorder rejected'}));
      final days = getTestRoutine().days;

      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: ReorderableDaysList(
                routineId: 1,
                days: days,
                selectedDayId: null,
                onDaySelected: (_) {},
              ),
            ),
          ),
          overrides: [
            routinesRepositoryProvider.overrideWithValue(mockRoutinesRepository),
            networkStatusProvider.overrideWithValue(true),
            ...routineFormAmbientOverrides(),
          ],
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FormHttpErrorsWidget), findsNothing);

      tester.widget<ReorderableListView>(find.byType(ReorderableListView)).onReorderItem!(0, 1);
      await tester.pumpAndSettle();

      expect(find.byType(FormHttpErrorsWidget), findsOne);
      expect(find.textContaining('reorder rejected'), findsOne);
    });
  });
}
