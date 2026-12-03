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

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/meal.dart';
import 'package:wger/features/nutrition/models/meal_item.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/ingredient_repository.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';

import '../../../helpers/fake_connectivity.dart';
import 'nutrition_notifier_test.mocks.dart';

@GenerateMocks([NutritionRepository, IngredientRepository])
void main() {
  // The notifier transitively touches the network status provider; keep the
  // connectivity-plus channel happy.
  installFakeConnectivity();

  final now = DateTime.now();
  late MockNutritionRepository mockRepo;
  late MockIngredientRepository mockIngredientRepo;

  ProviderContainer makeContainer() {
    return ProviderContainer.test(
      overrides: [
        nutritionRepositoryProvider.overrideWithValue(mockRepo),
        ingredientRepositoryProvider.overrideWithValue(mockIngredientRepo),
      ],
    );
  }

  /// Stubs the Drift stream with a single emission of [plans] and waits for
  /// the value to land in state
  Future<ProviderContainer> containerWithPlans(List<NutritionalPlan> plans) async {
    when(mockRepo.watchAllDrift()).thenAnswer((_) => Stream.value(plans));
    final container = makeContainer();
    // Explicit listener keeps the provider element alive while we wait for
    // the Drift-stream emission to propagate, in unit tests there is no
    // widget pump that would do this for us.
    container.listen(nutritionProvider, (_, _) {});
    await pumpEventQueue();
    return container;
  }

  /// What the repository mock hands back as the id Drift minted on insert
  const mintedUuid = 'dd000000-0000-4000-8000-000000000001';

  setUp(() {
    mockRepo = MockNutritionRepository();
    mockIngredientRepo = MockIngredientRepository();

    // Default stub: empty stream that never emits. Tests opt-in to seeded
    // plans via [containerWithPlans]; tests that exercise notifier methods
    // (addPlan / editPlan / deletePlan) keep this default so that a
    // concurrent stream emission can't overwrite their optimistic state.
    when(mockRepo.watchAllDrift()).thenAnswer((_) => const Stream.empty());

    when(mockRepo.watchAllLogsHydrated()).thenAnswer((_) => Stream.value(const []));

    // Edit + delete now go through Drift instead of REST.
    when(mockRepo.addPlanLocalDrift(any)).thenAnswer(
      (inv) async => (inv.positionalArguments.single as NutritionalPlan).copyWith(id: mintedUuid),
    );
    when(mockRepo.editLocalDrift(any)).thenAnswer((_) async => Future.value());
    when(mockRepo.deleteLocalDrift(any)).thenAnswer((_) async => Future.value());
    when(mockRepo.watchAllMealsHydrated()).thenAnswer((_) => Stream.value(const []));
    when(mockRepo.addMealLocalDrift(any)).thenAnswer(
      (inv) async => (inv.positionalArguments.single as Meal).copyWith(id: mintedUuid),
    );
    when(mockRepo.editMealLocalDrift(any)).thenAnswer((_) async => Future.value());
    when(mockRepo.deleteMealLocalDrift(any)).thenAnswer((_) async => Future.value());
    when(mockRepo.addMealItemLocalDrift(any)).thenAnswer(
      (inv) async => (inv.positionalArguments.single as MealItem).copyWith(id: mintedUuid),
    );
    when(mockRepo.editMealItemLocalDrift(any)).thenAnswer((_) async => Future.value());
    when(mockRepo.deleteMealItemLocalDrift(any)).thenAnswer((_) async => Future.value());

    when(mockIngredientRepo.getById(any)).thenAnswer((_) async => null);
  });

  const planUuid1 = 'cc000000-0000-4000-8000-000000000001';
  const planUuid2 = 'cc000000-0000-4000-8000-000000000002';
  const planUuidA = 'cc000000-0000-4000-8000-00000000000a';
  const planUuidB = 'cc000000-0000-4000-8000-00000000000b';

  group('currentPlan correctly returns the active plan', () {
    test('no plans available -> null', () async {
      final container = await containerWithPlans([]);
      expect(container.read(nutritionProvider).requireValue.currentPlan, isNull);
    });

    test('no active plan -> null', () async {
      final plans = [
        NutritionalPlan(
          id: planUuid1,
          description: 'plan 1',
          startDate: now.subtract(const Duration(days: 30)),
          endDate: now.subtract(const Duration(days: 5)),
        ),
        NutritionalPlan(
          id: planUuid2,
          description: 'plan 2',
          startDate: now.add(const Duration(days: 100)),
          endDate: now.add(const Duration(days: 50)),
        ),
      ];
      final container = await containerWithPlans(plans);
      expect(container.read(nutritionProvider).requireValue.currentPlan, isNull);
    });

    test('active plan exists -> return it', () async {
      final plan = NutritionalPlan(
        id: planUuidA,
        description: 'Active plan',
        startDate: now.subtract(const Duration(days: 10)),
        endDate: now.add(const Duration(days: 10)),
      );
      final container = await containerWithPlans([plan]);
      expect(
        container.read(nutritionProvider).requireValue.currentPlan?.id,
        equals(plan.id),
      );
    });

    test('inactive plans are ignored', () async {
      final inactivePlan = NutritionalPlan(
        id: planUuidA,
        description: 'Inactive plan',
        startDate: now.subtract(const Duration(days: 10)),
        endDate: now.subtract(const Duration(days: 5)),
      );
      final plan = NutritionalPlan(
        id: planUuidB,
        description: 'Active plan',
        startDate: now.subtract(const Duration(days: 10)),
        endDate: now.add(const Duration(days: 10)),
      );
      final container = await containerWithPlans([plan, inactivePlan]);
      expect(
        container.read(nutritionProvider).requireValue.currentPlan?.id,
        equals(plan.id),
      );
    });

    test('several active plans exists -> return newest', () async {
      final olderPlan = NutritionalPlan(
        id: planUuidA,
        description: 'Old active plan',
        startDate: now.subtract(const Duration(days: 10)),
        endDate: now.add(const Duration(days: 10)),
        creationDate: now.subtract(const Duration(days: 10)),
      );
      final newerPlan = NutritionalPlan(
        id: planUuidB,
        description: 'Newer active plan',
        startDate: now.subtract(const Duration(days: 5)),
        endDate: now.add(const Duration(days: 5)),
        creationDate: now.subtract(const Duration(days: 1)),
      );
      final container = await containerWithPlans([olderPlan, newerPlan]);
      expect(
        container.read(nutritionProvider).requireValue.currentPlan?.id,
        equals(newerPlan.id),
      );
    });
  });

  group('currentPlan on the first and the last day', () {
    // Start and end are calendar days, read back from Drift as UTC midnight
    NutritionalPlan planFrom(DateTime start, [DateTime? end]) =>
        NutritionalPlan(id: planUuidA, description: 'plan', startDate: start, endDate: end);

    NutritionalPlan? currentAt(DateTime now, NutritionalPlan plan) =>
        withClock(Clock.fixed(now), () => NutritionState(plans: [plan]).currentPlan);

    test('a plan is current from the first minute of its first day', () {
      final plan = planFrom(DateTime.utc(2026, 3, 10), DateTime.utc(2026, 3, 20));

      expect(currentAt(DateTime(2026, 3, 10, 0, 30), plan), plan);
    });

    test('a plan is current until the last minute of its last day', () {
      final plan = planFrom(DateTime.utc(2026, 3, 1), DateTime.utc(2026, 3, 10));

      expect(currentAt(DateTime(2026, 3, 10, 23, 30), plan), plan);
    });

    test('a plan is over the day after its last day', () {
      final plan = planFrom(DateTime.utc(2026, 3, 1), DateTime.utc(2026, 3, 10));

      expect(currentAt(DateTime(2026, 3, 11, 0, 30), plan), isNull);
    });

    test('a plan starting tomorrow is not current yet', () {
      final plan = planFrom(DateTime.utc(2026, 3, 11));

      expect(currentAt(DateTime(2026, 3, 10, 23, 30), plan), isNull);
    });

    test('a plan without an end stays current', () {
      final plan = planFrom(DateTime.utc(2026, 3, 1));

      expect(currentAt(DateTime(2027, 1, 1, 12), plan), plan);
    });
  });

  test('deleteLog deletes the log locally', () async {
    when(mockRepo.deleteLogLocalDrift(any)).thenAnswer((_) async {});
    final container = makeContainer();

    await container.read(nutritionProvider.notifier).deleteLog('log-1');

    verify(mockRepo.deleteLogLocalDrift('log-1')).called(1);
  });

  group('diary', () {
    setUp(() => when(mockRepo.addLogLocalDrift(any)).thenAnswer((_) async {}));

    List<LogItem> loggedItems() =>
        verify(mockRepo.addLogLocalDrift(captureAny)).captured.cast<LogItem>();

    test('logging a meal logs each of its items at the given time', () async {
      const mealUuid = 'aa000000-0000-4000-8000-000000000001';
      final meal = Meal(
        id: mealUuid,
        planId: planUuidA,
        mealItems: [
          MealItem(ingredientId: 1, amount: 100),
          MealItem(ingredientId: 2, amount: 3, weightUnitId: 7),
        ],
      );
      final eatenAt = DateTime(2026, 3, 10, 13, 15);

      await makeContainer().read(nutritionProvider.notifier).logMealToDiary(meal, eatenAt);

      expect(
        loggedItems().map(
          (l) => (l.planId, l.mealId, l.ingredientId, l.amount, l.weightUnitId, l.datetime),
        ),
        [
          (planUuidA, mealUuid, 1, 100, null, eatenAt),
          (planUuidA, mealUuid, 2, 3, 7, eatenAt),
        ],
      );
    });

    test('a single ingredient is logged now unless a time is given', () async {
      final item = MealItem(ingredientId: 1, amount: 50);
      final notifier = makeContainer().read(nutritionProvider.notifier);

      await withClock(
        Clock.fixed(DateTime(2026, 3, 10, 8)),
        () => notifier.logIngredientToDiary(item, planUuidA),
      );
      await notifier.logIngredientToDiary(item, planUuidA, DateTime(2026, 3, 9, 20), 'meal');

      expect(loggedItems().map((l) => (l.datetime, l.mealId)), [
        (DateTime(2026, 3, 10, 8), null),
        (DateTime(2026, 3, 9, 20), 'meal'),
      ]);
    });
  });

  test('build attaches meals and diary entries to their plan and meal', () async {
    const mealUuid = 'aa000000-0000-4000-8000-000000000001';
    LogItem log(String planId, String? mealId, int ingredientId) => LogItem(
      planId: planId,
      mealId: mealId,
      ingredientId: ingredientId,
      amount: 100,
      datetime: now,
    );
    final inMeal = log(planUuidA, mealUuid, 1);
    final loose = log(planUuidA, null, 2);
    final otherPlan = log(planUuidB, null, 3);
    when(
      mockRepo.watchAllMealsHydrated(),
    ).thenAnswer((_) => Stream.value([Meal(id: mealUuid, planId: planUuidA, name: 'lunch')]));
    when(
      mockRepo.watchAllLogsHydrated(),
    ).thenAnswer((_) => Stream.value([inMeal, loose, otherPlan]));

    final container = await containerWithPlans([
      NutritionalPlan(id: planUuidA, description: 'A', startDate: now),
      NutritionalPlan(id: planUuidB, description: 'B', startDate: now),
    ]);

    final plans = container.read(nutritionProvider).requireValue.plans;
    final planA = plans.firstWhere((p) => p.id == planUuidA);
    final planB = plans.firstWhere((p) => p.id == planUuidB);
    expect(planA.meals.single.id, mealUuid);
    expect(planA.meals.single.diaryEntries, [inMeal]);
    expect(planA.diaryEntries, [inMeal, loose]);
    expect(planB.meals, isEmpty);
    expect(planB.diaryEntries, [otherPlan]);
  });

  group('plan write operations', () {
    test('addPlan delegates to addPlanLocalDrift; the repository owns the UUID mint', () async {
      final toAdd = NutritionalPlan(
        id: null,
        description: 'New plan',
        startDate: now,
        creationDate: now,
      );

      final container = makeContainer();
      final result = await container.read(nutritionProvider.notifier).addPlan(toAdd);

      // Notifier doesn't mint, the repository (Drift's clientDefault) does,
      // on insert, and the notifier hands back what the repository returned
      expect(result.id, mintedUuid);
      verify(mockRepo.addPlanLocalDrift(toAdd)).called(1);
    });

    test('editPlan delegates to editLocalDrift', () async {
      final plan = NutritionalPlan(
        id: planUuid1,
        description: 'edit me',
        startDate: now,
        creationDate: now,
      );
      final container = makeContainer();

      await container.read(nutritionProvider.notifier).editPlan(plan);

      verify(mockRepo.editLocalDrift(plan)).called(1);
    });

    test('deletePlan delegates to deleteLocalDrift', () async {
      final container = makeContainer();

      await container.read(nutritionProvider.notifier).deletePlan(planUuid1);

      verify(mockRepo.deleteLocalDrift(planUuid1)).called(1);
    });
  });

  group('meal write operations', () {
    const mealUuid = 'aa000000-0000-4000-8000-000000000001';

    test('addMeal delegates to addMealLocalDrift; the repository owns the UUID mint', () async {
      final meal = Meal(planId: planUuid1, name: 'breakfast');
      final container = makeContainer();

      final saved = await container.read(nutritionProvider.notifier).addMeal(meal, planUuid2);

      // Notifier sets planId and delegates; the UUID is minted by Drift on
      // insert inside the repository
      final stored = verify(mockRepo.addMealLocalDrift(captureAny)).captured.single as Meal;
      expect(stored.planId, planUuid2);
      expect(saved.id, mintedUuid);
      expect(saved.planId, planUuid2);
    });

    test('editMeal delegates to editMealLocalDrift (PowerSync), not REST', () async {
      final meal = Meal(id: mealUuid, planId: planUuid1, name: 'breakfast');
      final container = makeContainer();

      await container.read(nutritionProvider.notifier).editMeal(meal);

      verify(mockRepo.editMealLocalDrift(meal)).called(1);
    });

    test('deleteMeal delegates to deleteMealLocalDrift', () async {
      final meal = Meal(id: mealUuid, planId: planUuid1, name: 'breakfast');
      final container = makeContainer();

      await container.read(nutritionProvider.notifier).deleteMeal(meal);

      verify(mockRepo.deleteMealLocalDrift(mealUuid)).called(1);
    });
  });

  group('meal item write operations', () {
    const mealUuid = 'aa000000-0000-4000-8000-000000000001';
    const itemUuid = 'bb000000-0000-4000-8000-000000000001';

    test(
      'addMealItem delegates to addMealItemLocalDrift; the repository owns the UUID mint',
      () async {
        final meal = Meal(id: mealUuid, planId: planUuid1, name: 'breakfast');
        final item = MealItem(ingredientId: 1, amount: 100);
        final container = makeContainer();

        final saved = await container.read(nutritionProvider.notifier).addMealItem(item, meal);

        // Notifier sets mealId and delegates; the UUID is minted by Drift on
        // insert inside the repository
        final stored =
            verify(mockRepo.addMealItemLocalDrift(captureAny)).captured.single as MealItem;
        expect(stored.mealId, mealUuid);
        expect(saved.id, mintedUuid);
        expect(saved.mealId, mealUuid);
      },
    );

    test('editMealItem delegates to editMealItemLocalDrift (PowerSync)', () async {
      final item = MealItem(id: itemUuid, mealId: mealUuid, ingredientId: 1, amount: 100);
      final container = makeContainer();

      await container.read(nutritionProvider.notifier).editMealItem(item);

      verify(mockRepo.editMealItemLocalDrift(item)).called(1);
    });

    test('deleteMealItem delegates to deleteMealItemLocalDrift', () async {
      final item = MealItem(id: itemUuid, mealId: mealUuid, ingredientId: 1, amount: 100);
      final container = makeContainer();

      await container.read(nutritionProvider.notifier).deleteMealItem(item);

      verify(mockRepo.deleteMealItemLocalDrift(itemUuid)).called(1);
    });
  });
}
