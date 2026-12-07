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

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/search_options.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/models/exercise_filters.dart';
import 'package:wger/features/exercises/providers/exercise_repository.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';

import '../../../../test_data/exercises.dart';
import 'exercises_notifier_test.mocks.dart';

@GenerateMocks([ExerciseRepository])
void main() {
  final exercises = [testBenchPress, testCrunches, testDeadLift, testCurls, testSquats];
  late MockExerciseRepository mockRepo;

  setUp(() {
    mockRepo = MockExerciseRepository();
    when(mockRepo.watchAllDrift()).thenAnswer((_) => Stream.value(ExerciseState(exercises)));
  });

  Future<ProviderContainer> primedContainer({bool isOnline = true}) async {
    final container = ProviderContainer.test(
      overrides: [
        exerciseRepositoryProvider.overrideWithValue(mockRepo),
        networkStatusProvider.overrideWithValue(isOnline),
      ],
    );
    container.listen(exercisesProvider, (_, _) {});
    await pumpEventQueue();
    return container;
  }

  group('ExerciseState', () {
    // Two exercises share the 'chest' variationGroup, one is in 'legs', and
    // testCrunches has no variationGroup at all (so it should be excluded
    // from all variation lookups).
    const benchPress = Exercise(
      id: 100,
      uuid: 'bench-uuid',
      category: testCategoryArms,
      variationGroup: 'chest',
    );
    const inclineBench = Exercise(
      id: 101,
      uuid: 'incline-uuid',
      category: testCategoryArms,
      variationGroup: 'chest',
    );
    const squat = Exercise(
      id: 200,
      uuid: 'squat-uuid',
      category: testCategoryLegs,
      variationGroup: 'legs',
    );
    final variationExercises = [benchPress, inclineBench, squat, testCrunches];
    final emptyState = ExerciseState(const []);

    test('getById returns the matching exercise', () {
      final s = ExerciseState(exercises);

      expect(s.getById(testDeadLift.id).id, testDeadLift.id);
    });

    test('getById throws when no exercise matches', () {
      expect(() => emptyState.getById(999), throwsStateError);
    });

    test('getByIdOrNull returns the matching exercise', () {
      final s = ExerciseState(exercises);

      expect(s.getByIdOrNull(testDeadLift.id)?.id, testDeadLift.id);
    });

    test('getByIdOrNull returns null when no exercise matches', () {
      expect(emptyState.getByIdOrNull(999), isNull);
    });

    test('getByVariation buckets exercises that share a variationGroup', () {
      final s = ExerciseState(variationExercises);

      final buckets = s.getByVariation();

      expect(buckets.keys.toSet(), {'chest', 'legs'});
      expect(buckets['chest']!.map((e) => e.id).toSet(), {benchPress.id, inclineBench.id});
      expect(buckets['legs']!.map((e) => e.id).toList(), [squat.id]);
    });

    test('getByVariation returns empty when no exercise has a variationGroup', () {
      final s = ExerciseState([testCrunches]);

      expect(s.getByVariation(), isEmpty);
    });

    test('findByVariationGroup returns empty when called with null', () {
      final s = ExerciseState(variationExercises);

      expect(s.findByVariationGroup(null), isEmpty);
    });

    test('findByVariationGroup returns all exercises in the group', () {
      final s = ExerciseState(variationExercises);

      final result = s.findByVariationGroup('chest');

      expect(result.map((e) => e.id).toSet(), {benchPress.id, inclineBench.id});
    });

    test('findByVariationGroup excludes the given exercise id', () {
      final s = ExerciseState(variationExercises);

      final result = s.findByVariationGroup('chest', exerciseIdToExclude: benchPress.id);

      expect(result.map((e) => e.id).toList(), [inclineBench.id]);
    });

    test('findByVariationGroup returns empty for a group with no members', () {
      final s = ExerciseState(variationExercises);

      expect(s.findByVariationGroup('non-existent'), isEmpty);
    });
  });

  group('searchExercise', () {
    test('returns empty for an empty term, regardless of network state', () async {
      final online = await primedContainer(isOnline: true);
      final offline = await primedContainer(isOnline: false);

      expect(await online.read(exercisesProvider.notifier).searchExercise(''), isEmpty);
      expect(await offline.read(exercisesProvider.notifier).searchExercise(''), isEmpty);
      verifyNever(mockRepo.searchExerciseServer(any));
    });

    test('online: hits the server search and hydrates ids against the snapshot', () async {
      when(
        mockRepo.searchExerciseServer(
          any,
          languageCode: anyNamed('languageCode'),
          searchEnglish: anyNamed('searchEnglish'),
        ),
      ).thenAnswer((_) async => [testCrunches.id, testSquats.id]);
      final container = await primedContainer(isOnline: true);

      final result = await container.read(exercisesProvider.notifier).searchExercise('foo');

      expect(result.map((e) => e.id).toSet(), {testCrunches.id, testSquats.id});
      verify(
        mockRepo.searchExerciseServer('foo', languageCode: 'en', searchEnglish: false),
      ).called(1);
    });

    test('online: ids that are not in the snapshot get dropped', () async {
      when(
        mockRepo.searchExerciseServer(
          any,
          languageCode: anyNamed('languageCode'),
          searchEnglish: anyNamed('searchEnglish'),
        ),
      ).thenAnswer((_) async => [9999]);
      final container = await primedContainer(isOnline: true);

      final result = await container.read(exercisesProvider.notifier).searchExercise('foo');

      expect(result, isEmpty);
    });

    test('offline: searches the in-memory snapshot by translation name', () async {
      final container = await primedContainer(isOnline: false);

      final result = await container.read(exercisesProvider.notifier).searchExercise('dead');

      expect(result.map((e) => e.id).toList(), [testDeadLift.id]);
      verifyNever(mockRepo.searchExerciseServer(any));
    });

    test('offline: search is case-insensitive', () async {
      final container = await primedContainer(isOnline: false);

      final result = await container.read(exercisesProvider.notifier).searchExercise('DEAD');

      expect(result.map((e) => e.id).toList(), [testDeadLift.id]);
    });

    test('online: a network error falls back to the local snapshot', () async {
      // The cached "online" may be stale, so the failing server search must
      // degrade to the local catalogue instead of surfacing an error.
      when(
        mockRepo.searchExerciseServer(
          any,
          languageCode: anyNamed('languageCode'),
          searchEnglish: anyNamed('searchEnglish'),
        ),
      ).thenThrow(const SocketException('no route to host'));
      final container = await primedContainer(isOnline: true);

      final result = await container.read(exercisesProvider.notifier).searchExercise('dead');

      expect(result.map((e) => e.id).toList(), [testDeadLift.id]);
    });

    test('online: an error that is not about the network still surfaces', () async {
      when(
        mockRepo.searchExerciseServer(
          any,
          languageCode: anyNamed('languageCode'),
          searchEnglish: anyNamed('searchEnglish'),
        ),
      ).thenThrow(StateError('broken response'));
      final container = await primedContainer(isOnline: true);

      await expectLater(
        container.read(exercisesProvider.notifier).searchExercise('dead'),
        throwsStateError,
      );
    });

    test('offline: searchEnglish also matches the English name', () async {
      // Bench press has its own German name ("Bankdrücken"), so "bench" only
      // finds it through the English translation
      final container = await primedContainer(isOnline: false);
      final notifier = container.read(exercisesProvider.notifier);

      expect(await notifier.searchExercise('bench', languageCode: 'de'), isEmpty);
      expect(
        (await notifier.searchExercise(
          'bench',
          languageCode: 'de',
          searchEnglish: true,
        )).map((e) => e.id).toList(),
        [testBenchPress.id],
      );
    });
  });

  group('searchExerciseWithSearchMode', () {
    // The variant the exercise autocompleter uses. Online it hands the options
    // to the backend, offline it has to apply them itself.
    void stubServer(List<int> ids) => when(
      mockRepo.searchExerciseServerWithSearchMode(
        any,
        languageCode: anyNamed('languageCode'),
        searchLanguage: anyNamed('searchLanguage'),
        searchMode: anyNamed('searchMode'),
        categories: anyNamed('categories'),
      ),
    ).thenAnswer((_) async => ids);

    test('returns empty for a single character, without asking the server', () async {
      final container = await primedContainer();

      expect(
        await container.read(exercisesProvider.notifier).searchExerciseWithSearchMode('a'),
        isEmpty,
      );
      verifyNever(
        mockRepo.searchExerciseServerWithSearchMode(
          any,
          languageCode: anyNamed('languageCode'),
          searchLanguage: anyNamed('searchLanguage'),
          searchMode: anyNamed('searchMode'),
          categories: anyNamed('categories'),
        ),
      );
    });

    test('online: passes the options through and hydrates the returned ids', () async {
      stubServer([testSquats.id]);
      final container = await primedContainer();

      final result = await container
          .read(exercisesProvider.notifier)
          .searchExerciseWithSearchMode(
            'squats',
            searchLanguage: SearchLanguage.all,
            searchMode: ExerciseSearchMode.exact,
          );

      expect(result.map((e) => e.id).toList(), [testSquats.id]);
      verify(
        mockRepo.searchExerciseServerWithSearchMode(
          'squats',
          languageCode: anyNamed('languageCode'),
          searchLanguage: SearchLanguage.all,
          searchMode: ExerciseSearchMode.exact,
          categories: anyNamed('categories'),
        ),
      ).called(1);
    });

    test('online: a network error falls back through the local post-filters', () async {
      // The options the backend would have applied have to be applied here
      // too, so the fallback has to run the filtering path, not just the
      // substring search.
      when(
        mockRepo.searchExerciseServerWithSearchMode(
          any,
          languageCode: anyNamed('languageCode'),
          searchLanguage: anyNamed('searchLanguage'),
          searchMode: anyNamed('searchMode'),
          categories: anyNamed('categories'),
        ),
      ).thenThrow(const SocketException('no route to host'));
      final container = await primedContainer();
      final notifier = container.read(exercisesProvider.notifier);

      expect(
        (await notifier.searchExerciseWithSearchMode(
          'squats',
          searchMode: ExerciseSearchMode.exact,
        )).map((e) => e.id),
        [testSquats.id],
      );
      expect(
        await notifier.searchExerciseWithSearchMode(
          'squa',
          searchMode: ExerciseSearchMode.exact,
        ),
        isEmpty,
        reason: 'the exact-mode filter has to survive the fallback',
      );
    });

    test('offline: exact mode only matches a full name', () async {
      final container = await primedContainer(isOnline: false);
      final notifier = container.read(exercisesProvider.notifier);

      expect(
        await notifier.searchExerciseWithSearchMode(
          'squa',
          searchMode: ExerciseSearchMode.exact,
        ),
        isEmpty,
      );
      expect(
        (await notifier.searchExerciseWithSearchMode(
          'squats',
          searchMode: ExerciseSearchMode.exact,
        )).map((e) => e.id),
        [testSquats.id],
      );
    });

    test('offline: fulltext mode still matches a substring', () async {
      final container = await primedContainer(isOnline: false);

      final result = await container
          .read(exercisesProvider.notifier)
          .searchExerciseWithSearchMode('squa');

      expect(result.map((e) => e.id), [testSquats.id]);
    });

    test('offline: the category filter is applied after the search', () async {
      final container = await primedContainer(isOnline: false);
      final notifier = container.read(exercisesProvider.notifier);

      expect(
        await notifier.searchExerciseWithSearchMode(
          'squats',
          categories: {testCategoryArms},
        ),
        isEmpty,
        reason: 'squats are in the abs category',
      );
      expect(
        (await notifier.searchExerciseWithSearchMode(
          'squats',
          categories: {testCategoryAbs},
        )).map((e) => e.id),
        [testSquats.id],
      );
    });
  });
}
