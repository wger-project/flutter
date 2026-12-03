/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 wger Team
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

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal.dart';

import '../../../../test_data/nutritional_plans.dart';

void main() {
  /// 100 g of ingredient1, so 500 kcal each
  LogItem log(DateTime datetime) => LogItem(
    planId: 'plan',
    mealId: 'meal',
    ingredientId: ingredient1.id,
    ingredient: ingredient1,
    amount: 100,
    datetime: datetime,
  );

  final yesterday = log(DateTime(2026, 3, 9, 23, 59));
  final morning = log(DateTime(2026, 3, 10, 0, 1));
  final evening = log(DateTime(2026, 3, 10, 23, 59));
  final meal = Meal(id: 'meal', planId: 'plan', diaryEntries: [yesterday, morning, evening]);

  T atNoon<T>(T Function() body) => withClock(Clock.fixed(DateTime(2026, 3, 10, 12)), body);

  test("today's diary entries are those of the current calendar day", () {
    expect(atNoon(() => meal.diaryEntriesToday), [morning, evening]);
  });

  test("today's values add up today's entries", () {
    expect(atNoon(() => meal.loggedNutritionalValuesToday).energy, 1000);
  });
}
