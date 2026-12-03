/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 - 2026 wger Team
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

import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/features/nutrition/models/ingredient.dart';
import 'package:wger/features/nutrition/models/ingredient_weight_unit.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/ingredient_repository.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';
import 'package:wger/features/nutrition/screens/nutritional_plan_screen.dart';
import 'package:wger/features/nutrition/widgets/forms.dart';
import 'package:wger/l10n/generated/app_localizations.dart';
import 'package:wger/l10n/localizations_delegates.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../fixtures/fixture_reader.dart';
import '../../../helpers/fake_connectivity.dart';
import 'nutritional_meal_item_form_test.mocks.dart';

@GenerateMocks([http.Client, IngredientRepository, NutritionRepository])
void main() {
  installFakeConnectivity();

  final ingredient = Ingredient(
    remoteId: '1',
    sourceName: 'Built-in testdata',
    sourceUrl: 'https://example.com/ingredient/1',
    id: 1,
    code: '123456787',
    name: 'Water',
    created: DateTime(2021, 5, 1),
    energy: 500,
    carbohydrates: 10,
    carbohydratesSugar: 2,
    protein: 5,
    fat: 20,
    fatSaturated: 7,
    fiber: 12,
    sodium: 0.5,
  );

  late MockNutritionRepository mockRepo;
  late MockIngredientRepository mockIngredientRepo;
  late ProviderContainer container;

  final client = MockClient();

  var plan1 = NutritionalPlan.empty();
  var meal1 = Meal();

  final Uri tUriRightCode = Uri.parse('https://localhost/api/v2/ingredientinfo/?code=123');
  final Uri tUriEmptyCode = Uri.parse('https://localhost/api/v2/ingredientinfo/?code="%20"');
  final Uri tUriBadCode = Uri.parse('https://localhost/api/v2/ingredientinfo/?code=222');

  when(client.get(tUriRightCode, headers: anyNamed('headers'))).thenAnswer(
    (_) => Future.value(http.Response(fixture('nutrition/ingredientinfo_right_code.json'), 200)),
  );

  when(client.get(tUriEmptyCode, headers: anyNamed('headers'))).thenAnswer(
    (_) => Future.value(http.Response(fixture('nutrition/ingredientinfo_wrong_code.json'), 200)),
  );

  when(client.get(tUriBadCode, headers: anyNamed('headers'))).thenAnswer(
    (_) => Future.value(http.Response(fixture('nutrition/ingredientinfo_wrong_code.json'), 200)),
  );

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    plan1 = getNutritionalPlan();
    meal1 = plan1.meals.first;
    final MealItem mealItem = MealItem(
      id: 'bb000000-0000-4000-8000-000000000010',
      mealId: 'aa000000-0000-4000-8000-000000000001',
      ingredientId: ingredient.id,
      amount: 2,
    );
    // Silence unused-local warning while we keep the fixture for documentation.
    // ignore: unnecessary_statements
    mealItem;

    mockRepo = MockNutritionRepository();
    mockIngredientRepo = MockIngredientRepository();

    when(
      mockIngredientRepo.searchIngredientByBarcode('123'),
    ).thenAnswer((_) => Future.value(ingredient));
    when(
      mockIngredientRepo.searchIngredientByBarcode(''),
    ).thenAnswer((_) => Future.value(null));
    when(
      mockIngredientRepo.searchIngredientByBarcode('222'),
    ).thenAnswer((_) => Future.value(null));
    when(
      mockIngredientRepo.searchIngredientServer(
        any,
        languageCode: anyNamed('languageCode'),
        searchLanguage: anyNamed('searchLanguage'),
        isVegan: anyNamed('isVegan'),
        isVegetarian: anyNamed('isVegetarian'),
        nutriscoreMax: anyNamed('nutriscoreMax'),
      ),
    ).thenAnswer(
      (_) => Future.value([ingredient1, ingredient2]),
    );

    when(mockRepo.addMealItemLocalDrift(any)).thenAnswer((_) async => Future.value());
    // Ingredient lookups go through PowerSync. Weight units now travel with
    // the Ingredient (inlined by REST or JOINed by the repository), so no
    // separate stub is needed.
    when(mockIngredientRepo.getById(any)).thenAnswer((_) async => ingredient);
    // NutritionNotifier.build() subscribes to three Drift streams (plans,
    // meals, diary entries), emit the seed plan and meals so the combined
    // stream produces a value.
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

  Widget createMealItemFormScreen(Meal meal, String code, bool test, {locale = 'en'}) {
    final key = GlobalKey<NavigatorState>();

    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorKey: key,
        home: Scaffold(
          body: Scrollable(
            viewportBuilder: (BuildContext context, ViewportOffset position) =>
                getMealItemForm(meal, const [], code, test),
          ),
        ),
        routes: {
          NutritionalPlanScreen.routeName: (ctx) => const NutritionalPlanScreen(),
        },
      ),
    );
  }

  Widget createIngredientLogFormScreen(NutritionalPlan plan, {locale = 'en'}) {
    final key = GlobalKey<NavigatorState>();

    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorKey: key,
        home: Scaffold(
          body: Scrollable(
            viewportBuilder: (BuildContext context, ViewportOffset position) =>
                getIngredientLogForm(plan),
          ),
        ),
        routes: {
          NutritionalPlanScreen.routeName: (ctx) => const NutritionalPlanScreen(),
        },
      ),
    );
  }

  testWidgets('Test the widgets on the meal item form', (WidgetTester tester) async {
    await tester.pumpWidget(createMealItemFormScreen(meal1, '', true));
    await tester.pumpAndSettle();

    expect(find.byType(TypeAheadField<Ingredient>), findsOneWidget);
    expect(find.byType(TextFormField), findsWidgets);
    expect(find.byKey(const Key('scan-button')), findsOneWidget);
    expect(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)), findsOneWidget);
    // Adding to a meal has the meal fixed, so no selector is offered
    expect(find.byKey(const Key('field-meal')), findsNothing);

    expect(meal1.mealItems.length, 2);
  });

  group('Test logging a single ingredient', () {
    Ingredient ingredientWithUnits() => Ingredient.fromJson(ingredient.toJson())
      ..weightUnits = [
        IngredientWeightUnit(
          id: 1,
          uuid: 'cc000000-0000-4000-8000-000000000001',
          ingredientId: ingredient.id,
          name: 'cup, loosely packed',
          grams: 158,
        ),
      ];

    testWidgets('the meal can be selected and is logged with the entry', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      when(mockRepo.addLogLocalDrift(any)).thenAnswer((_) async => Future.value());

      await tester.pumpWidget(createIngredientLogFormScreen(plan1));
      await tester.pumpAndSettle();

      // The plan's meals are offered, defaulting to no meal ("other logs")
      expect(find.byKey(const Key('field-meal')), findsOneWidget);
      await tester.tap(find.byKey(const Key('field-meal')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Initial Name 2').last);
      await tester.pumpAndSettle();

      final IngredientFormState formState = tester.state(find.byType(IngredientForm));
      formState.selectIngredient(ingredient, 50);
      await tester.enterText(find.byKey(const Key('field-weight')), '50');
      await mockNetworkImagesFor(() => tester.pumpAndSettle());

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      final log = verify(mockRepo.addLogLocalDrift(captureAny)).captured.single as LogItem;
      expect(log.mealId, testMealUuid2);
      expect(log.ingredientId, ingredient.id);
      expect(log.amount, 50);
    });

    testWidgets('without picking a meal the entry is logged without one', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      when(mockRepo.addLogLocalDrift(any)).thenAnswer((_) async => Future.value());

      await tester.pumpWidget(createIngredientLogFormScreen(plan1));
      await tester.pumpAndSettle();

      final IngredientFormState formState = tester.state(find.byType(IngredientForm));
      formState.selectIngredient(ingredient, 50);
      await tester.enterText(find.byKey(const Key('field-weight')), '50');
      await mockNetworkImagesFor(() => tester.pumpAndSettle());

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      final log = verify(mockRepo.addLogLocalDrift(captureAny)).captured.single as LogItem;
      expect(log.mealId, isNull);
    });

    testWidgets('weight stays editable on a phone with a long weight unit name', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final withUnits = ingredientWithUnits();

      await tester.pumpWidget(createIngredientLogFormScreen(plan1));
      await tester.pumpAndSettle();

      final IngredientFormState formState = tester.state(find.byType(IngredientForm));
      formState.selectIngredient(withUnits, 142);
      await mockNetworkImagesFor(() => tester.pumpAndSettle());

      // Tapping the field must focus the input, not open the unit menu
      await tester.tap(find.byKey(const Key('field-weight')));
      await tester.pumpAndSettle();
      final input = find.descendant(
        of: find.byKey(const Key('field-weight')),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(input).focusNode.hasFocus, isTrue);

      await tester.enterText(find.byKey(const Key('field-weight')), '80');
      await tester.pump();
      expect(formState.mealItem.amount, 80);
    });

    testWidgets('the form scrolls instead of overflowing with the keyboard open', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(createIngredientLogFormScreen(plan1));
      await tester.pumpAndSettle();
      final IngredientFormState formState = tester.state(find.byType(IngredientForm));
      formState.selectIngredient(ingredientWithUnits(), 2);
      await mockNetworkImagesFor(() => tester.pumpAndSettle());

      // A RenderFlex overflow fails the test on its own, the save button
      // must still be reachable by scrolling.
      await tester.scrollUntilVisible(
        find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)),
        100,
        scrollable: find
            .descendant(of: find.byType(IngredientForm), matching: find.byType(Scrollable))
            .first,
      );
      expect(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)).hitTestable(), findsOneWidget);
    });

    testWidgets('a unit chip sets the weight unit, the gram chip clears it', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(createIngredientLogFormScreen(plan1));
      await tester.pumpAndSettle();
      final IngredientFormState formState = tester.state(find.byType(IngredientForm));
      formState.selectIngredient(ingredientWithUnits(), 2);
      await mockNetworkImagesFor(() => tester.pumpAndSettle());

      await tester.tap(find.widgetWithText(ChoiceChip, 'cup, loosely packed (158g)'));
      await tester.pumpAndSettle();
      expect(formState.mealItem.weightUnitId, 1);
      expect(formState.mealItem.weightUnitObj?.grams, 158);
      expect(find.text('× cup, loosely packed'), findsOneWidget);
      final summary = find.byKey(const Key('macros-summary'));
      Finder inSummary(String text) => find.descendant(of: summary, matching: find.text(text));
      expect(inSummary('· 316 g'), findsOneWidget);
      expect(inSummary('1580'), findsOneWidget);
      expect(inSummary('Protein 16 g'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'g'));
      await tester.pumpAndSettle();
      expect(formState.mealItem.weightUnitId, isNull);
      expect(formState.mealItem.weightUnitObj, isNull);
      expect(inSummary('· 316 g'), findsNothing);
      expect(inSummary('10'), findsOneWidget);
    });

    testWidgets('clearing the selected ingredient brings back the search', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(createIngredientLogFormScreen(plan1));
      await tester.pumpAndSettle();
      final IngredientFormState formState = tester.state(find.byType(IngredientForm));
      formState.selectIngredient(ingredientWithUnits(), 2);
      await mockNetworkImagesFor(() => tester.pumpAndSettle());
      await tester.tap(find.widgetWithText(ChoiceChip, 'cup, loosely packed (158g)'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('selected-ingredient')), findsOneWidget);
      expect(find.byType(TypeAheadField<Ingredient>), findsNothing);

      await tester.tap(find.byKey(const Key('clear-ingredient')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('selected-ingredient')), findsNothing);
      expect(find.byType(TypeAheadField<Ingredient>), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(formState.ingredientIdController.text, isEmpty);
      expect(formState.mealItem.ingredient, isNull);
      expect(formState.mealItem.weightUnitObj, isNull);
      // The typed amount survives picking a different ingredient
      expect(formState.mealItem.amount, 2);
    });
  });

  group('Test the AlertDialogs for scanning result', () {
    // TODO: why do we need to support empty barcodes?
    testWidgets('with empty code', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '', true));

      await tester.tap(find.byKey(const Key('scan-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsOneWidget);
      expect(find.byKey(const Key('ingredient-scan-result-dialog-confirm-button')), findsNothing);
    });

    testWidgets('with correct code', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      await tester.tap(find.byKey(const Key('scan-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsOneWidget);
      expect(find.byKey(const Key('ingredient-scan-result-dialog-confirm-button')), findsOneWidget);
    });

    testWidgets('with incorrect code', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '222', true));

      await tester.tap(find.byKey(const Key('scan-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsOneWidget);
      expect(find.byKey(const Key('ingredient-scan-result-dialog-confirm-button')), findsNothing);
    });
  });

  group('Test weight formfield', () {
    testWidgets('add empty weight', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      await tester.enterText(find.byKey(const Key('field-weight')), '');
      await tester.pump();

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      expect(find.text('Please enter a value'), findsOneWidget);
    });

    testWidgets('add correct weight type', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      await tester.enterText(find.byKey(const Key('field-weight')), '2');
      await tester.pump();

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      expect(find.text('Please enter a valid number'), findsNothing);
    });
    testWidgets('add incorrect weight type', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      // The input formatter strips letters, so the only non-empty input that
      // still fails to parse is a lone separator.
      await tester.enterText(find.byKey(const Key('field-weight')), '.');
      await tester.pump();

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      expect(find.text('Please enter a valid number'), findsOneWidget);
    });

    testWidgets('typed dot is parsed correctly in a comma locale', (WidgetTester tester) async {
      // A numeric keyboard can only type '.', but in a ','-locale a raw '80.5'
      // would otherwise parse as 805. The input formatter rewrites the
      // separator so the value stays 80.5.
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true, locale: 'de'));

      final IngredientFormState formState = tester.state(find.byType(IngredientForm));

      await tester.enterText(find.byKey(const Key('field-weight')), '80.5');
      await tester.pump();

      expect(formState.mealItem.amount, closeTo(80.5, 0.001));
    });
  });

  group('Test ingredient found dialog', () {
    testWidgets('confirm found ingredient dialog', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      final IngredientFormState formState = tester.state(find.byType(IngredientForm));

      await tester.tap(find.byKey(const Key('scan-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ingredient-scan-result-dialog-confirm-button')));
      await tester.pumpAndSettle();

      expect(formState.ingredientIdController.text, '1');
    });

    testWidgets('close found ingredient dialog', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      await tester.tap(find.byKey(const Key('scan-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ingredient-scan-result-dialog-close-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsNothing);
    });
  });

  group('Test the adding a new item to meal', () {
    testWidgets('save empty ingredient', (WidgetTester tester) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      expect(find.text('Please select an ingredient'), findsOneWidget);
      expect(find.text('Please enter a value'), findsOneWidget);
    });

    testWidgets('save with typed-but-unselected ingredient is blocked, no crash', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      final IngredientFormState formState = tester.state(find.byType(IngredientForm));

      // Type a query but never pick a suggestion: the display has text while no
      // ingredient is selected (id controller empty). With a valid amount this
      // used to pass validation and crash the submit's int.parse('').
      await tester.enterText(
        find.descendant(
          of: find.byType(TypeAheadField<Ingredient>),
          matching: find.byType(TextFormField),
        ),
        'no-such-ingredient',
      );
      await tester.enterText(find.byKey(const Key('field-weight')), '50');
      await tester.pump(const Duration(seconds: 1)); // let the search debounce settle
      expect(formState.ingredientIdController.text, isEmpty);

      // Dismiss the suggestions overlay so it can't intercept the submit tap.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      expect(find.text('Please select an ingredient'), findsOneWidget);
      verifyNever(mockRepo.addMealItemLocalDrift(any));
    });

    testWidgets('save ingredient without weight', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

      await tester.tap(find.byKey(const Key('scan-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ingredient-scan-result-dialog-confirm-button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pump();

      expect(find.text('Please enter a value'), findsOneWidget);
    });

    testWidgets(
      'save complete ingredient with correct weight input type',
      (WidgetTester tester) async {
        await tester.pumpWidget(createMealItemFormScreen(meal1, '123', true));

        final IngredientFormState formState = tester.state(find.byType(IngredientForm));

        await tester.tap(find.byKey(const Key('scan-button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsOneWidget);

        await tester.tap(find.byKey(const Key('ingredient-scan-result-dialog-confirm-button')));
        await tester.pumpAndSettle();

        expect(formState.ingredientIdController.text, '1');

        await tester.enterText(find.byKey(const Key('field-weight')), '2');

        // once ID and weight are set, the macros preview renders directly from
        // the ingredient that selectIngredient stored on the form's MealItem.
        when(mockIngredientRepo.getById(1)).thenAnswer(
          (_) => Future.value(
            Ingredient.fromJson(jsonDecode(fixture('nutrition/ingredientinfo_59887.json'))),
          ),
        );
        await mockNetworkImagesFor(() => tester.pumpAndSettle());

        expect(find.byKey(const Key('ingredient-scan-result-dialog')), findsNothing);

        await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
        await tester.pump();

        expect(formState.mealItem.amount, 2);

        verify(mockRepo.addMealItemLocalDrift(any));
      },
    );
  });
}
