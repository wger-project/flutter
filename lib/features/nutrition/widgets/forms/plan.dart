/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2020 - 2026 wger Team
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
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/validators.dart';
import 'package:wger/core/widgets/datetime_input.dart';
import 'package:wger/core/widgets/decimal_input.dart';
import 'package:wger/core/widgets/form_submit_button.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/features/nutrition/screens/nutritional_plan_screen.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

enum GoalType {
  meals('From meals'),
  basic('Basic'),
  advanced('Advanced');

  const GoalType(this.label);

  final String label;

  String getI18nLabel(BuildContext context) {
    switch (this) {
      case GoalType.meals:
        return AppLocalizations.of(context).goalTypeMeals;
      case GoalType.basic:
        return AppLocalizations.of(context).goalTypeBasic;
      case GoalType.advanced:
        return AppLocalizations.of(context).goalTypeAdvanced;
    }
  }
}

class PlanForm extends ConsumerStatefulWidget {
  /// The plan to edit, `null` to create a new one. Never mutated, the form
  /// works on a copy.
  final NutritionalPlan? _plan;

  const PlanForm([this._plan]);

  @override
  ConsumerState<PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends ConsumerState<PlanForm> {
  final _form = GlobalKey<FormState>();

  late NutritionalPlan _draft;
  GoalType _goalType = GoalType.meals;

  @override
  void initState() {
    super.initState();
    _draft = widget._plan ?? NutritionalPlan.empty();

    if (_draft.hasAnyAdvancedGoals) {
      _goalType = GoalType.advanced;
    } else if (_draft.hasAnyGoals) {
      _goalType = GoalType.basic;
    } else {
      _goalType = GoalType.meals;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCreating = _draft.id == null;

    return Form(
      key: _form,
      child: ListView(
        children: [
          // Description
          TextFormField(
            key: const Key('field-description'),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).description,
            ),
            initialValue: _draft.description,
            maxLength: NutritionalPlan.maxDescriptionChars,
            onSaved: (newValue) => _draft = _draft.copyWith(description: newValue ?? ''),
            validator: (value) {
              if (value != null && value.length > NutritionalPlan.maxDescriptionChars) {
                return AppLocalizations.of(
                  context,
                ).enterMaxCharacters(NutritionalPlan.maxDescriptionChars);
              }
              return null;
            },
          ),
          // Start Date
          DateInputWidget(
            key: const Key('field-start-date'),
            value: _draft.startDate,
            labelText: AppLocalizations.of(context).startDate,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            onChanged: (pickedDate) {
              setState(() {
                _draft = _draft.copyWith(startDate: pickedDate);
              });
            },
            validator: (value) => validateDateRange(
              _draft.startDate,
              _draft.endDate,
              AppLocalizations.of(context),
            ),
          ),
          // End Date
          Row(
            children: [
              Expanded(
                child: DateInputWidget(
                  key: const Key('field-end-date'),
                  value: _draft.endDate,
                  labelText: AppLocalizations.of(context).endDate,
                  helperText:
                      'Tip: only for athletes with contest deadlines.  Most users benefit from flexibility',
                  firstDate: _draft.startDate.add(const Duration(days: 1)),
                  lastDate: DateTime(2100),
                  onChanged: (pickedDate) {
                    setState(() {
                      _draft = _draft.copyWith(endDate: pickedDate);
                    });
                  },
                  onCleared: () {
                    setState(() {
                      _draft = _draft.copyWith(endDate: null);
                    });
                  },
                ),
              ),
            ],
          ),
          SwitchListTile(
            title: Text(AppLocalizations.of(context).onlyLogging),
            subtitle: Text(AppLocalizations.of(context).onlyLoggingHelpText),
            value: _draft.onlyLogging,
            onChanged: (value) {
              setState(() {
                _draft = _draft.copyWith(onlyLogging: value);
              });
            },
          ),
          Row(
            children: [
              Text(
                AppLocalizations.of(context).goalMacro,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<GoalType>(
                  initialValue: _goalType,
                  items: GoalType.values
                      .map(
                        (e) => DropdownMenuItem<GoalType>(
                          value: e,
                          child: Text(e.getI18nLabel(context)),
                        ),
                      )
                      .toList(),
                  onChanged: (GoalType? g) {
                    setState(() {
                      if (g == null) {
                        return;
                      }
                      switch (g) {
                        case GoalType.meals:
                          _draft = _draft.copyWith(
                            goalEnergy: null,
                            goalProtein: null,
                            goalCarbohydrates: null,
                            goalFat: null,
                            goalFiber: null,
                          );
                        case GoalType.basic:
                          _draft = _draft.copyWith(goalFiber: null);
                          break;
                        default:
                          break;
                      }
                      _goalType = g;
                    });
                  },
                ),
              ),
            ],
          ),
          if (_goalType == GoalType.basic || _goalType == GoalType.advanced)
            Column(
              children: [
                DecimalInputWidget(
                  key: const Key('field-goal-energy'),
                  value: _draft.goalEnergy,
                  labelText: AppLocalizations.of(context).goalEnergy,
                  suffixText: AppLocalizations.of(context).kcal,
                  min: 0,
                  max: NutritionalPlan.maxGoalEnergy,
                  onChanged: (value) => _draft = _draft.copyWith(goalEnergy: value),
                ),
                DecimalInputWidget(
                  key: const Key('field-goal-protein'),
                  value: _draft.goalProtein,
                  labelText: AppLocalizations.of(context).goalProtein,
                  suffixText: AppLocalizations.of(context).g,
                  min: 0,
                  max: NutritionalPlan.maxGoalProtein,
                  onChanged: (value) => _draft = _draft.copyWith(goalProtein: value),
                ),
                DecimalInputWidget(
                  key: const Key('field-goal-carbohydrates'),
                  value: _draft.goalCarbohydrates,
                  labelText: AppLocalizations.of(context).goalCarbohydrates,
                  suffixText: AppLocalizations.of(context).g,
                  min: 0,
                  max: NutritionalPlan.maxGoalCarbohydrates,
                  onChanged: (value) => _draft = _draft.copyWith(goalCarbohydrates: value),
                ),
                DecimalInputWidget(
                  key: const Key('field-goal-fat'),
                  value: _draft.goalFat,
                  labelText: AppLocalizations.of(context).goalFat,
                  suffixText: AppLocalizations.of(context).g,
                  min: 0,
                  max: NutritionalPlan.maxGoalFat,
                  onChanged: (value) => _draft = _draft.copyWith(goalFat: value),
                ),
              ],
            ),

          if (_goalType == GoalType.advanced)
            DecimalInputWidget(
              key: const Key('field-goal-fiber'),
              value: _draft.goalFiber,
              labelText: AppLocalizations.of(context).goalFiber,
              suffixText: AppLocalizations.of(context).g,
              min: 0,
              max: NutritionalPlan.maxGoalFiber,
              onChanged: (value) => _draft = _draft.copyWith(goalFiber: value),
            ),
          FormSubmitButton(
            key: const Key(SUBMIT_BUTTON_KEY_NAME),
            label: AppLocalizations.of(context).save,
            onPressed: () async {
              // Validate and save the current values to the plan
              final isValid = _form.currentState!.validate();
              if (!isValid) {
                return;
              }
              _form.currentState!.save();

              // Save to DB
              final notifier = ref.read(nutritionProvider.notifier);
              if (!isCreating) {
                await notifier.editPlan(_draft);
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              } else {
                final saved = await notifier.addPlan(_draft);
                if (context.mounted) {
                  Navigator.of(context).pushReplacementNamed(
                    NutritionalPlanScreen.routeName,
                    arguments: saved.id,
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }
}
