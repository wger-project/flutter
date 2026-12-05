/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (C) 2020, 2021 wger Team
 *
 * wger Workout Manager is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * wger Workout Manager is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wger/features/nutrition/models/ingredient_weight_unit.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';
import 'package:wger/features/nutrition/models/nutritional_goals.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/models/nutritional_values.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/dst.dart';

void main() {
  late NutritionalPlan plan;

  setUp(() {
    plan = getNutritionalPlan();
  });

  group('model tests', () {
    test('Test NutritionalPlan.nutritionalGoals based on meals', () {
      expect(
        plan.nutritionalGoals,
        NutritionalGoals(
          energy: 4118.75,
          protein: 32.75,
          carbohydrates: 347.5,
          carbohydratesSugar: 9.5,
          fat: 59.0,
          fatSaturated: 37.75,
          fiber: 52.5,
          sodium: 30.5,
        ),
      );
    });
    test('Test NutritionalPlan.nutritionalValues based on 3 macros and energy', () {
      expect(
        NutritionalPlan(
          description: '3 macros and energy defined',
          creationDate: DateTime(2024, 5, 4),
          startDate: DateTime(2024, 5, 4),
          goalProtein: 150,
          goalCarbohydrates: 100,
          goalFat: 100,
          goalEnergy: 1500,
        ).nutritionalGoals,
        NutritionalGoals(
          energy: 1500,
          protein: 150,
          carbohydrates: 100,
          fat: 100,
        ),
      );
    });
    test('Test NutritionalPlan.nutritionalValues based on 2 macros and energy', () {
      expect(
        NutritionalPlan(
          description: '2 macros and energy defined',
          creationDate: DateTime(2024, 5, 4),
          startDate: DateTime(2024, 5, 4),
          goalProtein: 100,
          goalCarbohydrates: 100,
          goalEnergy: 1700,
        ).nutritionalGoals,
        NutritionalGoals(
          energy: 1700,
          protein: 100,
          carbohydrates: 100,
          fat: 100, // inferred
        ),
      );
    });
    test('Test NutritionalPlan.nutritionalValues based on 3 macros only', () {
      expect(
        NutritionalPlan(
          description: '3 macros defined',
          creationDate: DateTime(2024, 5, 4),
          startDate: DateTime(2024, 5, 4),
          goalProtein: 100,
          goalCarbohydrates: 100,
          goalFat: 10,
        ).nutritionalGoals,
        NutritionalGoals(
          energy: 890, // inferred
          protein: 100,
          carbohydrates: 100,
          fat: 10,
        ),
      );
    });

    test('Test the nutritionalValues method for meals', () {
      final meal = plan.meals.first;
      final values = NutritionalValues.values(518.75, 5.75, 17.5, 3.5, 29.0, 13.75, 49.5, 0.5);
      expect(meal.plannedNutritionalValues, values);
    });

    test('dedupMealItems drops items with the same amount and ingredient', () {
      final item1 = MealItem(ingredientId: 1, amount: 100);
      final item2 = MealItem(ingredientId: 2, amount: 75);
      final duplicate = MealItem(ingredientId: 1, amount: 100);
      final otherAmount = MealItem(ingredientId: 1, amount: 50);
      final otherIngredient = MealItem(ingredientId: 3, amount: 100);
      final planWithDuplicates = NutritionalPlan(
        description: 'duplicates',
        creationDate: DateTime(2024, 5, 4),
        startDate: DateTime(2024, 5, 4),
        meals: [
          Meal(planId: '', mealItems: [item1, item2]),
          Meal(planId: '', mealItems: [duplicate, otherAmount, otherIngredient]),
        ],
      );

      final result = planWithDuplicates.dedupMealItems;

      expect(result, hasLength(4));
      expect(result[0], same(item1));
      expect(result[1], same(item2));
      expect(result[2], same(otherAmount));
      expect(result[3], same(otherIngredient));
    });

    test('dedupMealItems keeps the same amount in another unit', () {
      const cup = IngredientWeightUnit(
        id: 1,
        uuid: '00000000-0000-0000-0000-000000000001',
        ingredientId: 1,
        name: 'Cup',
        grams: 80,
      );
      final grams = MealItem(ingredientId: 1, amount: 2);
      final cups = MealItem(ingredientId: 1, amount: 2, weightUnitId: cup.id, weightUnitObj: cup);
      final plan = NutritionalPlan(
        description: 'portions',
        startDate: DateTime(2026, 3, 1),
        meals: [
          Meal(planId: '', mealItems: [grams, cups]),
        ],
      );

      expect(plan.dedupMealItems, [grams, cups]);
    });

    group('dedupDiaryEntries', () {
      const cup = IngredientWeightUnit(
        id: 1,
        uuid: '00000000-0000-0000-0000-000000000001',
        ingredientId: 1,
        name: 'Cup',
        grams: 80,
      );

      LogItem log(int ingredientId, num amount, DateTime datetime, {IngredientWeightUnit? unit}) =>
          LogItem(
            planId: 'plan',
            ingredientId: ingredientId,
            amount: amount,
            datetime: datetime,
            weightUnitId: unit?.id,
            weightUnitObj: unit,
          );

      // The repository delivers the diary oldest first
      NutritionalPlan planWith(List<LogItem> diary) => NutritionalPlan(
        description: 'diary',
        startDate: DateTime(2026, 3, 1),
        diaryEntries: diary,
      );

      test('the same amount in another unit is a suggestion of its own', () {
        final cups = log(1, 2, DateTime(2026, 3, 2), unit: cup);
        final grams = log(1, 2, DateTime(2026, 3, 3));

        expect(planWith([cups, grams]).dedupDiaryEntries, [grams, cups]);
      });

      test('a combination logged again sits where it was logged last', () {
        final oatsFirst = log(1, 50, DateTime(2026, 3, 2, 8));
        final apple = log(2, 150, DateTime(2026, 3, 5, 10));
        final oatsLast = log(1, 50, DateTime(2026, 3, 9, 8));

        expect(planWith([oatsFirst, apple, oatsLast]).dedupDiaryEntries, [oatsLast, apple]);
      });
    });
  });

  group('diary by date', () {
    /// 100 g of ingredient1, so 500 kcal each
    LogItem log(DateTime datetime) => LogItem(
      planId: 'plan',
      ingredientId: ingredient1.id,
      ingredient: ingredient1,
      amount: 100,
      datetime: datetime,
    );

    NutritionalPlan planWith(List<LogItem> diary) =>
        NutritionalPlan(description: 'diary', startDate: DateTime(2026, 3, 1), diaryEntries: diary);

    final dayStart = log(DateTime(2026, 3, 10));
    final dayEnd = log(DateTime(2026, 3, 10, 23, 59));
    final dayBefore = log(DateTime(2026, 3, 9, 23, 59));
    final dayAfter = log(DateTime(2026, 3, 11));
    final diary = planWith([dayBefore, dayStart, dayEnd, dayAfter]);

    test('the logs of a day run from midnight to midnight', () {
      // Whatever time of the day is asked for
      expect(diary.getLogsForDate(DateTime(2026, 3, 10, 15)), [dayStart, dayEnd]);
    });

    test('the values of a day add up its logs', () {
      expect(diary.getValuesForDate(DateTime(2026, 3, 10, 15))!.energy, 1000);
      expect(diary.getValuesForDate(DateTime(2026, 3, 12)), isNull);
    });

    test("today's values are those of the current calendar day", () {
      final today = withClock(
        Clock.fixed(DateTime(2026, 3, 10, 0, 1)),
        () => diary.loggedNutritionalValuesToday,
      );

      expect(today.energy, 1000);
    });

    test('the 7 day average covers the 7 days up to now, divided by 7', () {
      final now = DateTime(2026, 3, 10, 12);
      final plan = planWith([
        log(DateTime(2026, 3, 3, 11, 59)),
        log(DateTime(2026, 3, 3, 12, 1)),
        log(DateTime(2026, 3, 10, 11)),
      ]);

      final average = withClock(Clock.fixed(now), () => plan.loggedNutritionalValues7DayAvg);

      expect(average.energy, closeTo(1000 / 7, 0.001));
    });

    test('the 7 days are calendar days over the switch to summer time', () {
      // 7 times 24 hours back from noon would end at 11:00, an hour short
      final spring = requireSpringForwardDay(2026);
      final now = DateTime(spring.year, spring.month, spring.day + 2, 12);
      final plan = planWith([
        log(DateTime(spring.year, spring.month, spring.day - 5, 11, 30)),
        log(DateTime(spring.year, spring.month, spring.day + 2, 9)),
      ]);

      final average = withClock(Clock.fixed(now), () => plan.loggedNutritionalValues7DayAvg);

      expect(average.energy, closeTo(500 / 7, 0.001));
    }, skip: dstSkip(2026));

    test('copyWith keeps an end date before the start, for the form to refuse', () {
      final plan = NutritionalPlan(
        id: 'p1',
        description: 'd',
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 2, 1),
      );

      final moved = plan.copyWith(startDate: DateTime(2026, 3, 1));

      expect(moved.endDate, DateTime(2026, 2, 1));
    });

    test('a stored end date before the start is dropped when read', () {
      final plan = NutritionalPlan.fromDb(
        id: 'p1',
        description: 'd',
        creationDate: DateTime.utc(2026),
        startDate: DateTime.utc(2026, 3, 1),
        endDate: DateTime.utc(2026, 2, 1),
        onlyLogging: false,
        hasGoalCalories: false,
      );

      expect(plan.endDate, isNull);
    });

    test('a new plan starts now', () {
      final now = DateTime(2026, 3, 10, 12);

      final plan = withClock(Clock.fixed(now), NutritionalPlan.empty);

      expect((plan.startDate, plan.creationDate, plan.endDate), (now, now, null));
    });
  });
}
