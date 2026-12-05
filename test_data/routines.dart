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

import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/routines/models/base_config.dart';
import 'package:wger/features/routines/models/day.dart';
import 'package:wger/features/routines/models/day_data.dart';
import 'package:wger/features/routines/models/log.dart';
import 'package:wger/features/routines/models/repetition_unit.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/models/session.dart';
import 'package:wger/features/routines/models/set_config_data.dart';
import 'package:wger/features/routines/models/slot.dart';
import 'package:wger/features/routines/models/slot_data.dart';
import 'package:wger/features/routines/models/slot_entry.dart';
import 'package:wger/features/routines/models/weight_unit.dart';

import './exercises.dart';

const testWeightUnit1 = WeightUnit(id: 1, name: 'kg');
const testWeightUnit2 = WeightUnit(id: 2, name: 'metric tonnes');
const testWeightUnits = [testWeightUnit1, testWeightUnit2];

const RepetitionUnit testRepetitionUnit1 = RepetitionUnit(id: 1, name: 'Repetitions');
const RepetitionUnit testRepetitionUnit2 = RepetitionUnit(id: 2, name: 'Hours');
const testRepetitionUnits = [testRepetitionUnit1, testRepetitionUnit2];

// Builders for the routine models. Every parameter has a default, so a test
// names only the values it is about. Structural variants (a superset, a rest
// day, an extra slot) are built with these in the test itself instead of
// mutating what getTestRoutine() returns.

SetConfigData makeSetConfig({
  required Exercise exercise,
  int slotEntryId = 1,
  SlotEntryType type = SlotEntryType.normal,
  num? nrOfSets = 1,
  num? repetitions = 10,
  num? weight = 50,
  num? rir,
  num? rpe,
  num? restTime,
  String textRepr = '',
  WeightUnit weightUnit = testWeightUnit1,
  RepetitionUnit repetitionsUnit = testRepetitionUnit1,
}) {
  return SetConfigData(
    exerciseId: exercise.id,
    exercise: exercise,
    slotEntryId: slotEntryId,
    type: type,
    nrOfSets: nrOfSets,
    repetitions: repetitions,
    repetitionsUnit: repetitionsUnit,
    weight: weight,
    weightUnit: weightUnit,
    restTime: restTime,
    rir: rir,
    rpe: rpe,
    textRepr: textRepr,
  );
}

/// A slot of a [DayData]; the exercise ids follow from [setConfigs].
SlotData makeSlotData({
  required List<SetConfigData> setConfigs,
  String comment = '',
  bool isSuperset = false,
}) {
  return SlotData(
    comment: comment,
    isSuperset: isSuperset,
    exerciseIds: setConfigs.map((config) => config.exerciseId).toSet().toList(),
    setConfigs: setConfigs,
  );
}

/// A slot entry whose sets, repetitions and weight are set for the first
/// iteration; pass [weightConfigs] for a progression.
SlotEntry makeSlotEntry({
  required Exercise exercise,
  int? id,
  int slotId = 1,
  int order = 1,
  SlotEntryType type = SlotEntryType.normal,
  num nrOfSets = 3,
  num repetitions = 10,
  num weight = 50,
  List<BaseConfig>? weightConfigs,
  num repetitionRounding = 1,
  num weightRounding = 1.25,
  String comment = '',
}) {
  final configId = id ?? 1;
  return SlotEntry(
    id: id,
    slotId: slotId,
    type: type,
    order: order,
    exerciseId: exercise.id,
    repetitionUnitId: testRepetitionUnit1.id,
    repetitionRounding: repetitionRounding,
    weightUnitId: testWeightUnit1.id,
    weightRounding: weightRounding,
    comment: comment,
    repetitionUnit: testRepetitionUnit1,
    weightUnit: testWeightUnit1,
    exercise: exercise,
    nrOfSetsConfigs: [BaseConfig.firstIteration(nrOfSets, configId)],
    repetitionsConfigs: [BaseConfig.firstIteration(repetitions, configId)],
    weightConfigs: weightConfigs ?? [BaseConfig.firstIteration(weight, configId)],
  );
}

