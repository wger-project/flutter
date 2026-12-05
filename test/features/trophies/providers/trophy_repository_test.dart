/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c)  2025 wger Team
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
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/features/trophies/providers/trophy_repository.dart';

import 'trophy_repository_test.mocks.dart';

const trophyJson = {
  'id': 1,
  'uuid': '550e8400-e29b-41d4-a716-446655440000',
  'name': 'First Steps',
  'description': 'Awarded for the first workout',
  'image': 'https://example.org/trophy.png',
  'trophy_type': 'count',
  'is_hidden': false,
  'is_progressive': true,
};

@GenerateMocks([WgerBaseProvider])
void main() {
  group('Trophy repository', () {
    test('fetches list of trophies', () async {
      // Arrange
      final mockBase = MockWgerBaseProvider();
      when(mockBase.fetchPaginated(any)).thenAnswer((_) async => [trophyJson]);
      when(
        mockBase.makeUrl(
          any,
          id: anyNamed('id'),
          objectMethod: anyNamed('objectMethod'),
          query: anyNamed('query'),
        ),
      ).thenReturn(Uri.parse('https://example.org/trophies'));
      final repository = TrophyRepository(mockBase);

      // Act
      final result = await repository.fetchTrophies();

      // Assert
      expect(result, hasLength(1));
      final trophy = result.first;
      expect(trophy.id, 1);
      expect(trophy.name, 'First Steps');
      expect(trophy.type.toString(), contains('count'));

      final urlArgs = verify(
        mockBase.makeUrl(
          captureAny,
          id: anyNamed('id'),
          objectMethod: anyNamed('objectMethod'),
          query: captureAnyNamed('query'),
        ),
      ).captured;
      expect(urlArgs, [
        'trophy',
        {'limit': '999'},
      ]);
      verify(mockBase.fetchPaginated(Uri.parse('https://example.org/trophies'))).called(1);
    });

    test('fetches list of user trophy progression', () async {
      // Arrange
      final progressionJson = {
        'trophy': trophyJson,
        'is_earned': true,
        'earned_at': '2020-01-02T15:04:05Z',
        'progress': 42.5,
        'current_value': '12.5',
        'target_value': '100',
        'progress_display': '12.5/100',
      };

      final mockBase = MockWgerBaseProvider();
      when(mockBase.fetch(any)).thenAnswer((_) async => [progressionJson]);
      when(
        mockBase.makeUrl(any, query: anyNamed('query')),
      ).thenReturn(Uri.parse('https://example.org/user_progressions'));
      final repository = TrophyRepository(mockBase);

      // Act
      final result = await repository.fetchProgression(filterQuery: {'is_earned': 'true'});

      // Assert
      expect(result, hasLength(1));
      final p = result.first;
      expect(p.isEarned, isTrue);
      expect(p.progress, 42.5);
      expect(p.currentValue, 12.5);
      expect(p.progressDisplay, '12.5/100');

      final urlArgs = verify(
        mockBase.makeUrl(captureAny, query: captureAnyNamed('query')),
      ).captured;
      expect(urlArgs, [
        'trophy/progress',
        {'is_earned': 'true'},
      ]);
      verify(mockBase.fetch(Uri.parse('https://example.org/user_progressions'))).called(1);
    });
    test('fetches the awarded trophies with the filter on top of the page size', () async {
      final mockBase = MockWgerBaseProvider();
      when(
        mockBase.fetchPaginated(any, language: anyNamed('language')),
      ).thenAnswer(
        (_) async => [
          {
            'id': 7,
            'trophy': {...trophyJson, 'trophy_type': 'pr'},
            'earned_at': '2026-03-10T17:30:00Z',
            'progress': 100,
            'is_notified': false,
            'context_data': {
              'log_id': '42',
              'date': '2026-03-10T17:30:00+00:00',
              'session_id': '9',
              'exercise_id': 1,
              'repetitions_unit_id': 1,
              'repetitions': 5.0,
              'weight_unit_id': 1,
              'weight': 100.0,
              'iteration': null,
              'one_rep_max_estimate': 116.67,
            },
          },
        ],
      );
      when(
        mockBase.makeUrl(any, query: anyNamed('query')),
      ).thenReturn(Uri.parse('https://example.org/user-trophy'));
      final repository = TrophyRepository(mockBase);

      final result = await repository.fetchUserTrophies(
        filterQuery: {'trophy__is_hidden': 'false'},
        language: 'de',
      );

      expect(result.single.id, 7);
      expect(result.single.contextData!.logId, '42');
      final urlArgs = verify(
        mockBase.makeUrl(captureAny, query: captureAnyNamed('query')),
      ).captured;
      expect(urlArgs, [
        'user-trophy',
        {'limit': '999', 'trophy__is_hidden': 'false'},
      ]);
      verify(
        mockBase.fetchPaginated(Uri.parse('https://example.org/user-trophy'), language: 'de'),
      ).called(1);
    });

    // The notifier keeps what it has on a failure, it must be able to tell one
    // from an empty answer
    group('a failed request is passed on', () {
      late MockWgerBaseProvider mockBase;
      late TrophyRepository repository;

      setUp(() {
        mockBase = MockWgerBaseProvider();
        when(
          mockBase.makeUrl(any, query: anyNamed('query')),
        ).thenReturn(Uri.parse('https://example.org/x'));
        when(
          mockBase.fetchPaginated(any, language: anyNamed('language')),
        ).thenThrow(Exception('offline'));
        when(mockBase.fetch(any, language: anyNamed('language'))).thenThrow(Exception('offline'));
        repository = TrophyRepository(mockBase);
      });

      test('trophies', () async {
        await expectLater(repository.fetchTrophies(), throwsException);
      });

      test('awarded trophies', () async {
        await expectLater(repository.fetchUserTrophies(), throwsException);
      });

      test('progression', () async {
        await expectLater(repository.fetchProgression(), throwsException);
      });
    });
  });
}
