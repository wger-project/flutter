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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/formatting/formatting.dart';
import 'package:wger/core/wide_screen_wrapper.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/features/nutrition/widgets/nutritional_diary_detail.dart';

/// Arguments passed to the form screen
class NutritionalDiaryArguments {
  /// Nutritional plan
  final NutritionalPlan plan;

  /// Date to show data for
  final DateTime date;

  const NutritionalDiaryArguments(this.plan, this.date);
}

class NutritionalDiaryScreen extends StatelessWidget {
  const NutritionalDiaryScreen();
  static const routeName = '/nutritional-diary';

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)!.settings.arguments as NutritionalDiaryArguments;

    return Scaffold(
      appBar: AppBar(
        title: Text(localizedDate(context).format(args.date)),
      ),
      body: WidescreenWrapper(
        child: Consumer(
          builder: (context, ref, child) {
            // The plan from the arguments is a snapshot: take the streamed
            // one, so a deleted log disappears
            final plan =
                ref.watch(nutritionProvider).value?.findByIdOrNull(args.plan.id) ?? args.plan;
            return SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: NutritionalDiaryDetailWidget(plan, args.date),
              ),
            );
          },
        ),
      ),
    );
  }
}