/// A slot holding [entries], with their exercises attached.
Slot makeSlot({
  required List<SlotEntry> entries,
  int? id,
  int day = 1,
  int order = 1,
  String comment = '',
}) {
  return Slot.withData(
    id: id,
    day: day,
    order: order,
    comment: comment,
    exercises: entries.map((entry) => entry.exerciseObj).toList(),
    entries: entries,
  );
}

Log makeLog({
  String? id,
  Exercise? exercise,
  int exerciseId = 1,
  int? routineId = 100,
  String? sessionId,
  int? slotEntryId,
  int? iteration,
  num? repetitions = 10,
  int repetitionsUnitId = 1,
  num? weight = 50,
  int weightUnitId = 1,
  num? rir,
  DateTime? date,
}) {
  final log = Log(
    id: id,
    exerciseId: exercise?.id ?? exerciseId,
    routineId: routineId,
    sessionId: sessionId,
    slotEntryId: slotEntryId,
    iteration: iteration,
    repetitions: repetitions,
    repetitionsUnitId: repetitionsUnitId,
    weight: weight,
    weightUnitId: weightUnitId,
    rir: rir,
    date: date ?? DateTime.utc(2026, 4, 15, 10, 30),
  );
  if (exercise != null) {
    log.exercise = exercise;
    // Attach the unit objects only where they match the ids asked for
    if (weightUnitId == testWeightUnit1.id) {
      log.weightUnit = testWeightUnit1;
    }
    if (repetitionsUnitId == testRepetitionUnit1.id) {
      log.repetitionUnit = testRepetitionUnit1;
    }
  }
  return log;
}

