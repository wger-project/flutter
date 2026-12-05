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

import 'package:drift/drift.dart' as drift;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:wger/database/powersync/database.dart';
import 'package:wger/features/nutrition/models/ingredient.dart';
import 'package:wger/features/nutrition/models/ingredient_weight_unit.dart';
import 'package:wger/features/nutrition/models/nutritional_values.dart';

part 'meal_item.freezed.dart';

@freezed
class MealItem with _$MealItem {
  /// Client-generated UUID, is `null` only before the first persist
  final String? id;

  /// FK to the parent meal, the meal's UUID, not the server-side integer PK.
  ///
  /// Empty while the item isn't attached to a meal yet (e.g. the draft of
  /// the ingredient form); `NutritionNotifier.addMealItem` sets it.
  final String mealId;

  final int ingredientId;

  /// Nullable because of the way powersync works. This will be only the case
  /// in the time between setting the ingredient ID (e.g. while editing a meal)
  /// and when the sync comes from the server and the provider can load the
  /// ingredient.Callers must treat null as "data still arriving" rather than
  /// as an error.
  final Ingredient? ingredient;

  final int? weightUnitId;

  final IngredientWeightUnit? weightUnitObj;

  final num amount;

  /// Server-side ordering inside the meal. Replicated down for completeness;
  /// the client computes new values as `MAX(order) + 1` on insert.
  final int order;

  MealItem({
    this.id,
    this.mealId = '',
    required this.ingredientId,
    this.ingredient,
    this.weightUnitId,
    this.weightUnitObj,
    required this.amount,
    this.order = 1,
  });

  /// Placeholder before the user picked an ingredient and typed an amount
  MealItem.empty() : this(ingredientId: 0, amount: 0);

  /// Constructor used by Drift's generated row factory.
  ///
  /// The hydrated [ingredient]/[weightUnitObj] are filled in by the repository
  /// after a JOIN; instances built here have only the FK ids set.
  MealItem.fromDrift({
    String? id,
    required String mealId,
    required int ingredientId,
    int? weightUnitId,
    required int order,
    required double amount,
  }) : this(
         id: id,
         mealId: mealId,
         ingredientId: ingredientId,
         weightUnitId: weightUnitId,
         order: order,
         amount: amount,
       );

  /// Drift companion for inserts/updates against `nutrition_mealitem`.
  ///
  /// If [id] is null, Drift's `clientDefault` mints a fresh UUID on insert.
  /// If set, the value round-trips into the row as-is.
  MealItemTableCompanion toCompanion() {
    return MealItemTableCompanion(
      id: id != null ? drift.Value(id!) : const drift.Value.absent(),
      mealId: drift.Value(mealId),
      ingredientId: drift.Value(ingredientId),
      // Explicit NULL, not absent: switching the item back from a portion unit
      // to grams has to clear the column too
      weightUnitId: drift.Value(weightUnitId),
      order: drift.Value(order),
      amount: drift.Value(amount.toDouble()),
    );
  }

  /// Calculations
  ///
  /// Returns all-zero values while [ingredient] is still being hydrated
  /// (see the field doc) so totals and renderers keep working through the
  /// brief sync gap; the watcher will re-emit with real values once the
  /// ingredient row arrives.
  NutritionalValues get nutritionalValues {
    final ing = ingredient;
    if (ing == null) {
      return NutritionalValues();
    }
    final weight = weightUnitObj == null ? amount : amount * weightUnitObj!.grams;
    return ing.nutritionalValues / (100 / weight);
  }
}
