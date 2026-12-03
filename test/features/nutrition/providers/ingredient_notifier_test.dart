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

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/search_options.dart';
import 'package:wger/features/nutrition/models/ingredient.dart';
import 'package:wger/features/nutrition/models/ingredient_filters.dart';
import 'package:wger/features/nutrition/providers/ingredient_filters_notifier.dart';
import 'package:wger/features/nutrition/providers/ingredient_notifier.dart';
import 'package:wger/features/nutrition/providers/ingredient_repository.dart';

import 'ingredient_notifier_test.mocks.dart';

@GenerateMocks([IngredientRepository])
void main() {
  late MockIngredientRepository mockRepo;

  setUp(() {
    mockRepo = MockIngredientRepository();
  });

  ProviderContainer makeContainer() {
    return ProviderContainer.test(
      overrides: [
        ingredientRepositoryProvider.overrideWithValue(mockRepo),
      ],
    );
  }

  Ingredient makeIngredient(int id, String name) {
    return Ingredient(
      id: id,
      languageId: 2,
      name: name,
      created: DateTime.utc(2024),
      energy: 100,
      carbohydrates: 10,
      protein: 5,
      fat: 5,
      remoteId: null,
      sourceName: null,
      sourceUrl: null,
      code: null,
    );
  }

  group('allLocalIngredientsProvider', () {
    test('emits the repository stream', () async {
      final apple = makeIngredient(1, 'Apple');
      when(
        mockRepo.watchAllDrift(filters: anyNamed('filters')),
      ).thenAnswer((_) => Stream.value([apple]));

      final container = makeContainer();
      // Explicit listen() keeps the autoDispose provider alive long enough
      // for the stream's first event to land.
      container.listen(allLocalIngredientsProvider, (_, _) {});
      await pumpEventQueue();
      final result = container.read(allLocalIngredientsProvider).requireValue;

      expect(result.single.id, 1);
      verify(mockRepo.watchAllDrift(filters: anyNamed('filters'))).called(1);
    });

    test('forwards the current filter state to the repository', () async {
      when(
        mockRepo.watchAllDrift(filters: anyNamed('filters')),
      ).thenAnswer((_) => Stream.value(const []));

      // Override the sync filter view directly so we don't have to spin up
      // SharedPreferences just to flip one bool.
      final container = ProviderContainer.test(
        overrides: [
          ingredientRepositoryProvider.overrideWithValue(mockRepo),
          ingredientFiltersSyncProvider.overrideWithValue(
            const IngredientFilters(isVegan: true),
          ),
        ],
      );

      container.listen(allLocalIngredientsProvider, (_, _) {});
      await pumpEventQueue();

      final captured =
          verify(
                mockRepo.watchAllDrift(filters: captureAnyNamed('filters')),
              ).captured.single
              as IngredientFilters;
      expect(captured.isVegan, isTrue);
    });
  });

  group('single ingredient', () {
    test('ingredientById looks up the ingredient with that id', () async {
      final apple = makeIngredient(7, 'Apple');
      when(mockRepo.getById(7)).thenAnswer((_) async => apple);

      expect(await makeContainer().read(ingredientByIdProvider(7).future), apple);
    });

    test('ingredientByIdStream follows the ingredient with that id', () async {
      final apple = makeIngredient(7, 'Apple');
      final renamed = makeIngredient(7, 'Green apple');
      when(mockRepo.watchById(7)).thenAnswer((_) => Stream.fromIterable([null, apple, renamed]));

      final container = makeContainer();
      final seen = <String?>[];
      container.listen(
        ingredientByIdStreamProvider(7),
        (_, next) => next.whenData((i) => seen.add(i?.name)),
        fireImmediately: true,
      );
      await pumpEventQueue();

      expect(seen, [null, 'Apple', 'Green apple']);
    });
  });

  group('searchedIngredientsProvider', () {
    const debounce = Duration(milliseconds: 350);

    void stubSearch() {
      when(
        mockRepo.search(
          any,
          isOnline: anyNamed('isOnline'),
          searchLanguage: anyNamed('searchLanguage'),
          isVegan: anyNamed('isVegan'),
          isVegetarian: anyNamed('isVegetarian'),
          nutriscoreMax: anyNamed('nutriscoreMax'),
        ),
      ).thenAnswer((inv) async => [makeIngredient(1, inv.positionalArguments.first as String)]);
    }

    ProviderContainer makeSearchContainer({
      required bool isOnline,
      IngredientFilters filters = const IngredientFilters(searchTerm: 'apple'),
    }) {
      return ProviderContainer.test(
        overrides: [
          ingredientRepositoryProvider.overrideWithValue(mockRepo),
          networkStatusProvider.overrideWithValue(isOnline),
          _testFiltersProvider.overrideWith(() => _TestFilters(filters)),
          ingredientFiltersSyncProvider.overrideWith((ref) => ref.watch(_testFiltersProvider)),
        ],
      );
    }

    test('searches with the filter state once the debounce window elapsed', () {
      fakeAsync((async) {
        stubSearch();
        final container = makeSearchContainer(
          isOnline: true,
          filters: const IngredientFilters(
            searchTerm: 'banana',
            searchLanguage: SearchLanguage.all,
            isVegan: true,
            nutriscoreMax: NutriScore.b,
          ),
        );
        container.listen(searchedIngredientsProvider, (_, _) {});

        async.elapse(debounce - const Duration(milliseconds: 1));
        verifyNever(
          mockRepo.search(
            any,
            isOnline: anyNamed('isOnline'),
            searchLanguage: anyNamed('searchLanguage'),
            isVegan: anyNamed('isVegan'),
            isVegetarian: anyNamed('isVegetarian'),
            nutriscoreMax: anyNamed('nutriscoreMax'),
          ),
        );

        async.elapse(const Duration(milliseconds: 1));
        verify(
          mockRepo.search(
            'banana',
            isOnline: true,
            searchLanguage: SearchLanguage.all,
            isVegan: true,
            isVegetarian: false,
            nutriscoreMax: NutriScore.b,
          ),
        ).called(1);
        expect(container.read(searchedIngredientsProvider).requireValue.single.name, 'banana');
      });
    });

    test('searches offline when the network is down', () {
      fakeAsync((async) {
        stubSearch();
        final container = makeSearchContainer(isOnline: false);
        container.listen(searchedIngredientsProvider, (_, _) {});

        async.elapse(debounce);

        final isOnline = verify(
          mockRepo.search(
            'apple',
            isOnline: captureAnyNamed('isOnline'),
            searchLanguage: anyNamed('searchLanguage'),
            isVegan: anyNamed('isVegan'),
            isVegetarian: anyNamed('isVegetarian'),
            nutriscoreMax: anyNamed('nutriscoreMax'),
          ),
        ).captured.single;
        expect(isOnline, isFalse);
      });
    });

    test('a filter change within the debounce window cancels the pending search', () {
      fakeAsync((async) {
        stubSearch();
        final container = makeSearchContainer(
          isOnline: true,
          filters: const IngredientFilters(searchTerm: 'ap'),
        );
        container.listen(searchedIngredientsProvider, (_, _) {});

        async.elapse(const Duration(milliseconds: 200));
        container
            .read(_testFiltersProvider.notifier)
            .set(const IngredientFilters(searchTerm: 'apple'));
        async.elapse(debounce);

        final terms = verify(
          mockRepo.search(
            captureAny,
            isOnline: anyNamed('isOnline'),
            searchLanguage: anyNamed('searchLanguage'),
            isVegan: anyNamed('isVegan'),
            isVegetarian: anyNamed('isVegetarian'),
            nutriscoreMax: anyNamed('nutriscoreMax'),
          ),
        ).captured;
        expect(terms, ['apple']);
        expect(container.read(searchedIngredientsProvider).requireValue.single.name, 'apple');
      });
    });
  });
}

/// Holds the filter state so a test can change it while a search is pending.
final _testFiltersProvider = NotifierProvider<_TestFilters, IngredientFilters>(
  () => _TestFilters(const IngredientFilters()),
);

class _TestFilters extends Notifier<IngredientFilters> {
  _TestFilters(this._initial);

  final IngredientFilters _initial;

  @override
  IngredientFilters build() => _initial;

  void set(IngredientFilters filters) => state = filters;
}
