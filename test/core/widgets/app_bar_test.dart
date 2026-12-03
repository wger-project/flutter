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
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/network/auth_notifier.dart';
import 'package:wger/core/network/auth_state.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/network/wger_base.dart';
import 'package:wger/core/widgets/app_bar.dart';
import 'package:wger/core/widgets/sync_status_dialog.dart';
import 'package:wger/database/powersync/powersync.dart'
    show pendingUploadCountProvider, syncStatus, syncWatchdogProvider;
import 'package:wger/features/account/models/account.dart';
import 'package:wger/features/account/providers/account_notifier.dart';
import 'package:wger/features/account/providers/account_repository.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';
import 'package:wger/powersync/sync_watchdog.dart';

import '../../helpers/fake_auth_notifier.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/sync_status.dart';
import 'app_bar_test.mocks.dart';

/// A [NetworkStatus] resolving to a fixed value, recording the re-probes the
/// reconnect action asks for.
class _FakeNetworkStatus extends NetworkStatus {
  _FakeNetworkStatus(this._online);

  final bool _online;
  final checks = <bool>[];

  @override
  bool build() => _online;

  // The fake makes no request, so the timeout has nothing to apply to.
  @override
  Future<bool> check({
    Duration timeout = Duration.zero,
    bool optimistic = false,
  }) async {
    checks.add(optimistic);
    return _online;
  }
}

/// Records the logouts instead of resetting a real session.
class _RecordingAuthNotifier extends FakeAuthNotifier {
  _RecordingAuthNotifier() : super(const AuthState(status: AuthStatus.loggedIn));

  int logouts = 0;

  @override
  Future<void> logout() async => logouts++;
}

