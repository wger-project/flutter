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
import 'package:collection/collection.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/widgets.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/database/powersync/database.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';
import 'package:wger/features/nutrition/models/nutritional_goals.dart';
import 'package:wger/features/nutrition/models/nutritional_values.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

part 'nutritional_plan.freezed.dart';

final _logger = Logger('NutritionalPlan Model');

@freezed
class NutritionalPlan with _$NutritionalPlan {
  /// Inclusive upper bound for [description]
  static const maxDescriptionChars = 80;

  /// Inclusive upper bounds for the nutritional goal fields
  static const maxGoalEnergy = 6000;
  static const maxGoalProtein = 500;
  static const maxGoalCarbohydrates = 750;
  static const maxGoalFat = 500;
  static const maxGoalFiber = 500;

  /// Client-generated UUID, is `null` only before the first persist
  final String? id;

  final String description;

  final DateTime creationDate;

  final DateTime startDate;

  final DateTime? endDate;

  final bool onlyLogging;

  final num? goalEnergy;

  final num? goalProtein;

  final num? goalCarbohydrates;

  final num? goalFat;

  final num? goalFiber;

  final bool hasGoalCalories;

  /// Not synced, filled in by the notifier from the meal stream
  final List<Meal> meals;

  /// Not synced, filled in by the notifier from the diary stream
  final List<LogItem> diaryEntries;

  NutritionalPlan({
    this.id,
    required this.description,
    DateTime? creationDate,
    required this.startDate,
    this.endDate,
    this.onlyLogging = false,
    this.hasGoalCalories = false,
    this.goalEnergy,
    this.goalProtein,
    this.goalCarbohydrates,
    this.goalFat,
    this.goalFiber,
    this.meals = const [],
    this.diaryEntries = const [],
  }) : creationDate = creationDate ?? clock.now();

  /// Default for a new plan: starts today, open-ended, goals from the meals
  NutritionalPlan.empty() : this(description: '', startDate: clock.now());

  /// Constructor used by Drift's generated row factory.
  ///
  /// Drops a stored end date before the start. Only here and not in the main
  /// constructor: `copyWith` goes through that one, and the form must be able
  /// to hold such a range so its validator can refuse it.
  NutritionalPlan.fromDb({
    required String id,
    required String description,
    required DateTime creationDate,
    required DateTime startDate,
    DateTime? endDate,
    required bool onlyLogging,
    int? goalEnergy,
    int? goalProtein,
    int? goalCarbohydrates,
    int? goalFiber,
    int? goalFat,
    required bool hasGoalCalories,
  }) : this(
         id: id,
         description: description,
         creationDate: creationDate,
         startDate: startDate,
         endDate: _checkedEndDate(id, startDate, endDate),
         onlyLogging: onlyLogging,
         goalEnergy: goalEnergy,
         goalProtein: goalProtein,
         goalCarbohydrates: goalCarbohydrates,
         goalFiber: goalFiber,
         goalFat: goalFat,
         hasGoalCalories: hasGoalCalories,
       );

  /// Drops an end date before the start, the server would refuse the plan
  static DateTime? _checkedEndDate(String? id, DateTime startDate, DateTime? endDate) {
    if (endDate != null && endDate.isBefore(startDate)) {
      _logger.warning(
        'The end date of a nutritional plan is before the start. Setting to null! '
        'PlanId: $id, startDate: $startDate, endDate: $endDate',
      );
      return null;
    }
    return endDate;
  }

  /// Drift companion for inserts/updates against `nutrition_nutritionplan`.
  ///
  /// If [id] is null, Drift's `clientDefault` mints a fresh UUID on insert.
  /// If set, the value round-trips into the row as-is.
  ///
  /// Nullable fields are written as an explicit NULL rather than left absent,
  /// so that clearing one (end date, goal macros) also clears the column on
  /// update; an absent value would leave the previous value in place.
  NutritionalPlanTableCompanion toCompanion() {
    return NutritionalPlanTableCompanion(
      id: id != null ? drift.Value(id!) : const drift.Value.absent(),
      description: drift.Value(description),
      creationDate: drift.Value(creationDate.toUtc()),
      // `start`/`end` are `DateField` server-side
      startDate: drift.Value(DateTime.utc(startDate.year, startDate.month, startDate.day)),
      endDate: drift.Value(
        endDate == null ? null : DateTime.utc(endDate!.year, endDate!.month, endDate!.day),
      ),
      onlyLogging: drift.Value(onlyLogging),
      hasGoalCalories: drift.Value(hasGoalCalories),
      goalEnergy: drift.Value(goalEnergy?.toInt()),
      goalProtein: drift.Value(goalProtein?.toInt()),
      goalCarbohydrates: drift.Value(goalCarbohydrates?.toInt()),
      goalFiber: drift.Value(goalFiber?.toInt()),
      goalFat: drift.Value(goalFat?.toInt()),
    );
  }

  String getLabel(BuildContext context) {
    return description != '' ? description : AppLocalizations.of(context).nutritionalPlan;
  }

