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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/validators.dart';
import 'package:wger/core/widgets/datetime_input.dart';
import 'package:wger/core/widgets/form_submit_button.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';
import 'package:wger/features/routines/screens/routine_edit_screen.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

class RoutineForm extends ConsumerStatefulWidget {
  final Routine _routine;
  final bool useListView;

  const RoutineForm(this._routine, {this.useListView = false});

  @override
  _RoutineFormState createState() => _RoutineFormState();
}

class _RoutineFormState extends ConsumerState<RoutineForm> {
  final _form = GlobalKey<FormState>();

  /// Editable copy of the routine; the passed-in one is never mutated
  late Routine _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget._routine.copyWith();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = AppLocalizations.of(context);
    final isOnline = ref.watch(networkStatusProvider);

    final children = [
      TextFormField(
        key: const Key('field-name'),
        decoration: InputDecoration(labelText: i18n.name),
        initialValue: _draft.name,
        validator: (value) {
          if (value!.isEmpty ||
              value.length < Routine.MIN_LENGTH_NAME ||
              value.length > Routine.MAX_LENGTH_NAME) {
            return i18n.enterCharacters(
              Routine.MIN_LENGTH_NAME.toString(),
              Routine.MAX_LENGTH_NAME.toString(),
            );
          }
          return null;
        },
        onSaved: (newValue) {
          _draft = _draft.copyWith(name: newValue);
        },
      ),
      TextFormField(
        key: const Key('field-description'),
        decoration: InputDecoration(labelText: i18n.description),
        minLines: 3,
        maxLines: 10,
        initialValue: _draft.description,
        validator: (value) {
          if (value!.length > Routine.MAX_LENGTH_DESCRIPTION) {
            return i18n.enterCharacters(
              Routine.MIN_LENGTH_DESCRIPTION.toString(),
              Routine.MAX_LENGTH_DESCRIPTION.toString(),
            );
          }
          return null;
        },
        onSaved: (newValue) {
          _draft = _draft.copyWith(description: newValue);
        },
      ),
      DateInputWidget(
        key: const Key('field-start-date'),
        value: _draft.start,
        labelText: i18n.startDate,
        firstDate: DateTime.now().subtract(const Duration(days: 365)),
        lastDate: DateTime.now().add(const Duration(days: 365)),
        onChanged: (picked) {
          setState(() {
            _draft = _draft.copyWith(start: picked);
          });
        },
        validator: (value) {
          final startDate = _draft.start;
          final endDate = _draft.end;
          final rangeError = validateDateRange(startDate, endDate, i18n);
          if (rangeError != null) {
            return rangeError;
          }
          // Calendar days as UTC midnights: elapsed time comes up an hour
          // short over the switch to summer time and loses a day to inDays
          final days = DateTime.utc(
            endDate.year,
            endDate.month,
            endDate.day,
          ).difference(DateTime.utc(startDate.year, startDate.month, startDate.day)).inDays;
          if (days < Routine.MIN_DURATION * 7) {
            return i18n.minLengthRoutine(Routine.MIN_DURATION);
          }
          if (days > Routine.MAX_DURATION * 7) {
            return i18n.maxLengthRoutine(Routine.MAX_DURATION);
          }
          return null;
        },
      ),
      DateInputWidget(
        key: const Key('field-end-date'),
        value: _draft.end,
        labelText: i18n.endDate,
        firstDate: DateTime.now().subtract(const Duration(days: 365)),
        lastDate: DateTime.now().add(const Duration(days: 365)),
        onChanged: (picked) {
          setState(() {
            _draft = _draft.copyWith(end: picked);
          });
        },
      ),
      const SizedBox(height: 5),
      SwitchListTile(
        title: Text(i18n.fitInWeek),
        subtitle: Text(i18n.fitInWeekHelp),
        isThreeLine: true,
        value: _draft.fitInWeek,
        contentPadding: const EdgeInsets.all(4),
        onChanged: (bool? value) {
          if (value == null) {
            return;
          }

          setState(() {
            _draft = _draft.copyWith(fitInWeek: value);
          });
        },
      ),
      const SizedBox(height: 5),
      // Creating a routine needs the server to assign an integer PK; editing an
      // existing one syncs through PowerSync and works offline.
      FormSubmitButton(
        key: const Key(SUBMIT_BUTTON_KEY_NAME),
        enabled: !(_draft.id == null && !isOnline),
        label: AppLocalizations.of(context).save,
        onPressed: () async {
          // Validate and save
          final isValid = _form.currentState!.validate();
          if (!isValid) {
            return;
          }
          _form.currentState!.save();

          final routinesProvider = ref.read(routinesRiverpodProvider.notifier);
          if (_draft.id != null) {
            await routinesProvider.editRoutine(_draft);
          } else {
            final routine = await routinesProvider.addRoutine(_draft);
            if (context.mounted) {
              Navigator.of(context).pushReplacementNamed(
                RoutineEditScreen.routeName,
                arguments: routine.id,
              );
            }
          }
        },
      ),
    ];
    return Form(
      key: _form,
      child: widget.useListView ? ListView(children: children) : Column(children: children),
    );
  }
}
