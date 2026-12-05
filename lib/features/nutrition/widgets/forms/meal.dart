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

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/widgets/datetime_input.dart';
import 'package:wger/core/widgets/form_submit_button.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

class MealForm extends ConsumerStatefulWidget {
  final String _planId;

  /// The meal to edit, `null` to create a new one. Never mutated, the form
  /// works on a copy.
  final Meal? _meal;

  const MealForm(this._planId, [this._meal]);

  @override
  ConsumerState<MealForm> createState() => _MealFormState();
}

class _MealFormState extends ConsumerState<MealForm> {
  final _form = GlobalKey<FormState>();
  late Meal _draft;

  @override
  void initState() {
    super.initState();
    _draft =
        widget._meal ?? Meal(planId: widget._planId, time: TimeOfDay.fromDateTime(clock.now()));
  }

  @override
  Widget build(BuildContext context) {
    final isCreating = _draft.id == null;

    return Container(
      margin: const EdgeInsets.all(20),
      child: Form(
        key: _form,
        child: Column(
          children: [
            TimeInputWidget(
              key: const Key('field-time'),
              value: _draft.time,
              labelText: AppLocalizations.of(context).time,
              onChanged: (time) => setState(() => _draft = _draft.copyWith(time: time)),
            ),
            TextFormField(
              maxLength: 25,
              key: const Key('field-name'),
              decoration: InputDecoration(labelText: AppLocalizations.of(context).name),
              initialValue: _draft.name,
              onSaved: (newValue) => _draft = _draft.copyWith(name: newValue ?? ''),
            ),
            FormSubmitButton(
              key: const Key(SUBMIT_BUTTON_KEY_NAME),
              label: AppLocalizations.of(context).save,
              onPressed: () async {
                if (!_form.currentState!.validate()) {
                  return;
                }
                _form.currentState!.save();

                final notifier = ref.read(nutritionProvider.notifier);
                isCreating
                    ? await notifier.addMeal(_draft, widget._planId)
                    : await notifier.editMeal(_draft);

                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