  bool get hasAnyGoals {
    return goalEnergy != null ||
        goalFat != null ||
        goalProtein != null ||
        goalCarbohydrates != null;
  }

  bool get hasAnyAdvancedGoals {
    return goalFiber != null;
  }

  /// Calculations
  ///
  /// note that (some of) this is already done on the server. It might be better
  /// to read it from there, but on the other hand we might want to do more locally
  /// so that a mostly offline mode is possible.
  NutritionalGoals get nutritionalGoals {
    // If there are set goals, they take preference over any meals
    if (hasAnyGoals || hasAnyAdvancedGoals) {
      return NutritionalGoals(
        energy: goalEnergy?.toDouble(),
        fat: goalFat?.toDouble(),
        protein: goalProtein?.toDouble(),
        carbohydrates: goalCarbohydrates?.toDouble(),
        fiber: goalFiber?.toDouble(),
      );
    }
    // if there are no set goals and no defined meals, the goals are still undefined
    if (meals.isEmpty) {
      return NutritionalGoals();
    }
    // otherwise, add up all the nutritional values of the meals and use that as goals
    final sumValues = meals.fold(
      NutritionalValues(),
      (a, b) => a + b.plannedNutritionalValues,
    );
    return NutritionalGoals(
      energy: sumValues.energy,
      fat: sumValues.fat,
      protein: sumValues.protein,
      carbohydrates: sumValues.carbohydrates,
      carbohydratesSugar: sumValues.carbohydratesSugar,
      fatSaturated: sumValues.fatSaturated,
      fiber: sumValues.fiber,
      sodium: sumValues.sodium,
    );
  }

  NutritionalValues get loggedNutritionalValuesToday {
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);

    return logEntriesValues.containsKey(today) ? logEntriesValues[today]! : NutritionalValues();
  }

  NutritionalValues get loggedNutritionalValues7DayAvg {
    final now = clock.now();
    // Seven calendar days back at the same time of day: subtracting 7 * 24
    // hours ends an hour off when the window spans a daylight-saving switch
    final sevenDaysAgo = DateTime(
      now.year,
      now.month,
      now.day - 7,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
      now.microsecond,
    );

    return diaryEntries
            .where((obj) => obj.datetime.isAfter(sevenDaysAgo))
            .fold(NutritionalValues(), (a, b) => a + b.nutritionalValues) /
        7;
  }

  Map<DateTime, NutritionalValues> get logEntriesValues {
    final out = <DateTime, NutritionalValues>{};
    for (final log in diaryEntries) {
      final date = DateTime(log.datetime.year, log.datetime.month, log.datetime.day);

      if (!out.containsKey(date)) {
        out[date] = NutritionalValues();
      }

      out[date]!.add(log.nutritionalValues);
    }

    return out;
  }

  /// Returns the nutritional values for the given date
  NutritionalValues? getValuesForDate(DateTime date) {
    final values = logEntriesValues;
    final dateKey = DateTime(date.year, date.month, date.day);

    return values.containsKey(dateKey) ? values[dateKey] : null;
  }

  /// Returns the nutritional logs for the given date
  List<LogItem> getLogsForDate(DateTime date) {
    final List<LogItem> out = [];
    for (final log in diaryEntries) {
      final dateKey = DateTime(date.year, date.month, date.day);
      final logKey = DateTime(log.datetime.year, log.datetime.month, log.datetime.day);

      if (dateKey == logKey) {
        out.add(log);
      }
    }

    return out;
  }

  /// The meal items across all meals, one per combination of ingredient,
  /// amount and weight unit.
  List<MealItem> get dedupMealItems {
    final List<MealItem> out = [];
    for (final meal in meals) {
      for (final mealItem in meal.mealItems) {
        final found = out.firstWhereOrNull(
          (e) =>
              e.amount == mealItem.amount &&
              e.ingredientId == mealItem.ingredientId &&
              e.weightUnitId == mealItem.weightUnitId,
        );

        if (found == null) {
          out.add(mealItem);
        }
      }
    }
    return out;
  }

  /// The diary entries as suggestions, newest first, one per combination of
  /// ingredient, amount and weight unit. A combination logged several times
  /// is represented by its newest entry, so it sits where it was used last.
  List<LogItem> get dedupDiaryEntries {
    final newestFirst = diaryEntries.sorted((a, b) => b.datetime.compareTo(a.datetime));
    final out = <LogItem>[];
    for (final log in newestFirst) {
      final found = out.firstWhereOrNull(
        (e) =>
            e.amount == log.amount &&
            e.ingredientId == log.ingredientId &&
            e.weightUnitId == log.weightUnitId,
      );
      if (found == null) {
        out.add(log);
      }
    }
    return out;
  }

  Meal pseudoMealOthers(String name) {
    return Meal(
      id: PSEUDO_MEAL_ID,
      planId: id ?? '',
      name: name,
      diaryEntries: diaryEntries.where((e) => e.mealId == null).toList(),
    );
  }
}
