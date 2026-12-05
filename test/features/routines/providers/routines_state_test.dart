import 'package:flutter_test/flutter_test.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';

void main() {
  group('RoutinesState.currentRoutine', () {
    final now = DateTime.now();

    Routine routine(int id, {required int startsInDays, required int endsInDays}) => Routine(
      id: id,
      name: 'Routine $id',
      start: now.add(Duration(days: startsInDays)),
      end: now.add(Duration(days: endsInDays)),
    );

    test('is the routine whose dates include today, not the latest created', () {
      final future = routine(3, startsInDays: 30, endsInDays: 60);
      final current = routine(2, startsInDays: -10, endsInDays: 10);
      final past = routine(1, startsInDays: -60, endsInDays: -30);

      // The list is newest first, so the routine that starts next month is first
      final state = RoutinesState(routines: [future, current, past]);

      expect(state.currentRoutine, same(current));
    });

    test('is null without routines', () {
      expect(const RoutinesState().currentRoutine, isNull);
    });
  });

  group('RoutinesState.activeRoutineAt', () {
    // Mid-afternoon on purpose: a routine whose last day is today ends at
    // midnight, and must still count as active
    final today = DateTime(2026, 12, 4, 15, 30);

    Routine routine(int id, DateTime start, DateTime end) =>
        Routine(id: id, name: 'Routine $id', start: start, end: end);

    test('counts the last day of a routine', () {
      final future = routine(1, DateTime(2027, 1, 1), DateTime(2027, 2, 1));
      final endsToday = routine(2, DateTime(2026, 11, 1), DateTime(2026, 12, 4));

      expect(
        RoutinesState(routines: [future, endsToday]).activeRoutineAt(today),
        same(endsToday),
      );
    });

    test('counts the first day of a routine', () {
      final past = routine(1, DateTime(2026, 10, 1), DateTime(2026, 11, 1));
      final startsToday = routine(2, DateTime(2026, 12, 4), DateTime(2027, 1, 4));

      expect(
        RoutinesState(routines: [past, startsToday]).activeRoutineAt(today),
        same(startsToday),
      );
    });

    test('when several routines overlap, the one that started last wins', () {
      final older = routine(1, DateTime(2026, 11, 1), DateTime(2027, 1, 31));
      final newer = routine(2, DateTime(2026, 12, 1), DateTime(2026, 12, 31));

      expect(RoutinesState(routines: [older, newer]).activeRoutineAt(today), same(newer));
      expect(RoutinesState(routines: [newer, older]).activeRoutineAt(today), same(newer));
    });

    test('falls back to the first routine when none is active', () {
      final past = routine(1, DateTime(2026, 10, 1), DateTime(2026, 11, 1));
      final future = routine(2, DateTime(2027, 1, 1), DateTime(2027, 2, 1));

      expect(RoutinesState(routines: [future, past]).activeRoutineAt(today), same(future));
    });
  });
}
