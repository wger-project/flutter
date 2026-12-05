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
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';
import 'package:wger/features/nutrition/screens/log_meals_screen.dart';
import 'package:wger/features/nutrition/screens/nutritional_plan_screen.dart';
import 'package:wger/features/nutrition/widgets/meal.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../helpers/pump_app.dart';
import 'log_meals_screen_test.mocks.dart';

@GenerateMocks([NutritionRepository])
void main() {
  final i18n = AppLocalizationsEn();
  const planId = 'cc000000-0000-4000-8000-000000000001';

  late MockNutritionRepository repo;

  setUp(() {
    repo = MockNutritionRepository();
    when(repo.watchAllDrift()).thenAnswer((_) => Stream.value(const []));
    when(repo.watchAllMealsHydrated()).thenAnswer((_) => Stream.value(const []));
    when(repo.watchAllLogsHydrated()).thenAnswer((_) => Stream.value(const []));
  });

  Object? openedWith;

  Future<void> pumpScreen(WidgetTester tester, NutritionalPlan plan) {
    openedWith = null;
    return pumpRoute(
      tester,
      (_) => const LogMealsScreen(),
      arguments: plan,
      overrides: [nutritionRepositoryProvider.overrideWithValue(repo)],
      routes: {
        NutritionalPlanScreen.routeName: (context) {
          openedWith = ModalRoute.of(context)!.settings.arguments;
          return const Text('plan page');
        },
      },
      locale: const Locale('en'),
      size: const Size(800, 1600),
    );
  }

  testWidgets('lists the meals of the plan read only', (tester) async {
    await pumpScreen(
      tester,
      NutritionalPlan(
        id: planId,
        description: 'plan',
        startDate: DateTime(2026, 3, 1),
        meals: [
          Meal(id: 'm1', planId: planId, name: 'Breakfast'),
          Meal(id: 'm2', planId: planId, name: 'Lunch'),
        ],
      ),
    );

    final meals = tester.widgetList<MealWidget>(find.byType(MealWidget));
    expect(meals.map((m) => (m.readOnly, m.popTwice)), [(true, true), (true, true)]);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text(i18n.yourCurrentNutritionPlanHasNoMealsDefinedYet), findsNothing);
  });

  testWidgets('a plan without meals says so and leads to the plan', (tester) async {
    await pumpScreen(
      tester,
      NutritionalPlan(id: planId, description: 'plan', startDate: DateTime(2026, 3, 1)),
    );
    expect(find.text(i18n.yourCurrentNutritionPlanHasNoMealsDefinedYet), findsOneWidget);

    await tester.tap(find.text(i18n.goToDetailPage));
    await tester.pumpAndSettle();

    expect(find.text('plan page'), findsOneWidget);
    expect(openedWith, planId);
  });
}
