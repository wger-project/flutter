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

import 'package:flutter_riverpod/flutter_riverpod.dart' as riverpod;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/formatting/formatting.dart';
import 'package:wger/features/measurements/models/unit_conversion.dart';
import 'package:wger/features/measurements/providers/body_weight_provider.dart';
import 'package:wger/features/measurements/providers/measurement_notifier.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/widgets/charts.dart';
import 'package:wger/features/nutrition/widgets/macro_nutrients_table.dart';
import 'package:wger/features/nutrition/widgets/meal.dart';
import 'package:wger/features/nutrition/widgets/nutritional_diary_table.dart';
import 'package:wger/features/nutrition/widgets/plan_weight_chart.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

class NutritionalPlanDetailWidget extends riverpod.ConsumerWidget {
  final NutritionalPlan _nutritionalPlan;

  const NutritionalPlanDetailWidget(this._nutritionalPlan);

  @override
  Widget build(BuildContext context, riverpod.WidgetRef ref) {
    final nutritionalGoals = _nutritionalPlan.nutritionalGoals;
    final category = ref.watch(bodyWeightCategoryOnlyProvider).value;
    // Only the last known weight is needed, which has its own query: reading a
    // range wide enough to be sure to contain it would materialise everything
    // in between
    final lastWeightEntry = category == null
        ? null
        : ref.watch(latestMeasurementEntriesProvider).value?[category.id];
    // Goals are per kilogram, so the weight must be normalized to kg no matter
    // which unit it was entered in
    final nutritionalGoalsGperKg = lastWeightEntry != null
        ? nutritionalGoals / lastWeightEntry.valueIn('kg', categoryUnit: category!.unit)
        : null;

    final i18n = AppLocalizations.of(context);
    final locale = formatLocale(context).languageCode;
    final startDateFormatted = DateFormat.yMd(locale).format(_nutritionalPlan.startDate);

    String dateDisplay;
    if (_nutritionalPlan.endDate != null) {
      final endDateFormatted = DateFormat.yMd(locale).format(_nutritionalPlan.endDate!);
      dateDisplay = i18n.planDateRange(startDateFormatted, endDateFormatted);
    } else {
      dateDisplay = '${i18n.planStartDate(startDateFormatted)} (${i18n.openEnded})';
    }

    return SliverList(
      delegate: SliverChildListDelegate(
        [
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Text(
              dateDisplay,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 300,
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: FlNutritionalPlanGoalWidget(
                nutritionalPlan: _nutritionalPlan,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ..._nutritionalPlan.meals.map(
            (meal) => MealWidget(
              meal,
              false,
              false,
            ),
          ),
          MealWidget(
            _nutritionalPlan.pseudoMealOthers(i18n.otherLogs),
            false,
            true,
          ),
          if (nutritionalGoals.isComplete())
            Container(
              padding: const EdgeInsets.all(15),
              height: 220,
              child: FlNutritionalPlanPieChartWidget(nutritionalGoals.toValues()),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: MacronutrientsTable(
              nutritionalGoals: nutritionalGoals,
              plannedValuesPercentage: nutritionalGoals.energyPercentage(),
              nutritionalGoalsGperKg: nutritionalGoalsGperKg,
            ),
          ),
          const Padding(padding: EdgeInsets.all(8.0)),
          Text(
            AppLocalizations.of(context).logged,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Container(
            padding: const EdgeInsets.only(top: 16, left: 8, right: 8),
            height: 300,
            child: NutritionalDiaryChartWidgetFl(
              nutritionalPlan: _nutritionalPlan,
            ),
          ),
          if (_nutritionalPlan.logEntriesValues.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 15, left: 15, right: 15),
              child: Column(
                children: [
                  Text(
                    AppLocalizations.of(context).nutritionalDiary,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  SizedBox(
                    height: 200,
                    child: SingleChildScrollView(
                      child: NutritionalDiaryTable(
                        nutritionalPlan: _nutritionalPlan,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          PlanWeightChart(_nutritionalPlan),
        ],
      ),
    );
  }
}
