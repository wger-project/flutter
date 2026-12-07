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

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' as drift;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/date.dart';
import 'package:wger/database/powersync/database.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';
import 'package:wger/features/nutrition/models/nutritional_values.dart';

part 'meal.freezed.dart';

@freezed
class Meal with _$Meal {
  /// Client-generated UUID, is `null` only before the first persist
  final String? id;

  /// FK to the parent plan
  final String planId;

  final TimeOfDay? time;

  final String name;

  /// Server-side ordering inside the plan. Replicated down for completeness;
  /// the client computes new values as `MAX(order) + 1` on insert.
  final int order;

  /// Not synced, filled in by the repository hydration step
  final List<MealItem> mealItems;

  /// Not synced, filled in by the notifier from the plan's diary entries
  final List<LogItem> diaryEntries;

  List<LogItem> get diaryEntriesToday =>
      diaryEntries.where((element) => element.datetime.isSameDayAs(clock.now())).toList();

  Meal({
    this.id,
    required this.planId,
    this.time,
    this.name = '',
    this.order = 1,
    this.mealItems = const [],
    this.diaryEntries = const [],
  });

  /// Constructor used by Drift's generated row factory.
  ///
  /// The column names declared on `MealTable` map onto the named parameters
  /// here; `mealItems`/`diaryEntries` aren't synced and are filled in later
  /// by the repository hydration step.
  Meal.fromDrift({
    String? id,
    required String planId,
    required int order,
    TimeOfDay? time,
    required String name,
  }) : this(id: id, planId: planId, order: order, time: time, name: name);

  /// Total nutritional values across all child meal items.
  NutritionalValues get plannedNutritionalValues {
    return mealItems.fold(NutritionalValues(), (a, b) => a + b.nutritionalValues);
  }

  /// Returns the logged nutritional values for today
  NutritionalValues get loggedNutritionalValuesToday {
    return diaryEntries
        .where((l) => l.datetime.isSameDayAs(clock.now()))
        .fold(NutritionalValues(), (a, b) => a + b.nutritionalValues);
  }

  bool get isRealMeal {
    return id != null && id != PSEUDO_MEAL_ID;
  }

  /// Drift companion for inserts/updates against `nutrition_meal`.
  ///
  /// If [id] is null, Drift's `clientDefault` mints a fresh UUID on insert.
  /// If set, the value round-trips into the row as-is.
  MealTableCompanion toCompanion() {
    return MealTableCompanion(
      id: id != null ? drift.Value(id!) : const drift.Value.absent(),
      planId: drift.Value(planId),
      order: drift.Value(order),
      // Explicit NULL, not absent: clearing the time has to clear the column
      time: drift.Value(time),
      name: drift.Value(name),
    );
  }
}
