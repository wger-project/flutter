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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/widgets/datetime_input.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/ingredient_repository.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';
import 'package:wger/features/nutrition/screens/nutritional_plan_screen.dart';
import 'package:wger/features/nutrition/widgets/forms/plan.dart';

import '../../../../helpers/pump_app.dart';
import './plan_test.mocks.dart';

@GenerateMocks([NutritionRepository, IngredientRepository])
void main() {
  late MockNutritionRepository mockRepo;
  late MockIngredientRepository mockIngredientRepo;

  const planUuid1 = 'cc000000-0000-4000-8000-000000000001';

  final plan1 = NutritionalPlan(
    id: planUuid1,
    creationDate: DateTime(2021, 1, 1),
    startDate: DateTime(2021, 1, 1),
    endDate: DateTime(2021, 2, 10),
    description: 'test plan 1',
  );
  final plan2 = NutritionalPlan.empty();

  setUp(() {
    mockRepo = MockNutritionRepository();
    mockIngredientRepo = MockIngredientRepository();

    when(mockRepo.addPlanLocalDrift(any)).thenAnswer((inv) async => inv.positionalArguments.single);
    when(mockRepo.editLocalDrift(any)).thenAnswer((_) async => Future.value());
    when(mockRepo.watchAllDrift()).thenAnswer((_) => Stream.value(const []));
    when(mockRepo.watchAllMealsHydrated()).thenAnswer((_) => Stream.value(const []));
    when(mockRepo.watchAllLogsHydrated()).thenAnswer((_) => Stream.value(const []));
  });

  Widget createNutritionalPlanScreen(NutritionalPlan plan, {locale = 'en'}) {
    final key = GlobalKey<NavigatorState>();

    return testApp(
      Scaffold(body: PlanForm(plan)),
      overrides: [
        nutritionRepositoryProvider.overrideWithValue(mockRepo),
        ingredientRepositoryProvider.overrideWithValue(mockIngredientRepo),
      ],
      locale: Locale(locale),
      navigatorKey: key,
      routes: {
        NutritionalPlanScreen.routeName: (ctx) => const NutritionalPlanScreen(),
      },
    );
  }

  testWidgets('Test the widgets on the nutritional plan form', (WidgetTester tester) async {
    await tester.pumpWidget(createNutritionalPlanScreen(plan1));
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(find.byType(ElevatedButton), findsOneWidget);
    expect(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)), findsOneWidget);
  });

  testWidgets('Test editing an existing nutritional plan', (WidgetTester tester) async {
    await tester.pumpWidget(createNutritionalPlanScreen(plan1));
    await tester.pumpAndSettle();

    expect(find.text('test plan 1'), findsOneWidget, reason: 'Description is filled in');
    expect(find.text('1/1/2021'), findsOneWidget, reason: 'Start date is filled in');
    expect(find.text('2/10/2021'), findsOneWidget, reason: 'End date is filled in');

    await tester.enterText(find.byKey(const Key('field-description')), 'New description');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));

    // Correct method was called, with the typed description
    verifyNever(mockRepo.addPlanLocalDrift(any));
    final saved = verify(mockRepo.editLocalDrift(captureAny)).captured.single as NutritionalPlan;
    expect(saved.id, planUuid1);
    expect(saved.description, 'New description');
  });

  testWidgets('a start moved past the end date is refused instead of dropping the end', (
    WidgetTester tester,
  ) async {
    setTestViewSize(tester, const Size(800, 2000));
    await tester.pumpWidget(createNutritionalPlanScreen(plan1));
    await tester.pumpAndSettle();

    // plan1 ends on 2021-02-10
    tester
        .widget<DateInputWidget>(find.byKey(const Key('field-start-date')))
        .onChanged(DateTime(2021, 3, 1));
    await tester.pumpAndSettle();
    expect(find.text('2/10/2021'), findsOneWidget, reason: 'The end date is still there');

    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    expect(find.text('The end value cannot be before the start'), findsOneWidget);
    verifyNever(mockRepo.editLocalDrift(any));
  });

  testWidgets('Goal macros survive a no-op save in a comma-decimal locale', (
    WidgetTester tester,
  ) async {
    final planWithGoals = NutritionalPlan(
      id: 'cc000000-0000-4000-8000-000000000002',
      creationDate: DateTime(2021, 1, 1),
      startDate: DateTime(2021, 1, 1),
      description: 'plan with goals',
      goalEnergy: 2000.0,
      goalProtein: 150.0,
      goalCarbohydrates: 250.0,
      goalFat: 70.0,
    );

    setTestViewSize(tester, const Size(800, 2000));

    await tester.pumpWidget(createNutritionalPlanScreen(planWithGoals, locale: 'de'));
    await tester.pumpAndSettle();

    // The field shows the locale-formatted value, not the invariant "2000.0"
    expect(find.text('2.000'), findsOneWidget);

    // Save without touching anything
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final saved = verify(mockRepo.editLocalDrift(captureAny)).captured.single as NutritionalPlan;
    expect(saved.goalEnergy, 2000.0);
    expect(saved.goalProtein, 150.0);
    expect(saved.goalCarbohydrates, 250.0);
    expect(saved.goalFat, 70.0);
  });

  testWidgets('Test creating a new nutritional plan', (WidgetTester tester) async {
    await tester.pumpWidget(createNutritionalPlanScreen(plan2));
    await tester.pumpAndSettle();

    expect(
      find.text(''),
      findsNWidgets(2),
      reason: 'New nutritional plan needs description, and end date',
    );
    // there's also the start date, but it will have a value depending on 'now'
    await tester.enterText(find.byKey(const Key('field-description')), 'New cool plan');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));

    // Correct method was called, with the typed description
    verifyNever(mockRepo.editLocalDrift(any));
    final saved = verify(mockRepo.addPlanLocalDrift(captureAny)).captured.single as NutritionalPlan;
    expect(saved.id, isNull);
    expect(saved.description, 'New cool plan');
  });

  testWidgets('a typed description survives toggling only-logging and clearing the end date', (
    WidgetTester tester,
  ) async {
    setTestViewSize(tester, const Size(800, 2000));
    await tester.pumpWidget(createNutritionalPlanScreen(plan1));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('field-description')), 'Typed first');
    // Both rebuild the form state
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('field-end-date')),
        matching: find.byIcon(Icons.clear),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Typed first'), findsOneWidget);

    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pumpAndSettle();

    final saved = verify(mockRepo.editLocalDrift(captureAny)).captured.single as NutritionalPlan;
    expect(saved.description, 'Typed first');
    expect(saved.onlyLogging, isTrue);
    expect(saved.endDate, isNull);
  });

  testWidgets('leaving without saving leaves the passed-in plan untouched', (
    WidgetTester tester,
  ) async {
    setTestViewSize(tester, const Size(800, 2000));
    final plan = NutritionalPlan(
      id: planUuid1,
      creationDate: DateTime(2021, 1, 1),
      startDate: DateTime(2021, 1, 1),
      endDate: DateTime(2021, 2, 10),
      description: 'untouched',
    );
    await tester.pumpWidget(createNutritionalPlanScreen(plan));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('field-description')), 'Typed');
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('field-end-date')),
        matching: find.byIcon(Icons.clear),
      ),
    );
    await tester.pumpAndSettle();

    verifyNever(mockRepo.editLocalDrift(any));
    expect(plan.description, 'untouched');
    expect(plan.onlyLogging, isFalse);
    expect(plan.endDate, DateTime(2021, 2, 10));
  });
}
