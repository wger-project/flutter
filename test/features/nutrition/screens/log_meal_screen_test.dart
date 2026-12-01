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
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';
import 'package:wger/features/nutrition/screens/log_meal_screen.dart';
import 'package:wger/features/nutrition/widgets/meal.dart';
import 'package:wger/l10n/generated/app_localizations.dart';
import 'package:wger/l10n/localizations_delegates.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/fake_auth_environment.dart';
import '../../../helpers/fake_connectivity.dart';
import 'log_meal_screen_test.mocks.dart';

@GenerateMocks([NutritionRepository])
void main() {
  installFakeConnectivity();
  installFakeAuthEnvironment();

  late MockNutritionRepository mockRepo;

  setUp(() {
    mockRepo = MockNutritionRepository();
    when(mockRepo.watchAllDrift()).thenAnswer((_) => Stream.value([]));
    when(mockRepo.watchAllMealsHydrated()).thenAnswer((_) => Stream.value([]));
    when(mockRepo.watchAllLogsHydrated()).thenAnswer((_) => Stream.value([]));
    when(mockRepo.addLogLocalDrift(any)).thenAnswer((_) async {});
  });

  /// A meal with one item per amount, in grams
  Meal mealWith(List<num> amounts) {
    final meal = Meal(id: testMealUuid1, plan: testPlanUuid1, name: 'Breakfast');
    meal.mealItems = [
      for (final amount in amounts)
        MealItem(mealId: testMealUuid1, ingredientId: 1, amount: amount, ingredient: ingredient1),
    ];
    return meal;
  }

  Future<void> openScreen(WidgetTester tester, Meal meal) async {
    tester.view.physicalSize = const Size(500, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [nutritionRepositoryProvider.overrideWithValue(mockRepo)],
    );
    addTearDown(container.dispose);

    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          navigatorKey: key,
          home: const SizedBox(),
        ),
      ),
    );
    key.currentState!.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(arguments: LogMealArguments(meal, false)),
        builder: (_) => const LogMealScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> setPortion(WidgetTester tester, double percent) async {
    tester.widget<Slider>(find.byType(Slider)).onChanged!(percent);
    await tester.pump();
  }

  Finder saveButton() => find.widgetWithText(TextButton, 'Save');

  List<num> loggedAmounts() => verify(
    mockRepo.addLogLocalDrift(captureAny),
  ).captured.map((log) => (log as LogItem).amount).toList();

  testWidgets('the portion starts at 100 percent and ranges from 5 to 150', (tester) async {
    await openScreen(tester, mealWith([100]));
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.value, 100);
    expect(slider.min, 5);
    expect(slider.max, 150);
  });

  testWidgets('a portion scales every amount, rounded to two decimal places', (tester) async {
    await openScreen(tester, mealWith([33.33, 200]));
    await setPortion(tester, 55);
    await tester.tap(saveButton());
    await tester.pumpAndSettle();

    expect(loggedAmounts(), [18.33, 110]);
  });

  for (final (label, amount, portion) in [('below 1', 10, 5.0), ('above 1000', 800, 150.0)]) {
    testWidgets('a portion that puts an amount $label cannot be saved', (tester) async {
      await openScreen(tester, mealWith([amount, 100]));
      await setPortion(tester, portion);

      // One message, right below the ingredient it is about
      final message = find.text('Please enter a value between 1 and 1000');
      expect(message, findsOneWidget);
      final tiles = find.byType(MealItemEditableFullTile);
      final messageTop = tester.getTopLeft(message).dy;
      expect(messageTop, greaterThanOrEqualTo(tester.getBottomLeft(tiles.at(0)).dy));
      expect(messageTop, lessThan(tester.getTopLeft(tiles.at(1)).dy));

      expect(tester.widget<TextButton>(saveButton()).onPressed, isNull);
      await tester.tap(saveButton());
      await tester.pumpAndSettle();
      verifyNever(mockRepo.addLogLocalDrift(any));
    });
  }
}
