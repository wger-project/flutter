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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/screens/nutritional_diary_screen.dart';
import 'package:wger/features/nutrition/widgets/nutritional_diary_table.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/pump_app.dart';

void main() {
  final i18n = AppLocalizationsEn();

  /// [grams] of ingredient1 (500 kcal, 5 g protein, 10 g carbs, 20 g fat per 100 g)
  LogItem log(DateTime datetime, num grams) => LogItem(
    planId: 'plan',
    ingredientId: ingredient1.id,
    ingredient: ingredient1,
    amount: grams,
    datetime: datetime,
  );

  // The repository delivers the diary oldest first
  NutritionalPlan planWith({int? goalEnergy}) => NutritionalPlan(
    id: 'plan',
    description: 'plan',
    startDate: DateTime(2026, 3, 1),
    goalEnergy: goalEnergy,
    diaryEntries: [
      log(DateTime(2026, 3, 9, 8), 100),
      log(DateTime(2026, 3, 10, 8), 100),
      log(DateTime(2026, 3, 10, 19), 200),
    ],
  );

  Object? openedWith;

  Future<void> pumpTable(WidgetTester tester, NutritionalPlan plan) {
    openedWith = null;
    return pumpApp(
      tester,
      Scaffold(body: NutritionalDiaryTable(nutritionalPlan: plan)),
      routes: {
        NutritionalDiaryScreen.routeName: (context) {
          openedWith = ModalRoute.of(context)!.settings.arguments;
          return const Text('diary page');
        },
      },
      locale: const Locale('en'),
      size: const Size(800, 600),
    );
  }

  /// The texts of each row below the header.
  List<List<String>> rows(WidgetTester tester) => tester
      .widget<Table>(find.byType(Table))
      .children
      .skip(1)
      .map(
        (row) =>
            row.children.map((cell) => ((cell as GestureDetector).child! as Text).data!).toList(),
      )
      .toList();

  testWidgets('one row per day, newest first, with the summed values', (tester) async {
    await pumpTable(tester, planWith());

    expect(find.text(i18n.difference), findsNothing);
    expect(rows(tester), [
      ['3/10', '1500', '15', '30', '60'],
      ['3/9', '500', '5', '10', '20'],
    ]);
  });

  testWidgets('with an energy goal it shows the difference to it', (tester) async {
    await pumpTable(tester, planWith(goalEnergy: 1000));

    expect(find.text(i18n.difference), findsOneWidget);
    expect(rows(tester).map((r) => r[2]), ['500', '-500']);
  });

  testWidgets('a day opens its diary', (tester) async {
    final plan = planWith();
    await pumpTable(tester, plan);

    await tester.tap(find.text('3/9'));
    await tester.pumpAndSettle();

    expect(find.text('diary page'), findsOneWidget);
    final args = openedWith! as NutritionalDiaryArguments;
    expect((args.plan, args.date), (plan, DateTime(2026, 3, 9)));
  });
}
