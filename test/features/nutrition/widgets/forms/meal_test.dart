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
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/widgets/form_submit_button.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/ingredient_repository.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';
import 'package:wger/features/nutrition/screens/nutritional_plan_screen.dart';
import 'package:wger/features/nutrition/widgets/forms/meal.dart';

import '../../../../../test_data/nutritional_plans.dart';
import '../../../../helpers/fake_connectivity.dart';
import '../../../../helpers/pump_app.dart';
import 'meal_test.mocks.dart';

@GenerateMocks([IngredientRepository, NutritionRepository])
void main() {
  installFakeConnectivity();

  late MockNutritionRepository mockRepo;
  late MockIngredientRepository mockIngredientRepo;
  late ProviderContainer container;

  late NutritionalPlan plan1;
  late Meal meal1;

  setUp(() async {
    plan1 = getNutritionalPlan();
    meal1 = plan1.meals.first;
    mockRepo = MockNutritionRepository();
    mockIngredientRepo = MockIngredientRepository();

    when(mockRepo.addMealLocalDrift(any)).thenAnswer((inv) async => inv.positionalArguments.single);
    when(mockRepo.editMealLocalDrift(any)).thenAnswer((_) async => Future.value());
    // NutritionNotifier.build() subscribes to three Drift streams (plans,
    // meals, diary entries), emit the seed plan and empty meals/diary so the
    // combined stream produces a value.
    when(mockRepo.watchAllDrift()).thenAnswer((_) => Stream.value([plan1]));
    when(mockRepo.watchAllMealsHydrated()).thenAnswer((_) => Stream.value(plan1.meals));
    when(mockRepo.watchAllLogsHydrated()).thenAnswer((_) => Stream.value(const []));

    container = ProviderContainer(
      overrides: [
        nutritionRepositoryProvider.overrideWithValue(mockRepo),
        ingredientRepositoryProvider.overrideWithValue(mockIngredientRepo),
      ],
    );
    // Explicit listener keeps the provider element alive while we wait for
    // the Drift-stream emission ([plan1]) to land in state. Required so that
    // the form widget sees the seeded plan in state when it builds.
    container.listen(nutritionProvider, (_, _) {});
    await pumpEventQueue();
  });

  tearDown(() {
    container.dispose();
  });

  Widget createFormScreen(Meal? meal, {locale = 'en'}) {
    final key = GlobalKey<NavigatorState>();

    return testApp(
      Scaffold(body: MealForm(plan1.id!, meal)),
      container: container,
      locale: Locale(locale),
      navigatorKey: key,
      routes: {
        NutritionalPlanScreen.routeName: (ctx) => const NutritionalPlanScreen(),
      },
    );
  }

  testWidgets('Test the widgets on the meal form', (WidgetTester tester) async {
    await tester.pumpWidget(createFormScreen(meal1));
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.byType(ElevatedButton), findsOneWidget);
    expect(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)), findsOneWidget);
  });

  testWidgets('Test editing an existing meal', (WidgetTester tester) async {
    await tester.pumpWidget(createFormScreen(meal1));
    await tester.pumpAndSettle();

    expect(
      find.text('5:00 PM'),
      findsOneWidget,
      reason: 'Time of existing meal is filled in',
    );

    expect(
      find.text('Initial Name 1'),
      findsOneWidget,
      reason: 'Time of existing meal is filled in',
    );

    await tester.enterText(find.byKey(const Key('field-name')), 'test meal');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));

    // Correct method was called, with the typed name
    verifyNever(mockRepo.addMealLocalDrift(any));
    final meal = verify(mockRepo.editMealLocalDrift(captureAny)).captured.single as Meal;
    expect(meal.id, testMealUuid1);
    expect(meal.name, 'test meal');
    expect(meal.time, const TimeOfDay(hour: 17, minute: 0));
  });

  testWidgets('a new meal defaults to the current time', (WidgetTester tester) async {
    await withClock(Clock.fixed(DateTime(2020, 09, 01, 01, 01)), () async {
      // Without a meal the form builds its own, at the time of the clock
      await tester.pumpWidget(createFormScreen(null));
      await tester.pumpAndSettle();

      expect(find.text('1:01 AM'), findsOneWidget, reason: 'Current time is filled in');

      await tester.enterText(find.byKey(const Key('field-name')), 'test meal');
      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      verifyNever(mockRepo.editMealLocalDrift(any));
      final meal = verify(mockRepo.addMealLocalDrift(captureAny)).captured.single as Meal;
      expect(meal.planId, plan1.id);
      expect(meal.name, 'test meal');
      expect(meal.time, const TimeOfDay(hour: 1, minute: 1));
    });
  });

  testWidgets('Submit stays enabled offline (PowerSync handles create/edit locally)', (
    WidgetTester tester,
  ) async {
    // Both create and edit now flow through PowerSync (Drift insert/update),
    // so the meal form's submit button should never be disabled by network
    // status.
    final offlineContainer = ProviderContainer(
      overrides: [
        nutritionRepositoryProvider.overrideWithValue(mockRepo),
        ingredientRepositoryProvider.overrideWithValue(mockIngredientRepo),
        networkStatusProvider.overrideWithValue(false),
      ],
    );
    addTearDown(offlineContainer.dispose);

    final newMeal = Meal(planId: plan1.id!, time: const TimeOfDay(hour: 8, minute: 0));
    await pumpApp(
      tester,
      Scaffold(body: MealForm(plan1.id!, newMeal)),
      container: offlineContainer,
      locale: const Locale('en'),
    );

    final createButton = tester.widget<FormSubmitButton>(
      find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)),
    );
    expect(createButton.enabled, isTrue);
  });

  testWidgets('a typed name survives a rebuild of the parent', (WidgetTester tester) async {
    late StateSetter rebuildParent;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuildParent = setState;
              return MealForm(plan1.id!, meal1);
            },
          ),
        ),
        container: container,
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('field-name')), 'Typed name');
    rebuildParent(() {});
    await tester.pumpAndSettle();

    expect(find.text('Typed name'), findsOneWidget);

    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final meal = verify(mockRepo.editMealLocalDrift(captureAny)).captured.single as Meal;
    expect(meal.name, 'Typed name');
  });

  testWidgets('a time picked in the dialog is saved', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createFormScreen(meal1));
    await tester.pumpAndSettle();

    // Pick 8:15 PM through the picker's text input
    await tester.tap(find.byKey(const Key('field-time')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final pickerFields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(pickerFields.at(0), '8');
    await tester.enterText(pickerFields.at(1), '15');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('8:15 PM'), findsOneWidget);

    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final saved = verify(mockRepo.editMealLocalDrift(captureAny)).captured.single as Meal;
    expect(saved.time, const TimeOfDay(hour: 20, minute: 15));
    expect(saved.name, 'Initial Name 1');
  });

  testWidgets('editing a meal keeps its order', (WidgetTester tester) async {
    await tester.pumpWidget(createFormScreen(meal1.copyWith(order: 3)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('field-name')), 'Brunch');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final meal = verify(mockRepo.editMealLocalDrift(captureAny)).captured.single as Meal;
    expect(meal.name, 'Brunch');
    expect(meal.order, 3);
  });
}
