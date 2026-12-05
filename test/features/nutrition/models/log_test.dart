/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 - 2026 wger Team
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
import 'package:wger/features/nutrition/models/ingredient_weight_unit.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';

import '../../../../test_data/nutritional_plans.dart';

void main() {
  group('LogItem.fromMealItem', () {
    test('keeps the portion of the meal item, not only its id', () {
      // The suggestions of the meal item form are built this way: without the
      // unit object, "3 × Serving" read as "3g" and counted as three grams
      const unit = IngredientWeightUnit(
        id: 1,
        uuid: '00000000-0000-0000-0000-000000000001',
        ingredientId: 1,
        name: 'Serving',
        grams: 50,
      );
      final mealItem = MealItem(
        ingredientId: 1,
        amount: 3,
        weightUnitId: unit.id,
        ingredient: ingredient1,
        weightUnitObj: unit,
      );

      final log = LogItem.fromMealItem(mealItem, 'plan', 'meal', DateTime(2026, 3, 15, 12));

      expect(log.weightUnitId, unit.id);
      expect(log.weightUnitObj, unit);
      // 3 servings of 50 g, ingredient1 has 500 kcal per 100 g
      expect(log.nutritionalValues.energy, closeTo(750, 0.01));
    });

    test('an item in grams stays in grams', () {
      final mealItem = MealItem(ingredientId: 1, amount: 200, ingredient: ingredient1);

      final log = LogItem.fromMealItem(mealItem, 'plan', null, DateTime(2026, 3, 15, 12));

      expect(log.weightUnitId, isNull);
      expect(log.weightUnitObj, isNull);
      expect(log.nutritionalValues.energy, closeTo(1000, 0.01));
    });
  });
}
