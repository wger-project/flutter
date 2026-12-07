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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/snackbar.dart';
import 'package:wger/core/widgets/datetime_input.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/features/nutrition/widgets/meal.dart';
import 'package:wger/features/nutrition/widgets/nutrition_tiles.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

class LogMealArguments {
  final Meal meal;
  final bool popTwice;

  const LogMealArguments(this.meal, this.popTwice);
}

class LogMealScreen extends ConsumerStatefulWidget {
  const LogMealScreen();

  static const routeName = '/log-meal';

  @override
  ConsumerState<LogMealScreen> createState() => _LogMealScreenState();
}

class _LogMealScreenState extends ConsumerState<LogMealScreen> {
  double portionPct = 100;
  DateTime _date = clock.now();
  TimeOfDay _time = TimeOfDay.now();

  @override
  Widget build(BuildContext context) {
    final i18n = AppLocalizations.of(context);

    final args = ModalRoute.of(context)!.settings.arguments as LogMealArguments;
    // Rounded to the two decimal places the server stores
    final meal = args.meal.copyWith(
      mealItems: args.meal.mealItems
          .map(
            (mealItem) => mealItem.copyWith(
              amount: (mealItem.amount * portionPct).round() / 100,
            ),
          )
          .toList(),
    );
    // The server only accepts diary amounts between 1 and 1000
    bool isOutOfRange(MealItem item) => item.amount < 1 || item.amount > 1000;
    final hasOutOfRange = meal.mealItems.any(isOutOfRange);

    return Scaffold(
      appBar: AppBar(title: Text(i18n.logMeal)),
      body: Consumer(
        builder: (context, ref, child) {
          ref.watch(nutritionProvider);
          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
              child: Column(
                children: [
                  Text(
                    meal.name,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (meal.mealItems.isEmpty)
                    ListTile(title: Text(i18n.noIngredientsDefined))
                  else
                    Column(
                      children: [
                        const DiaryheaderTile(),
                        for (final item in meal.mealItems) ...[
                          MealItemEditableFullTile(item, ViewMode.withAllDetails, false),
                          if (isOutOfRange(item))
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Text(
                                i18n.formMinMaxValues(1, 1000),
                                style: TextStyle(color: Theme.of(context).colorScheme.error),
                              ),
                            ),
                        ],
                        const SizedBox(height: 32),
                        Text(
                          'Portion: ${portionPct.round()} %',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        Slider.adaptive(
                          min: 5,
                          max: 150,
                          divisions: 29,
                          onChanged: (value) => setState(() => portionPct = value),
                          value: portionPct,
                        ),
                      ],
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 12)),
                      Expanded(
                        child: DateInputWidget(
                          key: const ValueKey('field-date'),
                          value: _date,
                          labelText: i18n.date,
                          firstDate: clock.now().subtract(const Duration(days: 3000)),
                          lastDate: clock.now(),
                          onChanged: (date) => _date = date,
                        ),
                      ),
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 12)),
                      Expanded(
                        child: TimeInputWidget(
                          key: const ValueKey('field-time'),
                          value: _time,
                          labelText: i18n.time,
                          onChanged: (time) => _time = time,
                        ),
                      ),
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 12)),
                    ],
                  ),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (meal.mealItems.isNotEmpty)
                        TextButton(
                          onPressed: hasOutOfRange
                              ? null
                              : () async {
                                  final loggedDate = DateTime(
                                    _date.year,
                                    _date.month,
                                    _date.day,
                                    _time.hour,
                                    _time.minute,
                                  );
                                  await ref
                                      .read(nutritionProvider.notifier)
                                      .logMealToDiary(meal, loggedDate);

                                  if (context.mounted) {
                                    showSnackbar(context, i18n.mealLogged, center: true);

                                    Navigator.of(context).pop();
                                    if (args.popTwice) {
                                      Navigator.of(context).pop();
                                    }
                                  }
                                },
                          child: Text(i18n.save),
                        ),
                      TextButton(
                        child: Text(
                          MaterialLocalizations.of(context).cancelButtonLabel,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
