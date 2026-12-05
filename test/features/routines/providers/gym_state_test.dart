/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2020, 2025 wger Team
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
import 'package:wger/features/routines/providers/gym_state.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';

import '../../../../test_data/exercises.dart';
import '../../../../test_data/routines.dart';

void main() {
  late GymStateNotifier notifier;

  setUp(() {
    final container = ProviderContainer.test();
    notifier = container.read(gymStateProvider.notifier);
    notifier.state = notifier.state.copyWith(
      showExercisePages: true,
      showTimerPages: true,
      dayId: 1,
      iteration: 1,
      routine: getTestRoutine(),
    );
    notifier.calculatePages();
  });

  group('GymModeState.copyWith', () {
    test('Keeps the log scope when it is not passed', () {
      final state = notifier.state.copyWith(logScopeWeeks: 8);

      expect(state.copyWith(showDistinctLogs: false).logScopeWeeks, 8);
    });

    test('Clears the log scope on clearLogScopeWeeks', () {
      final state = notifier.state.copyWith(logScopeWeeks: 8);

      expect(state.copyWith(clearLogScopeWeeks: true).logScopeWeeks, isNull);
    });
  });

  group('GymModeState.getNextLogPage', () {
    // Page structure of the test routine (exercise + timer pages enabled):
    //   start(0)
    //   slot 1 (exercise 1): overview(1), log(2), timer(3), log(4), timer(5), log(6), timer(7)
    //   slot 2 (exercise 6): overview(8), log(9), timer(10), log(11), timer(12), log(13), timer(14)
    //   session(15), summary(16)

    test('Returns the next set of the same exercise for a rest between sets', () {
      final next = notifier.state.getNextLogPage(3);

      expect(next!.type, SlotPageType.log);
      expect(next.pageIndex, 4);
      expect(next.setConfigData!.exerciseId, getTestExercises()[0].id);
    });

    test('Returns the first set of the next exercise after the final rest of an exercise', () {
      final next = notifier.state.getNextLogPage(7);

      expect(next!.type, SlotPageType.log);
      expect(next.pageIndex, 9);
      expect(next.setConfigData!.exerciseId, getTestExercises()[5].id);
    });

    test('Returns null after the last set of the day', () {
      expect(notifier.state.getNextLogPage(14), isNull);
    });
  });
}
