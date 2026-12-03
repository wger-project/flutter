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
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/form_screen.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/account/models/user_profile.dart';
import 'package:wger/features/account/providers/user_profile_repository.dart';
import 'package:wger/features/measurements/providers/measurement_repository.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/ingredient_repository.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';
import 'package:wger/features/nutrition/screens/nutritional_plan_screen.dart';
import 'package:wger/features/nutrition/screens/nutritional_plans_screen.dart';
import 'package:wger/features/nutrition/widgets/forms/plan.dart';

import '../../../../test_data/body_weight.dart';
import '../../../helpers/fake_connectivity.dart';
import '../../../helpers/measurement_repository_stubs.dart';
import '../../../helpers/pump_app.dart';
import 'nutritional_plans_screen_test.mocks.dart';

@GenerateMocks([
  NutritionRepository,
  IngredientRepository,
  http.Client,
  MeasurementRepository,
  UserProfileRepository,
])
void main() {
  installFakeConnectivity();

  late MockNutritionRepository mockNutritionRepo;
  late MockIngredientRepository mockIngredientRepo;
  late MockMeasurementRepository mockMeasurementRepository;
  late MockUserProfileRepository mockUserProfileRepository;

  final testProfile = UserProfile(id: 1, weightUnitStr: 'kg');

  const planUuid1 = 'cc000000-0000-4000-8000-000000000001';
  const planUuid2 = 'cc000000-0000-4000-8000-000000000002';

  final plans = [
    NutritionalPlan(
      id: planUuid1,
      description: 'test plan 1',
      creationDate: DateTime(2021, 01, 01),
      startDate: DateTime(2021, 01, 01),
    ),
    NutritionalPlan(
      id: planUuid2,
      description: 'test plan 2',
      creationDate: DateTime(2021, 01, 10),
      startDate: DateTime(2021, 01, 10),
    ),
  ];

  setUp(() async {
    mockNutritionRepo = MockNutritionRepository();
    mockIngredientRepo = MockIngredientRepository();
    mockMeasurementRepository = MockMeasurementRepository();
    stubMeasurementReads(mockMeasurementRepository, []);
    mockUserProfileRepository = MockUserProfileRepository();

    when(
      mockUserProfileRepository.watchDrift(),
    ).thenAnswer((_) => Stream.value(testProfile));
    when(mockIngredientRepo.getById(any)).thenAnswer((_) async => null);

    when(mockNutritionRepo.watchAllDrift()).thenAnswer((_) => Stream.value(plans));
    when(mockNutritionRepo.watchAllMealsHydrated()).thenAnswer((_) => Stream.value(const []));
    when(mockNutritionRepo.watchAllLogsHydrated()).thenAnswer((_) => Stream.value(const []));
    when(mockNutritionRepo.deleteLocalDrift(any)).thenAnswer((_) async => Future.value());
  });

  Widget createHomeScreen({locale = 'en', bool isOnline = true}) {
    final container = ProviderContainer.test(
      overrides: [
        networkStatusProvider.overrideWithValue(isOnline),
        measurementRepositoryProvider.overrideWithValue(mockMeasurementRepository),
        userProfileRepositoryProvider.overrideWithValue(mockUserProfileRepository),
        nutritionRepositoryProvider.overrideWithValue(mockNutritionRepo),
        ingredientRepositoryProvider.overrideWithValue(mockIngredientRepo),
      ],
    );

    return testApp(
      const NutritionalPlansScreen(),
      container: container,
      locale: Locale(locale),
      routes: {FormScreen.routeName: (ctx) => const FormScreen()},
    );
  }

  testWidgets('Test the widgets on the nutritional plans screen', (WidgetTester tester) async {
    await tester.pumpWidget(createHomeScreen());
    // Stream-based notifier: first emission is async, settle before asserting.
    await tester.pumpAndSettle();

    expect(find.text('Nutritional plans'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.byType(ListTile), findsNWidgets(2));
  });

  testWidgets('Test deleting an item using the Delete button', (WidgetTester tester) async {
    await tester.pumpWidget(createHomeScreen());
    await tester.pumpAndSettle();

    // Delete the second plan, so a handler that always deletes the first one fails.
    final tile = find.ancestor(of: find.text('test plan 2'), matching: find.byType(ListTile));
    await tester.tap(find.descendant(of: tile, matching: find.byIcon(Icons.delete)));
    await tester.pumpAndSettle();

    // Confirmation dialog
    expect(find.byType(AlertDialog), findsOneWidget);

    // Confirm tap, the delete goes through Drift + PowerSync (not REST).
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(verify(mockNutritionRepo.deleteLocalDrift(captureAny)).captured, [planUuid2]);
  });

  testWidgets('Test the form on the nutritional plan screen', (WidgetTester tester) async {
    await tester.pumpWidget(createHomeScreen());
    await tester.pumpAndSettle();

    expect(find.byType(PlanForm), findsNothing);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(PlanForm), findsOneWidget);
  });

  testWidgets('Add-plan FAB stays enabled when offline', (WidgetTester tester) async {
    // Plan creation goes through PowerSync, so it works offline.
    await tester.pumpWidget(createHomeScreen(isOnline: false));
    await tester.pumpAndSettle();

    final fab = tester.widget<FloatingActionButton>(find.byType(FloatingActionButton));
    expect(fab.onPressed, isNotNull);

    // Tapping opens the form.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(PlanForm), findsOneWidget);
  });

  testWidgets('Delete button stays enabled when offline', (WidgetTester tester) async {
    // Plan deletion syncs through PowerSync, so it works offline.
    await tester.pumpWidget(createHomeScreen(isOnline: false));
    await tester.pumpAndSettle();

    final deleteButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.delete).first,
    );
    expect(deleteButton.onPressed, isNotNull);

    final tile = find.ancestor(of: find.text('test plan 1'), matching: find.byType(ListTile));
    await tester.tap(find.descendant(of: tile, matching: find.byIcon(Icons.delete)));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(verify(mockNutritionRepo.deleteLocalDrift(captureAny)).captured, [planUuid1]);
  });

  testWidgets('Tests the localization of dates - EN', (WidgetTester tester) async {
    await tester.pumpWidget(createHomeScreen());
    await tester.pumpAndSettle();

    expect(find.text('from 1/1/2021 (Open ended)'), findsOneWidget);
    expect(find.text('from 1/10/2021 (Open ended)'), findsOneWidget);
  });

  testWidgets('Tests the localization of dates - DE', (WidgetTester tester) async {
    await tester.pumpWidget(createHomeScreen(locale: 'de'));
    await tester.pumpAndSettle();

    expect(find.text('ab 1.1.2021 (Offenes Ende)'), findsOneWidget);
    expect(find.text('ab 10.1.2021 (Offenes Ende)'), findsOneWidget);
  });

  testWidgets('A plan with an end date shows the date range', (WidgetTester tester) async {
    when(mockNutritionRepo.watchAllDrift()).thenAnswer(
      (_) => Stream.value([
        NutritionalPlan(
          id: planUuid1,
          description: 'test plan 1',
          creationDate: DateTime(2021, 01, 01),
          startDate: DateTime(2021, 01, 01),
          endDate: DateTime(2021, 03, 31),
        ),
      ]),
    );
    await tester.pumpWidget(createHomeScreen(locale: 'de'));
    await tester.pumpAndSettle();

    expect(find.text('von 1.1.2021 bis 31.3.2021'), findsOneWidget);
  });

  testWidgets('Shows the body weight change over the plan', (WidgetTester tester) async {
    stubMeasurementReads(
      mockMeasurementRepository,
      [getBodyWeightCategory()],
      bodyWeightEntries(),
    );
    await tester.pumpWidget(createHomeScreen());
    await tester.pumpAndSettle();

    expect(find.text('Weight change: '), findsWidgets);
  });

  testWidgets('The body weight change uses the decimal separator of the locale', (
    WidgetTester tester,
  ) async {
    stubMeasurementReads(
      mockMeasurementRepository,
      [getBodyWeightCategory()],
      bodyWeightEntries(),
    );
    await tester.pumpWidget(createHomeScreen(locale: 'de'));
    await tester.pumpAndSettle();

    expect(find.textContaining(RegExp(r'^[+-]\d+,\d kg$')), findsWidgets);
    expect(find.textContaining(RegExp(r'\d\.\d kg$')), findsNothing);
  });

  /// Body weight on the first and the last day of test plan 1, the moving
  /// average runs from the first reading to the last.
  void stubWeights(double first, double last) => stubMeasurementReads(
    mockMeasurementRepository,
    [getBodyWeightCategory()],
    bodyWeightEntries([
      testWeightEntry2.copyWith(value: last),
      testWeightEntry1.copyWith(value: first),
    ]),
  );

  Color colorOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text).first).style!.color!;

  testWidgets('A weight loss shows as negative in green', (WidgetTester tester) async {
    stubWeights(82, 80);
    await tester.pumpWidget(createHomeScreen());
    await tester.pumpAndSettle();

    expect(colorOf(tester, '-2.0 kg'), Colors.green);
  });

  testWidgets('A weight gain shows with a plus in red', (WidgetTester tester) async {
    stubWeights(80, 82);
    await tester.pumpWidget(createHomeScreen());
    await tester.pumpAndSettle();

    expect(colorOf(tester, '+2.0 kg'), Colors.red);
  });

  testWidgets('An unchanged weight shows as zero in grey', (WidgetTester tester) async {
    stubWeights(80, 80);
    await tester.pumpWidget(createHomeScreen());
    await tester.pumpAndSettle();

    expect(colorOf(tester, '0 kg'), Colors.grey);
  });

  testWidgets('Tapping a plan opens it', (WidgetTester tester) async {
    Object? openedWith;
    final container = ProviderContainer.test(
      overrides: [
        networkStatusProvider.overrideWithValue(true),
        measurementRepositoryProvider.overrideWithValue(mockMeasurementRepository),
        userProfileRepositoryProvider.overrideWithValue(mockUserProfileRepository),
        nutritionRepositoryProvider.overrideWithValue(mockNutritionRepo),
        ingredientRepositoryProvider.overrideWithValue(mockIngredientRepo),
      ],
    );
    await tester.pumpWidget(
      testApp(
        const NutritionalPlansScreen(),
        container: container,
        locale: const Locale('en'),
        routes: {
          NutritionalPlanScreen.routeName: (context) {
            openedWith = ModalRoute.of(context)!.settings.arguments;
            return const Text('plan page');
          },
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('test plan 2'));
    await tester.pumpAndSettle();

    expect(find.text('plan page'), findsOneWidget);
    expect(openedWith, planUuid2);
  });
}
