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
import 'package:wger/core/error_dialogs.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/exercises/widgets/autocompleter.dart';
import 'package:wger/features/routines/models/slot.dart';
import 'package:wger/features/routines/models/slot_entry.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';
import 'package:wger/features/routines/providers/routines_repository.dart';
import 'package:wger/features/routines/widgets/forms/slot.dart';

import '../../../../../test_data/routines.dart';
import '../../../../helpers/pump_app.dart';
import '../../helpers/routine_form_test_overrides.dart';
import 'slot_test.mocks.dart';

@GenerateMocks([RoutinesRepository])
void main() {
  group('computeSlotGroups', () {
    final routine = getTestRoutine();
    final benchPress = routine.days[0].slots[0].entries[0].exerciseObj;
    final sideRaises = routine.days[0].slots[1].entries[0].exerciseObj;

    test('empty list returns empty map', () {
      final groups = computeSlotGroups([], 'en');
      expect(groups, isEmpty);
    });

    test('single slot is not grouped', () {
      final slots = [
        makeSlot(id: 1, order: 1, entries: [makeSlotEntry(slotId: 1, exercise: benchPress)]),
      ];
      final groups = computeSlotGroups(slots, 'en');

      expect(groups[0]!.groupSize, 1);
      expect(groups[0]!.indexInGroup, 0);
      expect(groups[0]!.exerciseName, isNull);
    });

    test('two consecutive same-exercise slots form a group', () {
      final slots = [
        makeSlot(id: 1, order: 1, entries: [makeSlotEntry(slotId: 1, exercise: benchPress)]),
        makeSlot(id: 2, order: 2, entries: [makeSlotEntry(slotId: 2, exercise: benchPress)]),
      ];
      final groups = computeSlotGroups(slots, 'en');

      expect(groups[0]!.groupSize, 2);
      expect(groups[0]!.indexInGroup, 0);
      expect(groups[0]!.exerciseName, benchPress.getTranslation('en').name);

      expect(groups[1]!.groupSize, 2);
      expect(groups[1]!.indexInGroup, 1);
    });

    test('different exercises are not grouped', () {
      final slots = [
        makeSlot(id: 1, order: 1, entries: [makeSlotEntry(slotId: 1, exercise: benchPress)]),
        makeSlot(id: 2, order: 2, entries: [makeSlotEntry(slotId: 2, exercise: sideRaises)]),
      ];
      final groups = computeSlotGroups(slots, 'en');

      expect(groups[0]!.groupSize, 1);
      expect(groups[1]!.groupSize, 1);
    });

    test('only consecutive same-exercise slots are grouped', () {
      // Bench, Bench, Side raises, Bench → group[2], single, single
      final slots = [
        makeSlot(id: 1, order: 1, entries: [makeSlotEntry(slotId: 1, exercise: benchPress)]),
        makeSlot(id: 2, order: 2, entries: [makeSlotEntry(slotId: 2, exercise: benchPress)]),
        makeSlot(id: 3, order: 3, entries: [makeSlotEntry(slotId: 3, exercise: sideRaises)]),
        makeSlot(id: 4, order: 4, entries: [makeSlotEntry(slotId: 4, exercise: benchPress)]),
      ];
      final groups = computeSlotGroups(slots, 'en');

      expect(groups[0]!.groupSize, 2);
      expect(groups[1]!.groupSize, 2);
      expect(groups[2]!.groupSize, 1);
      expect(groups[3]!.groupSize, 1);
    });

    test('superset slots (multiple entries) are never grouped', () {
      final supersetSlot = makeSlot(
        id: 1,
        entries: [
          makeSlotEntry(slotId: 1, exercise: benchPress),
          makeSlotEntry(slotId: 1, exercise: sideRaises),
        ],
      );

      final slots = [
        supersetSlot,
        makeSlot(id: 2, order: 2, entries: [makeSlotEntry(slotId: 2, exercise: benchPress)]),
      ];
      final groups = computeSlotGroups(slots, 'en');

      expect(groups[0]!.groupSize, 1);
      expect(groups[1]!.groupSize, 1);
    });
  });

  group('ReorderableSlotList', () {
    late MockRoutinesRepository mockRepo;
    final routine = getTestRoutine();
    final day = routine.days[0]; // has 2 slots: bench press + side raises

    setUp(() {
      mockRepo = MockRoutinesRepository();
      when(mockRepo.deleteSlotServer(any)).thenAnswer((_) async {});
      when(mockRepo.editSlotServer(any)).thenAnswer((_) async {});
      when(
        mockRepo.addSlotServer(any),
      ).thenAnswer((_) async => Slot.withData(id: 99, day: day.id, order: 3));
      when(
        mockRepo.addSlotEntryServer(any),
      ).thenAnswer((_) async => day.slots[0].entries[0]);
      when(mockRepo.fetchAndSetRoutineFullServer(any)).thenAnswer((_) async => routine);
    });

    Widget buildWidget(List<Slot> slots, {bool isOnline = true}) {
      final container = ProviderContainer.test(
        overrides: [
          routinesRepositoryProvider.overrideWithValue(mockRepo),
          networkStatusProvider.overrideWithValue(isOnline),
          ...routineFormAmbientOverrides(),
        ],
      );
      container.read(routinesRiverpodProvider.notifier).state = AsyncData(
        RoutinesState(
          routines: [routine],
        ),
      );

      return testApp(
        Scaffold(
          body: SingleChildScrollView(
            child: ReorderableSlotList(slots, day),
          ),
        ),
        container: container,
        locale: const Locale('en'),
      );
    }

    testWidgets('renders "Superset N" for superset slots', (tester) async {
      final supersetSlot = Slot.withData(id: 10, day: day.id, order: 1);
      supersetSlot.entries.add(day.slots[0].entries[0]);
      supersetSlot.addExerciseBase(day.slots[0].entries[0].exerciseObj);
      final entry2 = SlotEntry(
        slotId: 10,
        type: SlotEntryType.normal,
        order: 2,
        exerciseId: day.slots[1].entries[0].exerciseId,
        repetitionUnitId: 1,
        repetitionRounding: 1,
        weightUnitId: 1,
        weightRounding: 1,
        exercise: day.slots[1].entries[0].exerciseObj,
      );
      supersetSlot.entries.add(entry2);
      supersetSlot.addExerciseBase(day.slots[1].entries[0].exerciseObj);

      await tester.pumpWidget(buildWidget([supersetSlot]));
      await tester.pumpAndSettle();

      expect(find.text('Superset 1'), findsOne);
      expect(find.text('Exercise 1'), findsNothing);
    });

    testWidgets('renders "Exercise N" for normal slots', (tester) async {
      await tester.pumpWidget(buildWidget(day.slots));
      await tester.pumpAndSettle();

      expect(find.text('Exercise 1'), findsOne);
      expect(find.text('Exercise 2'), findsOne);
    });

    testWidgets('renders "Set N" instead of "Exercise N" for grouped slots', (tester) async {
      // Two bench press slots in a row → should be grouped
      final benchEntry1 = day.slots[0].entries[0];
      final slot1 = Slot.withData(id: 1, day: day.id, order: 1);
      slot1.entries.add(benchEntry1);
      final slot2 = Slot.withData(id: 2, day: day.id, order: 2);
      slot2.entries.add(benchEntry1);

      await tester.pumpWidget(buildWidget([slot1, slot2]));
      await tester.pumpAndSettle();

      expect(find.text('Set 1'), findsOne);
      expect(find.text('Set 2'), findsOne);
      expect(find.text('Exercise 1'), findsNothing);
    });

    testWidgets('shows exercise name as subtitle for first slot in a group', (tester) async {
      final benchEntry = day.slots[0].entries[0];
      final slot1 = Slot.withData(id: 1, day: day.id, order: 1);
      slot1.entries.add(benchEntry);
      final slot2 = Slot.withData(id: 2, day: day.id, order: 2);
      slot2.entries.add(benchEntry);

      await tester.pumpWidget(buildWidget([slot1, slot2]));
      await tester.pumpAndSettle();

      // Exercise name should appear once (as group subtitle for Set 1)
      expect(find.text(benchEntry.exerciseObj.getTranslation('en').name), findsOne);
    });

    testWidgets('exercise name is only shown for the first slot of a group', (tester) async {
      final benchEntry = day.slots[0].entries[0];
      final exerciseName = benchEntry.exerciseObj.getTranslation('en').name;
      final slot1 = Slot.withData(id: 1, day: day.id, order: 1);
      slot1.entries.add(benchEntry);
      final slot2 = Slot.withData(id: 2, day: day.id, order: 2);
      slot2.entries.add(benchEntry);
      final slot3 = Slot.withData(id: 3, day: day.id, order: 3);
      slot3.entries.add(benchEntry);

      await tester.pumpWidget(buildWidget([slot1, slot2, slot3]));
      await tester.pumpAndSettle();

      // Name appears exactly once (subtitle of Set 1), not on Set 2 or Set 3
      expect(find.text(exerciseName), findsOne);
    });

    testWidgets('"Add Set" is blocked when offline', (tester) async {
      // Adding a set goes through REST (addSlot + addSlotEntry), so the button
      // has to be inert offline instead of firing calls that cannot succeed.
      await tester.pumpWidget(buildWidget([day.slots[0]], isOnline: false));
      await tester.pumpAndSettle();

      final addSet = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.content_copy).first,
      );
      expect(addSet.onPressed, isNull);
      verifyNever(mockRepo.addSlotServer(any));
    });

    testWidgets('shows "Add Set" button for single-entry slot', (tester) async {
      await tester.pumpWidget(buildWidget([day.slots[0]]));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.content_copy), findsOne);
    });

    testWidgets('does not show "Add Set" button for superset slot', (tester) async {
      final supersetSlot = Slot.withData(id: 10, day: day.id, order: 1);
      supersetSlot.entries.add(day.slots[0].entries[0]);
      // Add a second entry to make it a superset
      final entry2 = SlotEntry(
        slotId: 10,
        type: SlotEntryType.normal,
        order: 2,
        exerciseId: day.slots[1].entries[0].exerciseId,
        repetitionUnitId: 1,
        repetitionRounding: 1,
        weightUnitId: 1,
        weightRounding: 1,
        exercise: day.slots[1].entries[0].exerciseObj,
      );
      supersetSlot.entries.add(entry2);

      await tester.pumpWidget(buildWidget([supersetSlot]));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.content_copy), findsNothing);
    });

    testWidgets('tapping "Add Set" calls addSlot and addSlotEntry', (tester) async {
      final slot = day.slots[0];
      await tester.pumpWidget(buildWidget([slot]));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.content_copy));
      await tester.pump();

      verify(
        mockRepo.addSlotServer(
          argThat(
            isA<Slot>().having((s) => s.day, 'day', day.id).having((s) => s.order, 'order', 2),
          ),
        ),
      ).called(1);

      verify(
        mockRepo.addSlotEntryServer(
          argThat(
            isA<SlotEntry>().having(
              (e) => e.exerciseId,
              'exerciseId',
              slot.entries[0].exerciseId,
            ),
          ),
        ),
      ).called(1);
    });

    testWidgets('tapping "Add Set" calls editSlots to shift subsequent slots', (tester) async {
      final benchEntry = day.slots[0].entries[0];
      final slot1 = Slot.withData(id: 1, day: day.id, order: 1);
      slot1.entries.add(benchEntry);
      final slot2 = Slot.withData(id: 2, day: day.id, order: 2);
      slot2.entries.add(day.slots[1].entries[0]); // different exercise, comes after

      await tester.pumpWidget(buildWidget([slot1, slot2]));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.content_copy).first);
      await tester.pump();

      // slot2 must be shifted to order 3 to make room for the new slot at order 2
      verify(
        mockRepo.editSlotServer(
          argThat(isA<Slot>().having((s) => s.order, 'order', 3)),
        ),
      ).called(1);
    });

    testWidgets('shows the server error when saving the new order fails', (tester) async {
      when(
        mockRepo.editSlotServer(any),
      ).thenThrow(WgerHttpException.fromMap({'order': 'reorder rejected'}));
      final slot1 = Slot.withData(id: 1, day: day.id, order: 1);
      slot1.entries.add(day.slots[0].entries[0]);
      final slot2 = Slot.withData(id: 2, day: day.id, order: 2);
      slot2.entries.add(day.slots[1].entries[0]);

      await tester.pumpWidget(buildWidget([slot1, slot2]));
      await tester.pumpAndSettle();
      expect(find.byType(FormHttpErrorsWidget), findsNothing);

      tester.widget<ReorderableListView>(find.byType(ReorderableListView)).onReorderItem!(0, 1);
      await tester.pumpAndSettle();

      expect(find.byType(FormHttpErrorsWidget), findsOne);
      expect(find.textContaining('reorder rejected'), findsOne);
    });

    testWidgets('"Add Set" button only appears on the last slot of a group', (tester) async {
      final benchEntry = day.slots[0].entries[0];
      final slot1 = Slot.withData(id: 1, day: day.id, order: 1);
      slot1.entries.add(benchEntry);
      final slot2 = Slot.withData(id: 2, day: day.id, order: 2);
      slot2.entries.add(benchEntry);
      final slot3 = Slot.withData(id: 3, day: day.id, order: 3);
      slot3.entries.add(benchEntry);

      await tester.pumpWidget(buildWidget([slot1, slot2, slot3]));
      await tester.pumpAndSettle();

      // Only one copy button for the whole group (on the last slot)
      expect(find.byIcon(Icons.content_copy), findsOne);
    });

    /// Two single-exercise slots, bench press and side raises.
    List<Slot> twoSlots() {
      final slot1 = Slot.withData(id: 1, day: day.id, order: 1);
      slot1.entries.add(day.slots[0].entries[0]);
      final slot2 = Slot.withData(id: 2, day: day.id, order: 2);
      slot2.entries.add(day.slots[1].entries[0]);
      return [slot1, slot2];
    }

    testWidgets('moving a slot renumbers all slots and saves each one', (tester) async {
      await tester.pumpWidget(buildWidget(twoSlots()));
      await tester.pumpAndSettle();

      tester.widget<ReorderableListView>(find.byType(ReorderableListView)).onReorderItem!(0, 1);
      await tester.pumpAndSettle();

      final saved = verify(mockRepo.editSlotServer(captureAny)).captured.cast<Slot>();
      expect([for (final s in saved) (s.id, s.order)], [(2, 1), (1, 2)]);
      expect(find.byType(FormHttpErrorsWidget), findsNothing);
    });

    testWidgets('deleting a slot deletes it on the server', (tester) async {
      await tester.pumpWidget(buildWidget(twoSlots()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete).at(1));
      await tester.pumpAndSettle();

      verify(mockRepo.deleteSlotServer(2)).called(1);
    });

    testWidgets('a new exercise slot goes last on this day', (tester) async {
      await tester.pumpWidget(buildWidget(twoSlots()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();

      final added = verify(mockRepo.addSlotServer(captureAny)).captured.single as Slot;
      expect((added.day, added.order), (day.id, 3));
    });

    testWidgets('editing a slot opens its details and locks the order', (tester) async {
      await tester.pumpWidget(buildWidget(twoSlots()));
      await tester.pumpAndSettle();
      expect(find.byType(SlotDetailWidget), findsNothing);

      await tester.tap(find.byIcon(Icons.edit).first);
      await tester.pumpAndSettle();

      expect(find.byType(SlotDetailWidget), findsOne);
      // No dragging while a slot is open
      expect(find.byType(ReorderableDragStartListener), findsNothing);

      await tester.tap(find.byIcon(Icons.edit_off));
      await tester.pumpAndSettle();

      expect(find.byType(SlotDetailWidget), findsNothing);
      expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));
    });

    testWidgets('offline, slots can neither be added, deleted nor moved', (tester) async {
      await tester.pumpWidget(buildWidget(twoSlots(), isOnline: false));
      await tester.pumpAndSettle();

      final add = tester.widget<ListTile>(
        find.ancestor(of: find.text('Add exercise'), matching: find.byType(ListTile)),
      );
      expect(add.enabled, isFalse);
      final deletes = tester.widgetList<IconButton>(
        find.ancestor(of: find.byIcon(Icons.delete), matching: find.byType(IconButton)),
      );
      expect(deletes.map((b) => b.onPressed), everyElement(isNull));
      expect(find.byType(ReorderableDragStartListener), findsNothing);
    });

    group('superset', () {
      // The exercise search remembers its language filter
      setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

      /// Opens the first slot and the exercise search for a superset.
      Future<void> openSupersetSearch(WidgetTester tester) async {
        await tester.pumpWidget(buildWidget(twoSlots()));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.edit).first);
        await tester.pumpAndSettle();
        expect(find.byType(ExerciseAutocompleter), findsNothing);
        await tester.tap(find.text('Add superset'));
        await tester.pumpAndSettle();
      }

      testWidgets('a picked exercise is added to the open slot', (tester) async {
        await openSupersetSearch(tester);

        tester
            .widget<ExerciseAutocompleter>(find.byType(ExerciseAutocompleter))
            .onExerciseSelected(day.slots[1].entries[0].exerciseObj);
        await tester.pumpAndSettle();

        final added = verify(mockRepo.addSlotEntryServer(captureAny)).captured.single as SlotEntry;
        expect((added.slotId, added.order), (1, 2));
        expect(added.exerciseId, day.slots[1].entries[0].exerciseId);
        // The search closes again
        expect(find.byType(ExerciseAutocompleter), findsNothing);
      });

      testWidgets('a rejected exercise shows the server error', (tester) async {
        when(
          mockRepo.addSlotEntryServer(any),
        ).thenThrow(WgerHttpException.fromMap({'exercise': 'not allowed'}));
        await openSupersetSearch(tester);

        tester
            .widget<ExerciseAutocompleter>(find.byType(ExerciseAutocompleter))
            .onExerciseSelected(day.slots[1].entries[0].exerciseObj);
        await tester.pumpAndSettle();

        expect(find.textContaining('not allowed'), findsOne);
      });
    });
  });
}