Routine getTestRoutine({List<Exercise>? exercises}) {
  final testExercises = exercises ?? getTestExercises();
  final benchPress = testExercises[0];
  final crunches = testExercises[1];
  final squats = testExercises[4];
  final sideRaises = testExercises[5];

  final log1 = makeLog(
    id: '1',
    exercise: benchPress,
    routineId: 1,
    sessionId: '1',
    iteration: 2,
    slotEntryId: 1,
    weight: 10,
    rir: 1.5,
    date: DateTime(2021, 5, 1),
    repetitions: 10,
  );
  final log2 = makeLog(
    id: '2',
    exercise: benchPress,
    routineId: 1,
    sessionId: '1',
    iteration: 4,
    slotEntryId: 1,
    weight: 10,
    rir: 2,
    date: DateTime(2021, 5, 1),
    repetitions: 12,
  );
  final log3 = makeLog(
    id: '3',
    exercise: crunches,
    routineId: 1,
    sessionId: '2',
    iteration: 5,
    weight: 50,
    date: DateTime(2021, 5, 2),
    repetitions: 8,
  );

  final session1 = WorkoutSession(
    id: '1',
    routineId: 1,
    impression: WorkoutImpression.good,
    notes: 'This is a note',
    datetimeStart: DateTime(2021, 5, 1, 10, 0),
    datetimeEnd: DateTime(2021, 5, 1, 12, 34),
    logs: [log1, log2],
  );

  final session2 = WorkoutSession(
    id: '2',
    routineId: 1,
    impression: WorkoutImpression.bad,
    notes: 'This is a note',
    datetimeStart: DateTime(2021, 5, 2, 6, 12),
    datetimeEnd: DateTime(2021, 5, 2, 8, 1),
    logs: [log3],
  );

  final slotBenchPress = makeSlot(
    id: 1,
    comment: 'Make sure to warm up',
    entries: [
      makeSlotEntry(
        id: 1,
        exercise: benchPress,
        slotId: 1,
        nrOfSets: 4,
        repetitions: 3,
        weightConfigs: [
          BaseConfig.firstIteration(100, 1),
          BaseConfig(
            id: 1,
            slotEntryId: 1,
            iteration: 2,
            value: 5,
            operation: '+',
            step: 'abs',
            requirements: null,
            repeat: true,
          ),
        ],
        comment: 'ddd',
      ),
    ],
  );

  final slotSquat = makeSlot(
    id: 2,
    entries: [
      makeSlotEntry(
        id: 2,
        exercise: squats,
        slotId: 2,
        nrOfSets: 3,
        repetitions: 5,
        weight: 80,
        repetitionRounding: 0.25,
        weightRounding: 0.25,
        comment: 'ddd',
      ),
    ],
  );

  final slotSideRaises = makeSlot(
    id: 3,
    order: 2,
    entries: [
      makeSlotEntry(
        id: 3,
        exercise: sideRaises,
        slotId: 3,
        nrOfSets: 4,
        repetitions: 12,
        weight: 10,
        repetitionRounding: 0.25,
        weightRounding: 0.25,
        comment: 'ddd',
      ),
    ],
  );

  final dayChestShoulders = Day(
    id: 1,
    routineId: 1,
    name: 'first day',
    description: 'chest, shoulders',
    slots: [slotBenchPress, slotSideRaises],
  );

  final dayLegs = Day(
    id: 2,
    routineId: 1,
    name: 'second day',
    description: 'legs',
    slots: [slotSquat],
  );

  // Gym mode gets one config per set, the overview one per exercise
  List<SetConfigData> sets(SetConfigData Function() config) => List.generate(3, (_) => config());

  final List<DayData> dayDataGym = [
    DayData(
      iteration: 1,
      date: DateTime(2024, 11, 01),
      day: dayChestShoulders,
      slots: [
        makeSlotData(
          comment: 'Make sure to warm up',
          setConfigs: sets(
            () => makeSetConfig(
              exercise: benchPress,
              repetitions: 3,
              weight: 100,
              restTime: 120,
              rir: 1.5,
              rpe: 8,
              textRepr: '3x100kg',
            ),
          ),
        ),
        makeSlotData(
          comment: 'Side rises',
          setConfigs: sets(
            () => makeSetConfig(
              exercise: sideRaises,
              slotEntryId: 3,
              repetitions: 12,
              weight: 10,
              textRepr: '12x10kg',
            ),
          ),
        ),
      ],
    ),
    DayData(
      iteration: 1,
      date: DateTime(2024, 11, 02),
      day: dayLegs,
      slots: [
        makeSlotData(
          comment: 'Squats',
          setConfigs: sets(
            () => makeSetConfig(
              exercise: squats,
              slotEntryId: 2,
              repetitions: 3,
              weight: 100,
              restTime: 120,
              rir: 1.5,
              rpe: 8,
              textRepr: '3x100kg',
            ),
          ),
        ),
      ],
    ),
  ];

  final List<DayData> dayDataDisplay = [
    DayData(
      iteration: 1,
      date: DateTime(2024, 11, 01),
      day: dayChestShoulders,
      slots: [
        makeSlotData(
          setConfigs: [
            makeSetConfig(
              exercise: benchPress,
              nrOfSets: 4,
              repetitions: 3,
              weight: 100,
              restTime: 120,
              rir: 1.5,
              rpe: 8,
              textRepr: '4 sets 3x100kg',
            ),
          ],
        ),
        makeSlotData(
          setConfigs: [
            makeSetConfig(
              exercise: sideRaises,
              slotEntryId: 3,
              nrOfSets: 4,
              repetitions: 12,
              weight: 10,
              restTime: 60,
              textRepr: '4 sets 12x10kg',
            ),
          ],
        ),
      ],
    ),
    DayData(
      iteration: 1,
      date: DateTime(2024, 11, 02),
      day: dayLegs,
      slots: [
        makeSlotData(
          comment: 'Make sure to go deep. Slow down, and push through your heels',
          setConfigs: [
            makeSetConfig(
              exercise: squats,
              slotEntryId: 2,
              nrOfSets: 4,
              repetitions: 3,
              weight: 100,
              restTime: 120,
              rir: 1.5,
              rpe: 8,
              textRepr: '4 sets 3x100kg',
            ),
          ],
        ),
      ],
    ),
    for (var i = 0; i < 2; i++)
      DayData(
        iteration: 1,
        date: DateTime(2024, 11, 02),
        label: 'null day (filled because of fitInWeek flag)',
        day: null,
        slots: [],
      ),
  ];

  return Routine(
    id: 1,
    created: DateTime(2021, 01, 01),
    name: '3 day workout',
    description:
        'This is a sample routine, it focuses on X, Y and Z and is the first '
        'step to give you a good base to build on',
    start: DateTime(2024, 11, 01),
    end: DateTime(2024, 12, 01),
    days: [dayChestShoulders, dayLegs],
    sessions: [session1, session2],
    dayData: dayDataDisplay,
    dayDataGym: dayDataGym,
    isHydrated: true,
  );
}