@GenerateMocks([AccountRepository])
void main() {
  final i18n = AppLocalizationsEn();

  late _FakeNetworkStatus networkStatus;
  late SyncStreamWatchdog watchdog;

  setUp(() => networkStatus = _FakeNetworkStatus(false));

  /// Renders the app bar with the current [networkStatus] fake, and opens the
  /// sync dialog through the [icon] the bar is expected to show.
  Future<void> pumpAppBar(
    WidgetTester tester, {
    IconData icon = Icons.cloud_off,
    bool adapterAvailable = true,
  }) async {
    watchdog = SyncStreamWatchdog();
    addTearDown(watchdog.dispose);

    await pumpApp(
      tester,
      const Scaffold(appBar: MainAppBar('Test')),
      overrides: [
        networkStatusProvider.overrideWith(() => networkStatus),
        networkAdapterAvailableProvider.overrideWithValue(adapterAvailable),
        wgerBaseProvider.overrideWithValue(WgerBaseProvider(serverUrl: 'https://wger.example')),
        syncStatus.overrideWithValue(buildSyncStatus()),
        syncWatchdogProvider.overrideWithValue(watchdog),
        pendingUploadCountProvider.overrideWith((ref) => const Stream<int>.empty()),
      ],
      locale: const Locale('en'),
    );

    await tester.tap(find.byIcon(icon));
    await tester.pumpAndSettle();
  }

  testWidgets('offers the reconnect action while the status says offline', (tester) async {
    // The status is exactly what the user is trying to override here, so
    // gating the button on it would lock them out.
    await pumpAppBar(tester);

    expect(find.text(i18n.syncStatusReconnect), findsOneWidget);
  });

  testWidgets('a disconnected sync engine on a working network reads as connecting', (
    tester,
  ) async {
    // cloud_off here would say "broken" for what is just the retry loop
    // working, which is how a three second reconnect looked like an outage.
    networkStatus = _FakeNetworkStatus(true);

    await pumpAppBar(tester, icon: Icons.cloud_queue);

    expect(find.text(i18n.syncStatusConnecting), findsOneWidget);
  });

  testWidgets('re-probes the network when reconnect is tapped', (tester) async {
    await pumpAppBar(tester);

    await tester.tap(find.text(i18n.syncStatusReconnect));
    await tester.pumpAndSettle();

    expect(networkStatus.checks, [true]);
  });

  testWidgets('hides the reconnect action while there is no adapter', (tester) async {
    // The reachability status may be wrong, the adapter is a platform fact:
    // without one there is no transport a reconnect could possibly use.
    await pumpAppBar(tester, adapterAvailable: false);

    expect(find.text(i18n.syncStatusReconnect), findsNothing);
  });

  testWidgets('sync icon snapshots its providers at tap time and opens the dialog', (tester) async {
    // Companion to a production crash: reading a dirty provider from the
    // route builder forced a mid-build refresh. The exact race needs a
    // dependency flip in the same frame and is not deterministically
    // reproducible here; this pins the tap-time wiring of the fixed path.
    watchdog = SyncStreamWatchdog();
    addTearDown(watchdog.dispose);
    final container = ProviderContainer.test(
      overrides: [
        networkStatusProvider.overrideWithValue(true),
        networkAdapterAvailableProvider.overrideWithValue(true),
        wgerBaseProvider.overrideWithValue(WgerBaseProvider(serverUrl: 'https://wger.example')),
        syncStatus.overrideWithValue(buildSyncStatus(connected: true)),
        syncWatchdogProvider.overrideWithValue(watchdog),
        pendingUploadCountProvider.overrideWith((ref) => Stream.value(0)),
      ],
    );

    await pumpApp(
      tester,
      const Scaffold(appBar: MainAppBar('Test')),
      container: container,
      locale: const Locale('en'),
    );

    // Dirty the provider the dialog reads, without pumping a frame, so the
    // flush happens on the tap itself.
    container.invalidate(wgerBaseProvider);

    await tester.tap(find.byIcon(Icons.cloud_done_outlined));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SyncStatusDialog), findsOneWidget);
  });

  group('MainSettingsDialog', () {
    const account = Account(
      username: 'alice',
      email: 'alice@example.com',
      emailVerified: true,
      isTrustworthy: true,
    );

    late _RecordingAuthNotifier auth;
    late ProviderContainer container;

    /// Opens the dialog from a page pushed above the start route, so the
    /// logout's way back to '/' is visible.
    Future<void> pumpDialog(WidgetTester tester, {bool online = true}) async {
      auth = _RecordingAuthNotifier();
      final accountRepo = MockAccountRepository();
      when(accountRepo.fetchAccount()).thenAnswer((_) async => account);
      container = ProviderContainer.test(
        overrides: [
          authProvider.overrideWith(() => auth),
          accountRepositoryProvider.overrideWithValue(accountRepo),
          networkStatusProvider.overrideWithValue(online),
        ],
      );

      await pumpApp(
        tester,
        null,
        container: container,
        routes: {
          '/': (_) => const Text('start page'),
          '/page': (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const MainSettingsDialog(),
              ),
              child: const Text('open'),
            ),
          ),
        },
        initialRoute: '/page',
        locale: const Locale('en'),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('logging out ends the session, forgets the account and starts over', (
      tester,
    ) async {
      await pumpDialog(tester);
      expect(await container.read(accountProvider.future), account);

      await tester.tap(find.text(i18n.logout));
      await tester.pumpAndSettle();

      expect(auth.logouts, 1);
      expect(container.read(accountProvider).value, isNull);
      expect(find.byType(MainSettingsDialog), findsNothing);
      // Not even offstage: back must not lead to a page of the old session
      expect(find.text('open', skipOffstage: false), findsNothing);
      expect(find.text('start page'), findsOneWidget);
    });

    testWidgets('the profile is disabled while offline', (tester) async {
      // The profile form loads and saves straight against the server
      await pumpDialog(tester, online: false);

      final tile = find.ancestor(of: find.text(i18n.userProfile), matching: find.byType(ListTile));
      expect(tester.widget<ListTile>(tile).enabled, isFalse);
      expect(find.descendant(of: tile, matching: find.byIcon(Icons.cloud_off)), findsOneWidget);
    });

    testWidgets('the profile is enabled while online', (tester) async {
      await pumpDialog(tester);

      final tile = find.ancestor(of: find.text(i18n.userProfile), matching: find.byType(ListTile));
      expect(tester.widget<ListTile>(tile).enabled, isTrue);
      expect(find.descendant(of: tile, matching: find.byIcon(Icons.cloud_off)), findsNothing);
    });
  });
}
