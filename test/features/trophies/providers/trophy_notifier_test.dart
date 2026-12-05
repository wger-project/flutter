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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/trophies/providers/trophy_notifier.dart';
import 'package:wger/features/trophies/providers/trophy_repository.dart';

import '../../../../test_data/trophies.dart';
import '../../../helpers/fake_connectivity.dart';
import 'trophy_notifier_test.mocks.dart';

/// A [NetworkStatus] the test switches by hand, without any probing
class _Network extends NetworkStatus {
  _Network(this._initial);

  final bool _initial;

  @override
  bool build() => _initial;

  void set(bool online) => state = online;
}

@GenerateMocks([TrophyRepository])
void main() {
  // The notifier listens to networkStatusProvider, which reaches the
  // connectivity platform when it builds.
  installFakeConnectivity();

  late MockTrophyRepository repo;

  setUp(() {
    repo = MockTrophyRepository();
    when(repo.fetchTrophies(language: anyNamed('language'))).thenAnswer(
      (_) async => getTestTrophies(),
    );
    when(
      repo.fetchUserTrophies(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenAnswer((_) async => getUserTrophies());
    when(
      repo.fetchProgression(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenAnswer((_) async => getUserTrophyProgression());
  });

  ProviderContainer makeContainer({bool online = true}) => ProviderContainer.test(
    overrides: [
      trophyRepositoryProvider.overrideWithValue(repo),
      networkStatusProvider.overrideWith(() => _Network(online)),
    ],
  );

  void verifyLoads(int times) {
    verify(repo.fetchTrophies(language: anyNamed('language'))).called(times);
    verify(
      repo.fetchUserTrophies(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).called(times);
    verify(
      repo.fetchProgression(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).called(times);
  }

  test('the deferred reachability read survives an invalidation', () async {
    // The reachability read is deferred into a microtask so it cannot flush
    // a dirty provider chain mid-build. The post-login flow invalidates this
    // provider, so that microtask can fire on a dead ref and must not touch
    // it then.
    final container = ProviderContainer.test();
    container.read(trophyStateProvider);
    container.dispose();

    // The old notifier's microtask runs here; an unguarded ref.read would
    // surface as an uncaught UnmountedRefException and fail the test.
    await pumpEventQueue();
  });

  test('online, everything is loaded right away', () async {
    final container = makeContainer();
    container.read(trophyStateProvider);
    await pumpEventQueue();

    final state = container.read(trophyStateProvider);
    expect(state.trophies.map((t) => t.name), ['New Year, New Me', 'Unstoppable']);
    expect(state.userTrophies.map((t) => t.id), [4]);
    expect(state.trophyProgression.map((t) => t.trophy.id), [1, 2]);
    verifyLoads(1);
  });

  test('hidden trophies are left out of the awarded ones', () async {
    final container = makeContainer();
    container.read(trophyStateProvider);
    await pumpEventQueue();

    final query = verify(
      repo.fetchUserTrophies(
        filterQuery: captureAnyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).captured.single;
    expect(query, {'trophy__is_hidden': 'false'});
  });

  test('offline nothing is loaded, a reconnect loads everything', () async {
    final container = makeContainer(online: false);
    container.read(trophyStateProvider);
    await pumpEventQueue();
    verifyZeroInteractions(repo);

    (container.read(networkStatusProvider.notifier) as _Network).set(true);
    await pumpEventQueue();

    verifyLoads(1);
    expect(container.read(trophyStateProvider).userTrophies, hasLength(1));
  });

  test('going offline loads nothing, coming back loads again', () async {
    final container = makeContainer();
    container.read(trophyStateProvider);
    await pumpEventQueue();
    verifyLoads(1);

    final network = container.read(networkStatusProvider.notifier) as _Network;
    network.set(false);
    await pumpEventQueue();
    verifyNoMoreInteractions(repo);

    network.set(true);
    await pumpEventQueue();
    verifyLoads(1);
  });

  test('a failed load is not an uncaught error and keeps the rest', () async {
    when(repo.fetchTrophies(language: anyNamed('language'))).thenThrow(Exception('boom'));
    final container = makeContainer();
    container.read(trophyStateProvider);
    await pumpEventQueue();

    final state = container.read(trophyStateProvider);
    expect(state.trophies, isEmpty);
    expect(state.userTrophies, hasLength(1));
    expect(state.trophyProgression, hasLength(2));
  });

  test('a failed reload keeps what was loaded and does not throw', () async {
    final container = makeContainer();
    container.read(trophyStateProvider);
    await pumpEventQueue();
    final notifier = container.read(trophyStateProvider.notifier);

    when(repo.fetchTrophies(language: anyNamed('language'))).thenThrow(Exception('offline'));
    when(
      repo.fetchUserTrophies(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenThrow(Exception('offline'));
    when(
      repo.fetchProgression(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenThrow(Exception('offline'));

    // The routine logs and the gym mode summary call these directly
    expect((await notifier.fetchTrophies()).map((t) => t.id), [1, 2]);
    expect((await notifier.fetchUserTrophies()).map((t) => t.id), [4]);
    expect((await notifier.fetchTrophyProgression()).map((t) => t.trophy.id), [1, 2]);

    final state = container.read(trophyStateProvider);
    expect(state.trophies.map((t) => t.id), [1, 2]);
    expect(state.userTrophies.map((t) => t.id), [4]);
    expect(state.trophyProgression.map((t) => t.trophy.id), [1, 2]);
  });

  test('fetchAll passes the language on', () async {
    final container = makeContainer(online: false);
    await container.read(trophyStateProvider.notifier).fetchAll(language: 'de');

    verify(repo.fetchTrophies(language: 'de')).called(1);
    verify(
      repo.fetchUserTrophies(filterQuery: anyNamed('filterQuery'), language: 'de'),
    ).called(1);
    verify(repo.fetchProgression(filterQuery: anyNamed('filterQuery'), language: 'de')).called(1);
  });

  test('personal records are split from the other trophies', () {
    final pr = getTestPrUserTrophy();
    final state = TrophyState(userTrophies: [...getUserTrophies(), pr]);

    expect(state.prTrophies, [pr]);
    expect(state.nonPrTrophies.map((t) => t.id), [4]);
  });
}
