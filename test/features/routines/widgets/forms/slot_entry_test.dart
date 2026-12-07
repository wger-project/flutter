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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/error_dialogs.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/exercises/widgets/autocompleter.dart';
import 'package:wger/features/routines/models/base_config.dart';
import 'package:wger/features/routines/models/slot_entry.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';
import 'package:wger/features/routines/providers/routines_repository.dart';
import 'package:wger/features/routines/widgets/forms/repetitions.dart';
import 'package:wger/features/routines/widgets/forms/rir.dart';
import 'package:wger/features/routines/widgets/forms/slot_entry.dart';
import 'package:wger/features/routines/widgets/forms/weight.dart';

import '../../../../../test_data/routines.dart';
import '../../../../helpers/fake_connectivity.dart';
import '../../../../helpers/pump_app.dart';
import '../../helpers/routine_form_test_overrides.dart';
import './slot_entry_test.mocks.dart';

@GenerateMocks([RoutinesRepository])
void main() {
  // The widget tree reaches networkStatusProvider; without the fake the
  // deferred init probe does a real DNS lookup with a pending timer.
  installFakeConnectivity();

  late MockRoutinesRepository mockRoutinesRepository;
  late SlotEntry slotEntry;

  setUp(() {
    slotEntry = getTestRoutine().days[0].slots[0].entries[0];

    mockRoutinesRepository = MockRoutinesRepository();
    when(
      mockRoutinesRepository.fetchAndSetRoutineFullServer(any),
    ).thenAnswer((_) => Future.value(getTestRoutine()));
  });

  Widget renderWidget({simpleMode = true, locale = 'en', SlotEntry? entry, bool? isOnline}) {
    final key = GlobalKey<NavigatorState>();

    return testApp(
      Scaffold(body: SlotEntryForm(entry ?? slotEntry, 1, simpleMode: simpleMode)),
      overrides: [
        routineWeightUnitProvider.overrideWithValue(
          const AsyncValue.data(testWeightUnits),
        ),
        routineRepetitionUnitProvider.overrideWithValue(
          const AsyncValue.data(testRepetitionUnits),
        ),
        routinesRepositoryProvider.overrideWithValue(mockRoutinesRepository),
        ...exerciseAndSessionRepoOverrides(),
        if (isOnline != null) networkStatusProvider.overrideWithValue(isOnline),
      ],
      locale: Locale(locale),
      navigatorKey: key,
    );
  }

  testWidgets('Checks correct widgets are rendered in simple mode', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget());
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.byType(Slider), findsOne);
    expect(find.byType(DropdownButtonFormField), findsNothing);
    expect(find.byType(WeightUnitInputWidget), findsNothing);
    expect(find.byType(RepetitionUnitInputWidget), findsNothing);
    expect(find.byType(RiRInputWidget), findsNothing);
  });

  testWidgets('Checks correct widgets are rendered in expanded mode', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget(simpleMode: false));
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(6));
    expect(find.byType(Slider), findsNWidgets(2));
    expect(find.byType(DropdownButtonFormField), findsNothing);
    expect(find.byType(WeightUnitInputWidget), findsOne);
    expect(find.byType(RepetitionUnitInputWidget), findsOne);
    expect(find.byType(RiRInputWidget), findsOne);
  });

  testWidgets('Correctly updates the values on the server', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget(simpleMode: false));
    await tester.pumpAndSettle();

    // Set weight (not 100, the fixture already prefills that)
    final weightField = find.byKey(const ValueKey('field-weight'));
    await tester.enterText(weightField, '105');

    final maxWeightField = find.byKey(const ValueKey('field-max-weight'));
    await tester.enterText(maxWeightField, '110');

    // Set repetitions
    final repetitionsField = find.byKey(const ValueKey('field-repetitions'));
    await tester.enterText(repetitionsField, '10');
    final maxRepetitionsField = find.byKey(const ValueKey('field-max-repetitions'));
    await tester.enterText(maxRepetitionsField, '12');

    // Set rest time
    final restField = find.byKey(const ValueKey('field-rest'));
    await tester.enterText(restField, '90');
    final maxRestField = find.byKey(const ValueKey('field-max-rest'));
    await tester.enterText(maxRestField, '100');

    // Set type
    await tester.tap(find.byKey(const ValueKey('field-slot-entry-type')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('slot-entry-type-option-myo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('slot-entry-type-option-myo')), warnIfMissed: false);
    await tester.pumpAndSettle();

    // Set the units (select by name, the item keys collide between the dropdowns)
    await tester.tap(find.byType(WeightUnitInputWidget));
    await tester.pumpAndSettle();
    await tester.tap(find.text(testWeightUnit2.name).last, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(RepetitionUnitInputWidget));
    await tester.pumpAndSettle();
    await tester.tap(find.text(testRepetitionUnit2.name).last, warnIfMissed: false);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    verify(
      mockRoutinesRepository.editSlotEntryServer(
        argThat(
          isA<SlotEntry>()
              .having((d) => d.id, 'id', 1)
              .having((d) => d.slotId, 'slotId', 1)
              .having((d) => d.order, 'order', 1)
              .having((d) => d.type, 'type', SlotEntryType.myo)
              .having((d) => d.weightUnitId, 'weightUnitId', testWeightUnit2.id)
              .having((d) => d.repetitionUnitId, 'repetitionUnitId', testRepetitionUnit2.id),
        ),
      ),
    );

    final verification = verify(
      mockRoutinesRepository.handleConfigServer(captureAny, captureAny, captureAny),
    );
    final capturedArgs = verification.captured; // List with 8*3 arguments (3 per call)

    expect(capturedArgs[(0 * 3) + 1], 4);
    expect(capturedArgs[(0 * 3) + 2], ConfigType.sets);

    expect(capturedArgs[(1 * 3) + 1], 105);
    expect(capturedArgs[(1 * 3) + 2], ConfigType.weight);
    expect(capturedArgs[(2 * 3) + 1], 110);
    expect(capturedArgs[(2 * 3) + 2], ConfigType.maxWeight);

    expect(capturedArgs[(3 * 3) + 1], 10);
    expect(capturedArgs[(3 * 3) + 2], ConfigType.repetitions);
    expect(capturedArgs[(4 * 3) + 1], 12);
    expect(capturedArgs[(4 * 3) + 2], ConfigType.maxRepetitions);

    expect(capturedArgs[(5 * 3) + 1], 90);
    expect(capturedArgs[(5 * 3) + 2], ConfigType.rest);
    expect(capturedArgs[(6 * 3) + 1], 100);
    expect(capturedArgs[(6 * 3) + 2], ConfigType.maxRest);
  });

  testWidgets('rejects a weight value above the backend cap', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget(simpleMode: false));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('field-weight')),
      '${BaseConfig.MAX_VALUE + 1}',
    );

    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    // Validation blocks the save, so nothing reaches the repository.
    verifyNever(mockRoutinesRepository.handleConfigServer(any, any, any));
    verifyNever(mockRoutinesRepository.editSlotEntryServer(any));
  });

  testWidgets('rejects a rest value above the backend cap', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget(simpleMode: false));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('field-rest')),
      '${BaseConfig.MAX_REST + 1}',
    );

    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    verifyNever(mockRoutinesRepository.handleConfigServer(any, any, any));
    verifyNever(mockRoutinesRepository.editSlotEntryServer(any));
  });

  testWidgets('Fractional weight survives a no-op save in a comma-decimal locale', (
    WidgetTester tester,
  ) async {
    final entry = getTestRoutine().days[0].slots[0].entries[0];
    entry.weightConfigs.first.value = 2.5;

    await tester.pumpWidget(renderWidget(simpleMode: false, locale: 'de', entry: entry));
    await tester.pumpAndSettle();

    // The field shows the locale-formatted value, not the invariant "2.5"
    expect(find.text('2,5'), findsOneWidget);

    // Save without touching anything
    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final capturedArgs = verify(
      mockRoutinesRepository.handleConfigServer(captureAny, captureAny, captureAny),
    ).captured;

    expect(capturedArgs[(1 * 3) + 2], ConfigType.weight);
    expect(capturedArgs[(1 * 3) + 1], 2.5);
  });

  testWidgets('Rest time survives a no-op save in a locale with its own digits', (
    WidgetTester tester,
  ) async {
    final entry = getTestRoutine().days[0].slots[0].entries[0];
    entry.restTimeConfigs = [BaseConfig.firstIteration(90, 1)];

    await tester.pumpWidget(renderWidget(simpleMode: false, locale: 'fa', entry: entry));
    await tester.pumpAndSettle();

    expect(find.text('۹۰'), findsOneWidget);

    // Save without touching anything
    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final capturedArgs = verify(
      mockRoutinesRepository.handleConfigServer(captureAny, captureAny, captureAny),
    ).captured;

    expect(capturedArgs[(5 * 3) + 2], ConfigType.rest);
    expect(capturedArgs[(5 * 3) + 1], 90);
  });

  testWidgets('reads a rest time typed in Latin digits in a locale with its own', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(renderWidget(simpleMode: false, locale: 'fa'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('field-rest')), '120');
    expect(find.text('۱۲۰'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final capturedArgs = verify(
      mockRoutinesRepository.handleConfigServer(captureAny, captureAny, captureAny),
    ).captured;

    expect(capturedArgs[(5 * 3) + 2], ConfigType.rest);
    expect(capturedArgs[(5 * 3) + 1], 120);
  });

  testWidgets('Fractional RiR survives a no-op save', (WidgetTester tester) async {
    final entry = getTestRoutine().days[0].slots[0].entries[0];
    entry.rirConfigs = [BaseConfig.firstIteration(2.5, 1)];

    await tester.pumpWidget(renderWidget(simpleMode: false, entry: entry));
    await tester.pumpAndSettle();

    // Save without touching anything
    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final capturedArgs = verify(
      mockRoutinesRepository.handleConfigServer(captureAny, captureAny, captureAny),
    ).captured;

    expect(capturedArgs[(7 * 3) + 2], ConfigType.rir);
    expect(capturedArgs[(7 * 3) + 1], 2.5);
  });

  /// The value each config type was saved with, from the last save.
  Map<ConfigType, num?> savedConfigs() {
    final captured = verify(
      mockRoutinesRepository.handleConfigServer(any, captureAny, captureAny),
    ).captured;
    return {for (var i = 0; i < captured.length; i += 2) captured[i + 1]: captured[i]};
  }

  testWidgets('a no-op save keeps every value the entry already had', (tester) async {
    final entry = getTestRoutine().days[0].slots[0].entries[0];
    entry.maxWeightConfigs = [BaseConfig.firstIteration(110, 1)];
    entry.maxRepetitionsConfigs = [BaseConfig.firstIteration(12, 1)];
    entry.restTimeConfigs = [BaseConfig.firstIteration(90, 1)];
    entry.maxRestTimeConfigs = [BaseConfig.firstIteration(120, 1)];

    await tester.pumpWidget(renderWidget(simpleMode: false, entry: entry));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final saved = savedConfigs();
    expect(saved[ConfigType.weight], 100);
    expect(saved[ConfigType.maxWeight], 110);
    expect(saved[ConfigType.repetitions], 3);
    expect(saved[ConfigType.maxRepetitions], 12);
    expect(saved[ConfigType.rest], 90);
    expect(saved[ConfigType.maxRest], 120);
  });

  testWidgets('clearing a field removes its value', (tester) async {
    final entry = getTestRoutine().days[0].slots[0].entries[0];
    entry.maxWeightConfigs = [BaseConfig.firstIteration(110, 1)];
    entry.maxRestTimeConfigs = [BaseConfig.firstIteration(120, 1)];

    await tester.pumpWidget(renderWidget(simpleMode: false, entry: entry));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('field-max-weight')), '');
    await tester.enterText(find.byKey(const ValueKey('field-max-rest')), '');
    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final saved = savedConfigs();
    expect(saved.containsKey(ConfigType.maxWeight), isTrue);
    expect(saved[ConfigType.maxWeight], isNull);
    expect(saved[ConfigType.maxRest], isNull);
  });

  testWidgets('the sets slider decides the number of sets', (tester) async {
    await tester.pumpWidget(renderWidget());
    await tester.pumpAndSettle();

    tester.widget<Slider>(find.byType(Slider)).onChanged!(7);
    await tester.pump();
    expect(find.text('Sets: 7'), findsOne);

    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    expect(savedConfigs()[ConfigType.sets], 7);
  });

  group('delete', () {
    testWidgets('deletes the entry on the server', (tester) async {
      when(mockRoutinesRepository.deleteSlotEntryServer(any)).thenAnswer((_) async {});
      await tester.pumpWidget(renderWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();

      verify(mockRoutinesRepository.deleteSlotEntryServer(slotEntry.id)).called(1);
    });

    testWidgets('a rejected delete shows the server error and can be retried', (tester) async {
      when(
        mockRoutinesRepository.deleteSlotEntryServer(any),
      ).thenThrow(WgerHttpException.fromMap({'detail': 'still in use'}));
      await tester.pumpWidget(renderWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();

      expect(find.byType(FormHttpErrorsWidget), findsOne);
      expect(find.textContaining('still in use'), findsOne);
      final delete = tester.widget<IconButton>(
        find.ancestor(of: find.byIcon(Icons.delete), matching: find.byType(IconButton)),
      );
      expect(delete.onPressed, isNotNull);
    });

    testWidgets('is disabled while offline', (tester) async {
      await tester.pumpWidget(renderWidget(isOnline: false));
      await tester.pumpAndSettle();

      final delete = tester.widget<IconButton>(
        find.ancestor(of: find.byIcon(Icons.delete), matching: find.byType(IconButton)),
      );
      expect(delete.onPressed, isNull);
    });
  });

  testWidgets('another exercise can be picked for the entry', (tester) async {
    // The exercise search remembers its language filter
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final other = getTestRoutine().days[1].slots[0].entries[0].exerciseObj;
    await tester.pumpWidget(renderWidget());
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseAutocompleter), findsNothing);

    await tester.tap(find.byIcon(Icons.edit));
    await tester.pumpAndSettle();
    tester
        .widget<ExerciseAutocompleter>(find.byType(ExerciseAutocompleter))
        .onExerciseSelected(
          other,
        );
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseAutocompleter), findsNothing);

    await tester.tap(find.byKey(const ValueKey(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final saved =
        verify(
              mockRoutinesRepository.editSlotEntryServer(captureAny),
            ).captured.single
            as SlotEntry;
    expect(saved.exerciseId, other.id);
  });
}
