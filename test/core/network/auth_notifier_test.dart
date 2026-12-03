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

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/http.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/exceptions/mfa_required_exception.dart';
import 'package:wger/core/network/auth_credentials_storage.dart';
import 'package:wger/core/network/auth_notifier.dart';
import 'package:wger/core/network/auth_state.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/network/powersync_session.dart';
import 'package:wger/core/network/secure_token_storage.dart';
import 'package:wger/core/shared_preferences.dart';
import 'package:wger/features/account/models/account.dart';
import 'package:wger/features/account/providers/account_notifier.dart';
import 'package:wger/features/account/providers/account_repository.dart';
import 'package:wger/features/account/providers/timezone_sync.dart';

import '../../helpers/fake_auth_backend.dart';
import '../../helpers/fake_auth_environment.dart';
import '../../helpers/fake_connectivity.dart';
import 'auth_notifier_test.mocks.dart';

/// Storage that simulates the process dying at the moment login claims DB
/// ownership for a new user (the write that must happen only after the wipe).
/// Everything else delegates to the real implementation, so the surrounding
/// prefs-based assertions stay meaningful.
class _CrashOnOwnerClaimStorage extends AuthCredentialsStorage {
  _CrashOnOwnerClaimStorage(super.secureStorage);

  @override
  Future<void> setDbOwnerUserId(String? userId) async {
    if (userId != null) {
      throw Exception('simulated crash while claiming DB ownership');
    }
    await super.setDbOwnerUserId(userId);
  }
}

/// A PowerSync session whose disconnect never completes, for the deadlock
/// regression below. The real one cannot be faked: `PowerSyncDatabase` is a
/// `base` class.
class _HangingPowerSyncSession extends PowerSyncSession {
  int disconnectCalls = 0;

  @override
  Future<void> disconnect() {
    disconnectCalls++;
    return Completer<void>().future;
  }
}

/// What SimpleJWT answers with when the access token has expired.
const tokenNotValid =
    '{"detail":"Given token not valid for any token type","code":"token_not_valid"}';

@GenerateMocks([http.Client, SecureTokenStorage, AccountRepository])
void main() {
  group('login and logout', () {
    // Needed to install the path_provider mock channel below.
    TestWidgetsFlutterBinding.ensureInitialized();

    installFakeAuthEnvironment();

    late MockClient mockClient;
    late MockSecureTokenStorage mockSecureStorage;
    late MockAccountRepository mockAccountRepo;

    // Backing dir for the on-disk PowerSync wipe path (instance never built in
    // these tests). Set its `failLookup` so tests can exercise a failed wipe.
    late FakePathProvider pathProvider;

    const serverUrl = testServerUrl;
    const username = 'alice';
    const password = 'hunter2';

    const tAccount = Account(
      username: username,
      email: 'alice@example.com',
      emailVerified: true,
      isTrustworthy: true,
    );

    final tHeadlessLogin = Uri.parse('$serverUrl/allauth/app/v1/auth/login');
    final tHeadlessSignup = Uri.parse('$serverUrl/allauth/app/v1/auth/signup');
    final tVersion = const AuthBackendUris().version;

    ProviderContainer makeContainer() {
      final c = ProviderContainer(
        overrides: [
          authHttpClientProvider.overrideWithValue(mockClient),
          secureTokenStorageProvider.overrideWithValue(mockSecureStorage),
          accountRepositoryProvider.overrideWithValue(mockAccountRepo),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() async {
      mockClient = MockClient();
      mockSecureStorage = MockSecureTokenStorage();
      mockAccountRepo = MockAccountRepository();
      when(mockAccountRepo.fetchAccount()).thenAnswer((_) async => tAccount);
      when(mockSecureStorage.deleteRefreshToken()).thenAnswer((_) async {});
      when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => null);
      when(mockSecureStorage.writeRefreshToken(any)).thenAnswer((_) async {});

      // Point the on-disk wipe path at a real temp dir so the user-switch wipe
      // succeeds (no file present -> no-op), mirroring a device with no DB yet.
      pathProvider = FakePathProvider.install(prefix: 'wger_login_ps');

      // _serverConfigSane probe → null `next` means clean.
      when(
        mockClient.get(any, headers: anyNamed('headers')),
      ).thenAnswer((_) async => Response(jsonEncode({'next': null}), 200));
      // Default gating-chain mocks (happy path), after the any-match above so
      // they win. Login-flow tests override only what they care about.
      stubAuthBackend(mockClient);
    });

    group('login: headless happy path', () {
      test('200 → stores headless JWT bundle, state has tokens', () async {
        final accessJwt = makeJwt({'sub': '7', 'exp': 1900000000});
        when(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'fresh-refresh'},
            }),
            200,
          ),
        );

        final container = makeContainer();
        // Let auto-login settle as logged-out (nothing stored yet).
        await container.read(authProvider.future);

        final result = await container
            .read(authProvider.notifier)
            .login(username, password, serverUrl, null);

        expect(result, LoginActions.proceed);
        final state = container.read(authProvider).value!;
        expect(state.credential, isA<JwtCredential>());
        expect((state.credential as JwtCredential).accessToken, accessJwt);
        expect(state.status, AuthStatus.loggedIn);

        // Refresh token in secure storage.
        verify(mockSecureStorage.writeRefreshToken('fresh-refresh')).called(1);

        // Headless prefs populated. The DB-owner marker is claimed for the
        // logged-in user so the next login can detect a user-switch.
        final prefs = PreferenceHelper.asyncPref;
        expect(await prefs.getString(PREFS_ACCESS_TOKEN), accessJwt);
        expect(await prefs.getString(PREFS_SERVER_URL), serverUrl);
        expect(await prefs.getString(PREFS_DB_OWNER_USER_ID), '7');

        // No prior session, so the user-switch wipe path must not have fired.
        expect(container.read(authProvider.notifier).userSwitchWipeCount, 0);
      });

      test('Authorization is not built by the notifier itself; the auth client owns it', () async {
        final accessJwt = makeJwt({'exp': 1900000000});
        when(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'r'},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);

        // The headless login POST is unauthenticated (no Authorization header).
        final captured =
            verify(
                  mockClient.post(
                    tHeadlessLogin,
                    headers: captureAnyNamed('headers'),
                    body: anyNamed('body'),
                  ),
                ).captured.last
                as Map<String, String>;
        expect(captured.containsKey('authorization'), false);
        // Declares it expects JSON so a bot wall (Anubis, ...) forwards the
        // request instead of serving its HTML challenge page.
        expect(captured['accept'], 'application/json');
      });

      test('re-login re-fetches the account (keepAlive cleared on logout)', () async {
        final accessJwt = makeJwt({'sub': '7', 'exp': 1900000000});
        when(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'r'},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        // First login loads the account.
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);
        expect((await container.read(accountProvider.future))?.username, username);

        // Logout clears the keepAlive account to AsyncData(null) (app_bar does
        // this), then the user logs back in without restarting the app.
        container.read(accountProvider.notifier).clear();
        expect(container.read(accountProvider).value, isNull);
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);

        // The post-login invalidation must re-fetch, not leave the stale null.
        expect((await container.read(accountProvider.future))?.username, username);
        verify(mockAccountRepo.fetchAccount()).called(2);
      });
    });

    group('login: server too old', () {
      test('blocks before hitting the headless endpoint and routes to update', () async {
        // A server older than MIN_SERVER_VERSION has no allauth.headless login
        // endpoint, so a POST there would 404 with HTML. The pre-flight version
        // check must catch this first.
        when(mockClient.get(tVersion)).thenAnswer((_) async => Response('"2.5.0"', 200));

        final container = makeContainer();
        await container.read(authProvider.future);

        final result = await container
            .read(authProvider.notifier)
            .login(username, password, serverUrl, null);

        expect(result, LoginActions.update);
        final state = container.read(authProvider).value!;
        expect(state.status, AuthStatus.serverUpdateRequired);
        expect(state.serverVersion, '2.5.0');

        // The headless login endpoint must never have been contacted.
        verifyNever(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        );
      });

      test('register is gated the same way', () async {
        when(mockClient.get(tVersion)).thenAnswer((_) async => Response('"2.5.0"', 200));

        final container = makeContainer();
        await container.read(authProvider.future);

        final result = await container
            .read(authProvider.notifier)
            .register(
              username: username,
              password: password,
              email: 'alice@example.com',
              serverUrl: serverUrl,
            );

        expect(result, LoginActions.update);
        expect(container.read(authProvider).value!.status, AuthStatus.serverUpdateRequired);
        verifyNever(
          mockClient.post(tHeadlessSignup, headers: anyNamed('headers'), body: anyNamed('body')),
        );
      });

      test('an unreadable version is lenient: login proceeds', () async {
        // A version endpoint that errors out must not lock the user out; the
        // gate falls through and the normal login flow runs.
        when(mockClient.get(tVersion)).thenAnswer((_) async => Response('not found', 404));
        final accessJwt = makeJwt({'sub': '7', 'exp': 1900000000});
        when(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'r'},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        final result = await container
            .read(authProvider.notifier)
            .login(username, password, serverUrl, null);

        expect(result, LoginActions.proceed);
        expect(container.read(authProvider).value!.status, AuthStatus.loggedIn);
      });
    });

    group('login: user-switch detection', () {
      /// Builds a 200 response carrying [accessJwt] and a refresh token.
      void stubLoginSuccess(String accessJwt) {
        when(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'r'},
            }),
            200,
          ),
        );
      }

      test('login as a different user wipes the local DB on completion', () async {
        // The local DB belongs to user '5'.
        await PreferenceHelper.asyncPref.setString(PREFS_DB_OWNER_USER_ID, '5');
        stubLoginSuccess(makeJwt({'sub': '7', 'exp': 1900000000}));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);

        // The user-switch wipe path must have fired exactly once.
        expect(container.read(authProvider.notifier).userSwitchWipeCount, 1);
        // And ownership is now claimed for the new user so a future re-login
        // can detect the next switch.
        expect(await PreferenceHelper.asyncPref.getString(PREFS_DB_OWNER_USER_ID), '7');
      });

      test('a user switch drops the previous account-scoped preferences', () async {
        // Health opt-in, watermarks and the timezone-report marker describe the
        // previous account: inherited, they would import health data without an
        // opt-in and let the sync overwrite the new user's chosen zone
        await PreferenceHelper.asyncPref.setString(PREFS_DB_OWNER_USER_ID, '5');
        await PreferenceHelper.instance.setHealthSyncEnabled(true);
        await PreferenceHelper.asyncPref.setString(reportedTimezonePrefKey, 'Pacific/Auckland');
        await PreferenceHelper.asyncPref.setString(PREFS_WORKOUT_PROGRESS, '{"dayId": 1}');
        stubLoginSuccess(makeJwt({'sub': '7', 'exp': 1900000000}));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);

        expect(await PreferenceHelper.instance.getHealthSyncEnabled(), isFalse);
        expect(await PreferenceHelper.asyncPref.getString(reportedTimezonePrefKey), isNull);
        expect(await PreferenceHelper.asyncPref.getString(PREFS_WORKOUT_PROGRESS), isNull);
      });

      test('same user logging back in keeps the local DB', () async {
        // Same user as the local DB owner.
        await PreferenceHelper.asyncPref.setString(PREFS_DB_OWNER_USER_ID, '7');
        stubLoginSuccess(makeJwt({'sub': '7', 'exp': 1900000000}));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);

        // No user mismatch → no wipe.
        expect(container.read(authProvider.notifier).userSwitchWipeCount, 0);
        expect(await PreferenceHelper.asyncPref.getString(PREFS_DB_OWNER_USER_ID), '7');
      });

      test('first login after a clean install does not wipe (no owner marker)', () async {
        // No owner marker at all → no data on disk, nothing to compare, no wipe.
        stubLoginSuccess(makeJwt({'sub': '7', 'exp': 1900000000}));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);

        expect(container.read(authProvider.notifier).userSwitchWipeCount, 0);
        expect(await PreferenceHelper.asyncPref.getString(PREFS_DB_OWNER_USER_ID), '7');
      });

      test('different user logging in after a session-only clear still wipes', () async {
        // clearSessionOnly keeps the DB but clears credentials; the durable
        // owner marker is what still records who that data belongs to. A
        // different user logging in must therefore wipe.
        await PreferenceHelper.asyncPref.setString(PREFS_DB_OWNER_USER_ID, '5');
        stubLoginSuccess(makeJwt({'sub': '7', 'exp': 1900000000}));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).clearSessionOnly();
        await container.read(authProvider.notifier).login(username, password, serverUrl, null);

        expect(container.read(authProvider.notifier).userSwitchWipeCount, 1);
        expect(await PreferenceHelper.asyncPref.getString(PREFS_DB_OWNER_USER_ID), '7');
      });

      test(
        'a crash while claiming ownership leaves the old marker so a restart still wipes',
        () async {
          // The owner marker is written only AFTER the wipe. Simulate the process
          // dying at that write: the wipe must already have run, and the marker
          // must still point at the OLD owner (never the new user), so the next
          // start re-detects the switch and wipes again instead of leaking.
          await PreferenceHelper.asyncPref.setString(PREFS_DB_OWNER_USER_ID, '5');
          stubLoginSuccess(makeJwt({'sub': '7', 'exp': 1900000000}));

          final container = ProviderContainer(
            overrides: [
              authHttpClientProvider.overrideWithValue(mockClient),
              secureTokenStorageProvider.overrideWithValue(mockSecureStorage),
              authCredentialsStorageProvider.overrideWithValue(
                _CrashOnOwnerClaimStorage(mockSecureStorage),
              ),
            ],
          );
          addTearDown(container.dispose);
          await container.read(authProvider.future);
          final notifier = container.read(authProvider.notifier);

          await expectLater(
            notifier.login(username, password, serverUrl, null),
            throwsA(isA<Exception>()),
          );

          expect(notifier.userSwitchWipeCount, 1);
          expect(await PreferenceHelper.asyncPref.getString(PREFS_DB_OWNER_USER_ID), '5');
        },
      );

      test('a failed wipe aborts the login and leaves the old owner marker', () async {
        // The wipe must be load-bearing: if it fails, the previous user's data
        // and queued CRUD ops are still on disk, so login must NOT claim
        // ownership for the new user (that would upload the old queue under the
        // new credentials). It aborts instead; the unchanged marker makes the
        // next start re-detect the switch and retry.
        await PreferenceHelper.asyncPref.setString(PREFS_DB_OWNER_USER_ID, '5');
        stubLoginSuccess(makeJwt({'sub': '7', 'exp': 1900000000}));
        pathProvider.failLookup = true;

        final container = makeContainer();
        await container.read(authProvider.future);
        final notifier = container.read(authProvider.notifier);

        await expectLater(
          notifier.login(username, password, serverUrl, null),
          throwsA(isA<Exception>()),
        );

        // The wipe was attempted but failed; ownership must stay with user '5'.
        expect(notifier.userSwitchWipeCount, 1);
        expect(await PreferenceHelper.asyncPref.getString(PREFS_DB_OWNER_USER_ID), '5');
      });
    });

    group('login: headless 401 / MFA detection', () {
      test(
        '401 with `meta.session_token` + `mfa_authenticate` flow → MfaRequiredException',
        () async {
          when(
            mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer(
            (_) async => Response(
              jsonEncode({
                'status': 401,
                'data': {
                  'flows': [
                    {
                      'id': 'mfa_authenticate',
                      'is_pending': true,
                      'types': ['totp', 'recovery_codes'],
                    },
                  ],
                },
                'meta': {'session_token': 'flow-handle-xyz', 'is_authenticated': false},
              }),
              401,
            ),
          );

          final container = makeContainer();
          await container.read(authProvider.future);

          try {
            await container.read(authProvider.notifier).login(username, password, serverUrl, null);
            fail('expected MfaRequiredException');
          } on MfaRequiredException catch (e) {
            expect(e.sessionToken, 'flow-handle-xyz');
            expect(e.availableFactors, ['totp', 'recovery_codes']);
          }
        },
      );

      test('plain 401 (no session_token) → WgerHttpException', () async {
        when(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 401,
              'data': {},
              'meta': {'is_authenticated': false},
            }),
            401,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        expect(
          container.read(authProvider.notifier).login(username, password, serverUrl, null),
          throwsA(isA<WgerHttpException>()),
        );
      });
    });

    group('login: pasted refresh token', () {
      final tRefresh = Uri.parse('$serverUrl/allauth/app/v1/tokens/refresh');

      test('exchanges at tokens/refresh and stores the rotated bundle', () async {
        final newAccess = makeJwt({'exp': 1900000000});
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'rotated-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        final result = await container
            .read(authProvider.notifier)
            .login('', '', serverUrl, 'pasted-refresh-token');

        expect(result, LoginActions.proceed);
        final state = container.read(authProvider).value!;
        expect(state.credential, isA<JwtCredential>());
        expect((state.credential as JwtCredential).accessToken, newAccess);

        verify(mockSecureStorage.writeRefreshToken('rotated-refresh')).called(1);
        // Must not have hit the username/password endpoint.
        verifyNever(
          mockClient.post(tHeadlessLogin, headers: anyNamed('headers'), body: anyNamed('body')),
        );
        // The pasted refresh token is sent as the body of the exchange call.
        final captured =
            verify(
                  mockClient.post(
                    tRefresh,
                    headers: anyNamed('headers'),
                    body: captureAnyNamed('body'),
                  ),
                ).captured.single
                as String;
        expect(jsonDecode(captured)['refresh_token'], 'pasted-refresh-token');
      });

      test('expiry follows the token lifetime on the local clock', () async {
        // Same anchoring as on the background refresh: a server clock far from
        // the device's must not leave the app with a token it never renews
        const iat = 1000000000;
        final newAccess = makeJwt({'iat': iat, 'exp': iat + 900});
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'rotated-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        final before = DateTime.now().toUtc();
        await container
            .read(authProvider.notifier)
            .login('', '', serverUrl, 'pasted-refresh-token');

        final cred = container.read(authProvider).value!.credential as JwtCredential;
        expect(cred.expiresAt!.difference(before).inSeconds, closeTo(900, 10));
      });

      test('server rejection surfaces as WgerHttpException', () async {
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response(jsonEncode({'detail': 'invalid'}), 401));

        final container = makeContainer();
        await container.read(authProvider.future);

        expect(
          container.read(authProvider.notifier).login('', '', serverUrl, 'bad-refresh-token'),
          throwsA(isA<WgerHttpException>()),
        );
      });
    });

    group('register: headless signup', () {
      test('200 stores tokens directly without a follow-up login call', () async {
        final accessJwt = makeJwt({'exp': 1900000000});
        when(
          mockClient.post(tHeadlessSignup, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'r'},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        final result = await container
            .read(authProvider.notifier)
            .register(
              username: username,
              password: password,
              email: 'alice@example.com',
              serverUrl: serverUrl,
            );

        expect(result, LoginActions.proceed);
        expect(container.read(authProvider).value!.credential, isA<JwtCredential>());
        verify(mockSecureStorage.writeRefreshToken('r')).called(1);
      });
    });

    group('completeMfa', () {
      final tMfa = Uri.parse('$serverUrl/allauth/app/v1/auth/2fa/authenticate');

      test('200 persists tokens and reaches loggedIn', () async {
        final accessJwt = makeJwt({'exp': 1900000000});
        when(
          mockClient.post(tMfa, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'mfa-refresh'},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        final result = await container
            .read(authProvider.notifier)
            .completeMfa(
              sessionToken: 'flow-handle-xyz',
              code: '123456',
              serverUrl: serverUrl,
            );

        expect(result, LoginActions.proceed);
        final state = container.read(authProvider).value!;
        expect(state.status, AuthStatus.loggedIn);
        expect(state.credential, isA<JwtCredential>());
        expect((state.credential as JwtCredential).accessToken, accessJwt);
        verify(mockSecureStorage.writeRefreshToken('mfa-refresh')).called(1);
      });

      test('passes the session_token as X-Session-Token header and the code in the body', () async {
        final accessJwt = makeJwt({'exp': 1900000000});
        when(
          mockClient.post(tMfa, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {},
              'meta': {'access_token': accessJwt, 'refresh_token': 'r'},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        await container
            .read(authProvider.notifier)
            .completeMfa(
              sessionToken: 'flow-handle-xyz',
              code: '123456',
              serverUrl: serverUrl,
            );

        final captured = verify(
          mockClient.post(
            tMfa,
            headers: captureAnyNamed('headers'),
            body: captureAnyNamed('body'),
          ),
        ).captured;
        final headers = captured[0] as Map<String, String>;
        final body = jsonDecode(captured[1] as String) as Map<String, dynamic>;
        expect(headers['X-Session-Token'], 'flow-handle-xyz');
        expect(body, {'code': '123456'});
        // Must not have set an Authorization header (no access token yet).
        expect(headers.containsKey('authorization'), false);
      });

      test('400 with bad-code body surfaces as WgerHttpException', () async {
        when(
          mockClient.post(tMfa, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'code': ['Incorrect code.'],
            }),
            400,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        expect(
          container
              .read(authProvider.notifier)
              .completeMfa(
                sessionToken: 'flow-handle-xyz',
                code: 'wrong',
                serverUrl: serverUrl,
              ),
          throwsA(isA<WgerHttpException>()),
        );
      });
    });
  });

  group('session and PowerSync', () {
    // Required so showSessionExpiredSnackbar can look up the global keys via
    // WidgetsBinding without throwing in unit tests.
    TestWidgetsFlutterBinding.ensureInitialized();

    // Replacement for SharedPreferences.setMockInitialValues() for the
    // async API used by the auth notifier.
    installFakeAuthEnvironment();

    // The background revalidation observes connectivity to re-probe on
    // reconnect; stub the connectivity platform so no real plugin is needed.
    installFakeConnectivity();

    late MockClient mockClient;
    late MockSecureTokenStorage mockSecureStorage;

    // Backing dir for the on-disk PowerSync wipe path (instance never built in
    // these tests). Set its `failLookup` so tests can exercise a failed wipe.
    late FakePathProvider pathProvider;

    const serverUrl = testServerUrl;
    const accessToken = 'access-token-12345';

    const uris = AuthBackendUris();
    final tProbe = uris.probe;
    final tVersion = uris.version;
    final tMinAppVersion = uris.minAppVersion;
    final tPowerSyncToken = uris.powerSyncToken;
    final tLiveness = uris.liveness;
    final tFallbackLiveness = uris.fallbackLiveness;
    final tHeadlessRefresh = uris.headlessRefresh;

    /// Builds a fresh ProviderContainer with the mock HTTP client wired into
    /// the auth notifier. Auto-disposes after the test.
    ProviderContainer makeContainer({List<Override> overrides = const []}) {
      final c = ProviderContainer(
        overrides: [
          authHttpClientProvider.overrideWithValue(mockClient),
          secureTokenStorageProvider.overrideWithValue(mockSecureStorage),
          ...overrides,
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() async {
      mockClient = MockClient();
      mockSecureStorage = MockSecureTokenStorage();
      when(mockSecureStorage.deleteRefreshToken()).thenAnswer((_) async {});
      when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => null);
      when(mockSecureStorage.writeRefreshToken(any)).thenAnswer((_) async {});

      // Point the on-disk wipe path at a real temp dir so a wiping logout
      // succeeds (no file present -> no-op). Set its `failLookup` to make the
      // lookup throw and exercise a failed wipe.
      pathProvider = FakePathProvider.install(prefix: 'wger_ps_auth');

      // Persist a logged-in user so auto-login actually runs. The expiry sits
      // far enough in the future that no test trips the pre-emptive refresh
      // unless it re-seeds the bundle itself.
      await seedSavedLogin(serverUrl: serverUrl, accessToken: accessToken);

      // Default happy-path mocks. Individual tests override what they need.
      when(
        mockClient.get(tProbe, headers: anyNamed('headers')),
      ).thenAnswer((_) async => Response('', 200));

      stubAuthBackend(mockClient, uris: uris);

      // When the advertised URL fails its probe, the resolution falls back to
      // <serverUrl>/ps/. A 404 keeps the "unreachable" scenarios unreachable;
      // fallback-specific tests override this.
      when(mockClient.get(tFallbackLiveness)).thenAnswer((_) async => Response('not found', 404));
    });

    group('restored session (ever-synced)', () {
      setUp(() async {
        // A previous session completed at least one sync, so there is local
        // data and the user can be let in offline-first.
        await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
      });

      test('startup is immediate and makes no network calls', () async {
        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        expect(state.credential!.accessToken, accessToken);
        expect(state.serverUrl, serverUrl);

        // The startup path must not touch the network at all; every probe
        // happens later, in the background revalidation.
        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
        verifyNever(mockClient.get(tVersion));
        verifyNever(mockClient.get(tMinAppVersion));
        verifyNever(mockClient.get(tPowerSyncToken, headers: anyNamed('headers')));
        verifyNever(mockClient.get(tLiveness));

        // Let the fire-and-forget revalidation settle so the test ends cleanly.
        await container.read(authProvider.notifier).revalidationDone;
      });

      test('PowerSync endpoints are never probed, not even in revalidation', () async {
        // Booby-trap the PowerSync probe stages: a restored session must never
        // hit them, neither at startup nor during the background revalidation.
        when(mockClient.get(tPowerSyncToken, headers: anyNamed('headers'))).thenThrow(
          const SocketException('would fail if called'),
        );
        when(mockClient.get(tLiveness)).thenThrow(
          const SocketException('would fail if called'),
        );

        final container = makeContainer();
        final state = await container.read(authProvider.future);
        expect(state.status, AuthStatus.loggedIn);

        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);
        verifyNever(mockClient.get(tPowerSyncToken, headers: anyNamed('headers')));
        verifyNever(mockClient.get(tLiveness));
      });
    });

    group('background revalidation', () {
      setUp(() async {
        await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
      });

      test('happy path leaves the user logged in', () async {
        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('token rejected (401) → session cleared but local DB kept', () async {
        // Server actively rejected the token (e.g. refresh token expired after a
        // long offline period). We clear credentials and surface a snackbar via
        // [showSessionExpiredSnackbar], but the local PowerSync DB stays so the
        // user can re-authenticate without losing queued writes. Pure network
        // failures are covered by the separate 'network error' test below.
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Unauthorized', 401));

        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedOut);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), false);
        // PREFS_HAS_EVER_SYNCED stays so the next auto-login takes the offline
        // path and the cached DB stays usable.
        expect(await PreferenceHelper.asyncPref.getBool(PREFS_HAS_EVER_SYNCED), true);
      });

      test('token rejected (403 with token_not_valid) → session cleared', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response(tokenNotValid, 403));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedOut);
      });

      test('403 without the API body → stays logged in', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('<h1>Forbidden</h1>', 403));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('probe returns 500 → stays logged in', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Server Error', 500));

        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).revalidationDone;

        // Regression (bug #2): a transient 5xx must not invalidate the session.
        expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('probe returns 502 → stays logged in', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Bad Gateway', 502));

        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('network error → stays logged in', () async {
        when(mockClient.get(tProbe, headers: anyNamed('headers'))).thenThrow(
          http.ClientException('SocketException: Connection refused'),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('server version too old → state moves to serverUpdateRequired', () async {
        // Probe succeeds but the server is older than MIN_SERVER_VERSION. The
        // revalidation must surface the gate so the user sees the recovery
        // screen the next time the route observes auth state.
        when(mockClient.get(tVersion)).thenAnswer((_) async => Response('"1.0.0"', 200));

        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.serverUpdateRequired);
        expect(container.read(authProvider).value?.serverVersion, '1.0.0');
      });

      test('app version too old → state moves to appUpdateRequired', () async {
        // Server is recent enough but the server's min-app-version is newer
        // than this build (1.2.3 from PackageInfo setUp), so the user must
        // update the app.
        when(mockClient.get(tMinAppVersion)).thenAnswer((_) async => Response('"99.0.0"', 200));

        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.appUpdateRequired);
      });
    });

    group('background revalidation: connectivity reconnect', () {
      late StreamController<List<ConnectivityResult>> connectivityStream;
      late ConnectivityPlatform originalPlatform;

      setUp(() async {
        // Swap in a controllable stream so we can fire reconnect events.
        originalPlatform = ConnectivityPlatform.instance;
        connectivityStream = StreamController<List<ConnectivityResult>>.broadcast();
        ConnectivityPlatform.instance = _StreamFakeConnectivity(connectivityStream.stream);
        await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
      });

      tearDown(() async {
        await connectivityStream.close();
        ConnectivityPlatform.instance = originalPlatform;
      });

      test('reconnect event triggers a second revalidation probe', () async {
        final container = makeContainer();
        await container.read(authProvider.future);

        // Wait out the initial fire-and-forget revalidation.
        await container.read(authProvider.notifier).revalidationDone;
        verify(mockClient.get(tProbe, headers: anyNamed('headers'))).called(1);

        // Simulate a reconnect (going from offline to wifi).
        connectivityStream.add(const [ConnectivityResult.wifi]);
        await pumpEventQueue();
        await container.read(authProvider.notifier).revalidationDone;

        // The HEAD probe must have run again.
        verify(mockClient.get(tProbe, headers: anyNamed('headers'))).called(1);
      });

      test('offline-only event (none) does not trigger revalidation', () async {
        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;
        verify(mockClient.get(tProbe, headers: anyNamed('headers'))).called(1);

        connectivityStream.add(const [ConnectivityResult.none]);
        await pumpEventQueue();

        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
      });

      test('a retried auto-login replaces the listener instead of stacking one', () async {
        final container = makeContainer();
        await container.read(authProvider.future);
        final notifier = container.read(authProvider.notifier);
        await notifier.revalidationDone;

        // What the recovery screens' retry button runs; it re-arms the listener
        await notifier.retryAutoLogin();
        await notifier.revalidationDone;
        await pumpEventQueue();
        // Consume the probes the two scheduling runs fired themselves
        verify(mockClient.get(tProbe, headers: anyNamed('headers')));

        connectivityStream.add(const [ConnectivityResult.wifi]);
        await pumpEventQueue();
        await notifier.revalidationDone;
        await pumpEventQueue();

        // One reconnect, one probe
        verify(mockClient.get(tProbe, headers: anyNamed('headers'))).called(1);
      });
    });

    group('never-synced session: PowerSync reachability', () {
      test('probe succeeds → loggedIn + flag persisted', () async {
        final container = makeContainer();

        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        verify(mockClient.get(tPowerSyncToken, headers: anyNamed('headers'))).called(1);
        verify(mockClient.get(tLiveness)).called(1);
        // Successful probe must persist PREFS_HAS_EVER_SYNCED so future
        // auto-logins can short-circuit.
        expect(await PreferenceHelper.asyncPref.getBool(PREFS_HAS_EVER_SYNCED), true);
      });

      test('failed probe must NOT set the ever-synced flag', () async {
        when(mockClient.get(tLiveness)).thenAnswer((_) async => Response('Bad Gateway', 502));

        final container = makeContainer();
        await container.read(authProvider.future);

        // Flag must stay unset so the next auto-login re-probes.
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_HAS_EVER_SYNCED), false);
      });

      test('liveness returns 502 → powerSyncUnreachable', () async {
        when(mockClient.get(tLiveness)).thenAnswer((_) async => Response('Bad Gateway', 502));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.powerSyncUnreachable);
        // Saved credentials must be preserved so the recovery screen's
        // "Try again" button can re-run the flow without a re-login.
        expect(state.credential!.accessToken, accessToken);
        expect(state.serverUrl, serverUrl);
      });

      test('liveness throws SocketException → powerSyncUnreachable', () async {
        when(mockClient.get(tLiveness)).thenThrow(
          const SocketException('Connection refused'),
        );

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.powerSyncUnreachable);
      });

      test('liveness throws ClientException → powerSyncUnreachable', () async {
        when(mockClient.get(tLiveness)).thenThrow(
          http.ClientException('SocketException: Connection refused'),
        );

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.powerSyncUnreachable);
      });

      test(
        'token endpoint returns empty powersync_url → powerSyncUnreachable',
        () async {
          when(
            mockClient.get(tPowerSyncToken, headers: anyNamed('headers')),
          ).thenAnswer(
            (_) async => Response(
              json.encode({'token': 'jwt', 'powersync_url': ''}),
              200,
            ),
          );

          final container = makeContainer();
          final state = await container.read(authProvider.future);

          expect(state.status, AuthStatus.powerSyncUnreachable);
          // The unusable advertised URL is never probed; only the
          // <serverUrl>/ps/ fallback is (dead here via the setUp default).
          verifyNever(mockClient.get(tLiveness));
          verify(mockClient.get(tFallbackLiveness)).called(1);
        },
      );

      test('dead advertised URL but live <serverUrl>/ps/ fallback → loggedIn', () async {
        when(mockClient.get(tLiveness)).thenAnswer((_) async => Response('Bad Gateway', 502));
        when(mockClient.get(tFallbackLiveness)).thenAnswer((_) async => Response('OK', 200));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.getBool(PREFS_HAS_EVER_SYNCED), true);
      });

      test('token endpoint returns 500 → powerSyncUnreachable', () async {
        when(
          mockClient.get(tPowerSyncToken, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('error', 500));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.powerSyncUnreachable);
        verifyNever(mockClient.get(tLiveness));
      });
    });

    group('never-synced session: server reachability', () {
      test('Django GET throws SocketException → logged in offline', () async {
        when(mockClient.get(tProbe, headers: anyNamed('headers'))).thenThrow(
          http.ClientException('SocketException: Connection refused'),
        );

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        // A saved session must carry the user straight into the app instead of
        // stalling on a recovery screen.
        expect(state.status, AuthStatus.loggedIn);
        expect(state.credential!.accessToken, accessToken);
        expect(state.serverUrl, serverUrl);
        // No further server calls when Django itself is unreachable.
        verifyNever(mockClient.get(tPowerSyncToken, headers: anyNamed('headers')));
      });

      test('Django GET returns 401 → loggedOut and saved user wiped', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Unauthorized', 401));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedOut);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), false);
      });

      test(
        'Django GET returns 403 with token_not_valid → loggedOut and saved user wiped',
        () async {
          // The API answers a rejected token with 403, not 401, because
          // SessionAuthentication runs before the JWT authenticator. Both have to
          // count as "token rejected", or a revoked session survives every start.
          when(
            mockClient.get(tProbe, headers: anyNamed('headers')),
          ).thenAnswer((_) async => Response(tokenNotValid, 403));

          final container = makeContainer();
          final state = await container.read(authProvider.future);

          expect(state.status, AuthStatus.loggedOut);
          expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), false);
          // The body is what tells a rejection from a proxy's 403, so the probe
          // has to ask for it
          final headers =
              verify(mockClient.get(tProbe, headers: captureAnyNamed('headers'))).captured.single
                  as Map<String, String>;
          expect(headers[HttpHeaders.acceptHeader], 'application/json');
        },
      );

      test('Django GET returns 403 without the API body → stays logged in', () async {
        // A WAF or proxy in front of the server answers 403 as well. That says
        // nothing about the token, so it must not wipe the session.
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('<h1>Forbidden</h1>', 403));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('Django GET returns 500 → stays logged in, session kept', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Server Error', 500));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        // Regression (bug #2): a transient 5xx must not log the user out.
        expect(state.status, AuthStatus.loggedIn);
        expect(state.credential!.accessToken, accessToken);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
        // A broken server means the rest of the gating chain is skipped.
        verifyNever(mockClient.get(tPowerSyncToken, headers: anyNamed('headers')));
      });

      test('Django GET returns 503 → stays logged in, session kept', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Service Unavailable', 503));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });
    });

    group('never-synced session: expired access token', () {
      // The probe carries the stored credential itself, so it cannot recover
      // from a 403 the way AuthHttpClient does. An access token past its
      // lifetime (a retry from the PowerSync-unreachable screen a while after
      // the login) therefore has to be renewed before the probe runs.
      late String newAccess;

      setUp(() async {
        await PreferenceHelper.asyncPref.setString(PREFS_ACCESS_TOKEN, 'expired-access');
        await PreferenceHelper.asyncPref.setInt(
          PREFS_ACCESS_EXPIRES_AT,
          DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
        );
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'good-refresh');
        newAccess = makeJwt({
          'sub': '42',
          'exp': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
        });
      });

      test('refresh succeeds → probe runs with the new token, logged in', () async {
        when(
          mockClient.post(tHeadlessRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'new-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        expect(state.credential!.accessToken, newAccess);
        final headers =
            verify(mockClient.get(tProbe, headers: captureAnyNamed('headers'))).captured.single
                as Map<String, String>;
        expect(headers[HttpHeaders.authorizationHeader], 'Bearer $newAccess');
        verify(mockSecureStorage.writeRefreshToken('new-refresh')).called(1);
        expect(await PreferenceHelper.asyncPref.getString(PREFS_ACCESS_TOKEN), newAccess);
      });

      test('refresh fails on the network → logged in offline, probe skipped', () async {
        // Probing with the expired token could only earn a 403 and wipe the
        // credentials over a network flap; the unreachable server keeps the
        // session like it does when the probe itself cannot be sent.
        when(
          mockClient.post(tHeadlessRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenThrow(http.ClientException('SocketException: Failed host lookup'));
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response(tokenNotValid, 403));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        expect(state.credential!.accessToken, 'expired-access');
        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('refresh returns 503 → logged in offline, probe skipped', () async {
        when(
          mockClient.post(tHeadlessRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response('Service Unavailable', 503));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('secure storage locked → logged in offline, credentials kept', () async {
        when(mockSecureStorage.readRefreshToken()).thenThrow(
          SecureStorageLockedException(PlatformException(code: 'locked', details: -25308)),
        );

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
        verifyNever(mockSecureStorage.deleteRefreshToken());
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
      });

      test('refresh token rejected (400) → loggedOut and saved user wiped', () async {
        when(
          mockClient.post(tHeadlessRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response('{"status": 400}', 400));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedOut);
        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), false);
      });
    });

    group('never-synced session: version gates', () {
      test('server version too old → serverUpdateRequired', () async {
        // Never-synced path runs the full gating chain. A server below
        // MIN_SERVER_VERSION must route the user to the update screen
        // instead of completing the login.
        when(mockClient.get(tVersion)).thenAnswer((_) async => Response('"1.0.0"', 200));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.serverUpdateRequired);
        expect(state.serverVersion, '1.0.0');
        // PowerSync probe is gated behind the version checks.
        verifyNever(mockClient.get(tPowerSyncToken, headers: anyNamed('headers')));
      });

      test('app version too old → appUpdateRequired', () async {
        // Server is fine, but the server's min-app-version exceeds this
        // build (1.2.3 from PackageInfo setUp).
        when(mockClient.get(tMinAppVersion)).thenAnswer((_) async => Response('"99.0.0"', 200));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.appUpdateRequired);
        verifyNever(mockClient.get(tPowerSyncToken, headers: anyNamed('headers')));
      });
    });

    group('logout', () {
      test(
        'a wiping logout clears PREFS_HAS_EVER_SYNCED so next login re-checks PowerSync',
        () async {
          await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
          // Logout keeps the local DB by default; opt out to exercise the wipe.
          await PreferenceHelper.asyncPref.setBool(PREFS_KEEP_DATA_ON_LOGOUT, false);

          final container = makeContainer();
          // Wait for auto-login to settle so the notifier exists.
          await container.read(authProvider.future);
          // Drain the background revalidation before mutating state.
          await container.read(authProvider.notifier).revalidationDone;

          await container.read(authProvider.notifier).logout();

          expect(await PreferenceHelper.asyncPref.containsKey(PREFS_HAS_EVER_SYNCED), false);
          expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), false);
        },
      );

      test('wipes the headless-JWT prefs bundle and the secure-storage refresh token', () async {
        // Seed both formats so we can assert each gets removed.
        final prefs = PreferenceHelper.asyncPref;
        // A live token: an expired one would send the never-synced auto-login
        // through a refresh first, which is not what this test is about
        await seedSavedLogin(accessToken: 'jwt-access');

        final container = makeContainer();
        await container.read(authProvider.future);

        await container.read(authProvider.notifier).logout();

        expect(await prefs.containsKey(PREFS_ACCESS_TOKEN), false);
        expect(await prefs.containsKey(PREFS_ACCESS_EXPIRES_AT), false);
        expect(await prefs.containsKey(PREFS_SERVER_URL), false);
        verify(mockSecureStorage.deleteRefreshToken()).called(1);
      });

      test('deletes the on-disk DB even when PowerSync was never built', () async {
        // Regression: in the cold-start case (instance not yet built, e.g. a
        // logout from the PowerSync-unreachable screen) the wipe must remove the
        // on-disk file, otherwise the owner marker is reset to null while the
        // previous user's data lingers -> the next different user docks onto it.
        final dbFile = File('${pathProvider.dir.path}/powersync-wger.db')
          ..writeAsStringSync('user-7-data');
        final prefs = PreferenceHelper.asyncPref;
        await prefs.setString(PREFS_DB_OWNER_USER_ID, '7');
        // Logout keeps the local DB by default; opt out so the file is wiped.
        await prefs.setBool(PREFS_KEEP_DATA_ON_LOGOUT, false);

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).logout();

        expect(dbFile.existsSync(), false, reason: 'on-disk DB must be wiped on logout');
        expect(await prefs.containsKey(PREFS_DB_OWNER_USER_ID), false);
      });

      test('a failed wipe keeps the owner marker so a different user still wipes', () async {
        // If the wipe fails the data is still on disk under the old owner, so the
        // marker must NOT be reset to null: otherwise a different user signing in
        // later would dock onto the previous user's data instead of wiping it.
        final prefs = PreferenceHelper.asyncPref;
        await prefs.setString(PREFS_DB_OWNER_USER_ID, '7');
        // Logout keeps the local DB by default; opt out so the wipe is attempted.
        await prefs.setBool(PREFS_KEEP_DATA_ON_LOGOUT, false);

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;

        // Make the on-disk wipe fail.
        pathProvider.failLookup = true;
        await container.read(authProvider.notifier).logout();

        // Credentials are still cleared (the user logged out), but the marker
        // survives because the data was not actually removed.
        expect(container.read(authProvider).value?.status, AuthStatus.loggedOut);
        expect(await prefs.containsKey(PREFS_ACCESS_TOKEN), false);
        expect(await prefs.getString(PREFS_DB_OWNER_USER_ID), '7');
      });
    });

    group('logout: keep-data-on-logout setting', () {
      test('on (default) keeps the DB owner marker and the ever-synced flag', () async {
        final prefs = PreferenceHelper.asyncPref;
        await prefs.setString(PREFS_DB_OWNER_USER_ID, '7');
        await prefs.setBool(PREFS_HAS_EVER_SYNCED, true);

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;
        await container.read(authProvider.notifier).logout();

        // Credentials are gone, but the local DB (its owner marker and the
        // ever-synced flag) survives so the same user resumes incrementally.
        expect(await prefs.getString(PREFS_DB_OWNER_USER_ID), '7');
        expect(await prefs.getBool(PREFS_HAS_EVER_SYNCED), true);
        expect(await prefs.containsKey(PREFS_ACCESS_TOKEN), false);
      });

      test('off wipes the DB owner marker and the ever-synced flag', () async {
        final prefs = PreferenceHelper.asyncPref;
        await prefs.setBool(PREFS_KEEP_DATA_ON_LOGOUT, false);
        await prefs.setString(PREFS_DB_OWNER_USER_ID, '7');
        await prefs.setBool(PREFS_HAS_EVER_SYNCED, true);

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;
        await container.read(authProvider.notifier).logout();

        expect(await prefs.containsKey(PREFS_DB_OWNER_USER_ID), false);
        expect(await prefs.containsKey(PREFS_HAS_EVER_SYNCED), false);
      });
    });

    group('_tryAutoLogin: stored credentials', () {
      test('probes with the stored access token as a Bearer header', () async {
        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedIn);
        expect(state.credential!.accessToken, accessToken);

        final captured =
            verify(
                  mockClient.get(tProbe, headers: captureAnyNamed('headers')),
                ).captured.single
                as Map<String, String>;
        expect(captured[HttpHeaders.authorizationHeader], 'Bearer $accessToken');
      });

      test('401 wipes the prefs bundle and the secure-storage refresh token', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Unauthorized', 401));

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedOut);
        final prefs = PreferenceHelper.asyncPref;
        expect(await prefs.containsKey(PREFS_ACCESS_TOKEN), false);
        expect(await prefs.containsKey(PREFS_ACCESS_EXPIRES_AT), false);
        expect(await prefs.containsKey(PREFS_SERVER_URL), false);
        verify(mockSecureStorage.deleteRefreshToken()).called(1);
      });

      test('a half-written bundle (no access token) resolves to logged out', () async {
        await PreferenceHelper.asyncPref.remove(PREFS_ACCESS_TOKEN);

        final container = makeContainer();
        final state = await container.read(authProvider.future);

        expect(state.status, AuthStatus.loggedOut);
        expect(state.credential, isNull);
        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
      });

      test('a leftover pre-JWT credential blob is deleted on startup', () async {
        final prefs = PreferenceHelper.asyncPref;
        await prefs.setString(
          PREFS_USER,
          json.encode({'token': 'stale-drf-token', 'serverUrl': serverUrl}),
        );

        final container = makeContainer();
        await container.read(authProvider.future);

        expect(await prefs.containsKey(PREFS_USER), false);
      });
    });

    group('background revalidation: headless pre-emptive refresh', () {
      final tRefresh = Uri.parse('$serverUrl/allauth/app/v1/tokens/refresh');

      test(
        'expired access token + valid refresh token → refresh runs first, probe succeeds, '
        'session kept',
        () async {
          // Replace the legacy PREFS_USER seed with an expired headless bundle.
          // This is the exact scenario the pre-emptive refresh was added for:
          // the app was offline longer than the access-token TTL, comes back
          // online, and the connectivity-triggered revalidation must refresh
          // first instead of wasting the still-valid refresh token on a 401.
          final prefs = PreferenceHelper.asyncPref;
          await prefs.setString(PREFS_ACCESS_TOKEN, 'expired-access');
          await prefs.setInt(
            PREFS_ACCESS_EXPIRES_AT,
            DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
          );
          await prefs.setString(PREFS_SERVER_URL, serverUrl);
          await prefs.setBool(PREFS_HAS_EVER_SYNCED, true);

          when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'good-refresh');

          final newAccess = makeJwt({
            'sub': '42',
            'exp': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
          });
          when(
            mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer(
            (_) async => Response(
              jsonEncode({
                'status': 200,
                'data': {'access_token': newAccess, 'refresh_token': 'new-refresh'},
                'meta': {'is_authenticated': true},
              }),
              200,
            ),
          );

          final container = makeContainer();
          await container.read(authProvider.future);
          await container.read(authProvider.notifier).revalidationDone;

          // Refresh must have run and rotated the bundle.
          verify(
            mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).called(1);
          verify(mockSecureStorage.writeRefreshToken('new-refresh')).called(1);

          // No logout: session stays valid.
          final state = container.read(authProvider).value!;
          expect(state.status, AuthStatus.loggedIn);
          expect((state.credential as JwtCredential).accessToken, newAccess);
        },
      );

      test('refresh fails on the network → probe skipped, session kept', () async {
        // The refresh's offline carve-out keeps the expired token. Probing with
        // it would only earn a 403 and a logout over a network flap, so the
        // revalidation has to stop here and leave the session alone.
        final prefs = PreferenceHelper.asyncPref;
        await prefs.setString(PREFS_ACCESS_TOKEN, 'expired-access');
        await prefs.setInt(
          PREFS_ACCESS_EXPIRES_AT,
          DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
        );
        await prefs.setBool(PREFS_HAS_EVER_SYNCED, true);
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'good-refresh');
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenThrow(http.ClientException('SocketException: Failed host lookup'));
        // What the server would answer the stale token with
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response(tokenNotValid, 403));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;

        expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);
        verifyNever(mockClient.get(tProbe, headers: anyNamed('headers')));
      });
    });

    group('refreshAccessToken', () {
      final tRefresh = Uri.parse('$serverUrl/allauth/app/v1/tokens/refresh');

      Future<void> seedHeadlessBundle() => seedSavedLogin(accessToken: 'old-access');

      test('happy path: persists rotated refresh + updates state with new access/exp', () async {
        await seedHeadlessBundle();
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');

        const expSeconds = 1900000000;
        final expectedExp = DateTime.fromMillisecondsSinceEpoch(expSeconds * 1000, isUtc: true);
        final newAccess = makeJwt({'sub': '42', 'exp': expSeconds});
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'new-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).refreshAccessToken();

        final cred = container.read(authProvider).value!.credential as JwtCredential;
        expect(cred.accessToken, newAccess);
        expect(cred.expiresAt, expectedExp);

        verify(mockSecureStorage.writeRefreshToken('new-refresh')).called(1);
        expect(await PreferenceHelper.asyncPref.getString(PREFS_ACCESS_TOKEN), newAccess);
        expect(
          await PreferenceHelper.asyncPref.getInt(PREFS_ACCESS_EXPIRES_AT),
          expectedExp.millisecondsSinceEpoch,
        );

        // The refresh request must carry the app User-Agent
        final headers =
            verify(
                  mockClient.post(
                    tRefresh,
                    headers: captureAnyNamed('headers'),
                    body: anyNamed('body'),
                  ),
                ).captured.last
                as Map<String, String>;
        expect(headers['user-agent'], contains('wger App'));
        expect(headers['accept'], 'application/json');
      });

      test('expiry follows the token lifetime on the local clock', () async {
        // exp is server time. A device clock running behind would take a token
        // for live that the server already refuses, and the pre-emptive refresh
        // would never fire, so the lifetime (exp - iat) is anchored locally.
        await seedHeadlessBundle();
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');
        // A server clock decades away from this device
        const iat = 1000000000;
        final newAccess = makeJwt({'sub': '42', 'iat': iat, 'exp': iat + 900});
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'new-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        final before = DateTime.now().toUtc();
        await container.read(authProvider.notifier).refreshAccessToken();

        final cred = container.read(authProvider).value!.credential as JwtCredential;
        expect(cred.expiresAt!.difference(before).inSeconds, closeTo(900, 10));
        expect(
          await PreferenceHelper.asyncPref.getInt(PREFS_ACCESS_EXPIRES_AT),
          cred.expiresAt!.millisecondsSinceEpoch,
        );
      });

      test('a refresh completing after the session ended is discarded', () async {
        // The result belongs to the session that started the request: writing
        // it would replant the tokens into the cleared storage and republish
        // the logged-in state
        await seedHeadlessBundle();
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');

        final gate = Completer<Response>();
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) => gate.future);

        final container = makeContainer();
        await container.read(authProvider.future);
        final notifier = container.read(authProvider.notifier);

        final refresh = notifier.refreshAccessToken();
        await pumpEventQueue();
        await notifier.clearSessionOnly();

        final newAccess = makeJwt({'exp': 1900000000});
        gate.complete(
          Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'new-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );
        await refresh;

        expect(container.read(authProvider).value!.isAuth, isFalse);
        verifyNever(mockSecureStorage.writeRefreshToken(any));
      });

      test('a hanging refresh POST times out and keeps the session', () {
        // Callers are deduplicated onto one in-flight refresh, so a POST that
        // never answers would block them all, PowerSync's credential fetch
        // included. The timeout must land in the keep-session branch.
        fakeAsync((async) {
          var seeded = false;
          seedHeadlessBundle().then((_) => seeded = true);
          async.flushMicrotasks();
          expect(seeded, isTrue);

          when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');
          when(
            mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer((_) => Completer<Response>().future);

          final container = makeContainer();
          AuthState? state;
          container.read(authProvider.future).then((s) => state = s);
          async.flushMicrotasks();
          expect(state, isNotNull);

          var completed = false;
          container.read(authProvider.notifier).refreshAccessToken().then((_) => completed = true);

          async.elapse(tokenRefreshTimeout - const Duration(seconds: 1));
          expect(completed, isFalse);

          async.elapse(const Duration(seconds: 2));
          expect(completed, isTrue);

          expect(container.read(authProvider).value!.isAuth, isTrue);
          verifyNever(mockSecureStorage.writeRefreshToken(any));
        });
      });

      test('clearSessionOnly keeps the DB-owner marker (the local DB is preserved)', () async {
        // An involuntary clear keeps the local DB on disk, so its owner marker
        // must survive too: it is what lets a *different* user signing in later
        // still trigger a wipe, and the same user skip it.
        await seedHeadlessBundle();
        await PreferenceHelper.asyncPref.setString(PREFS_DB_OWNER_USER_ID, '42');

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).clearSessionOnly();

        expect(await PreferenceHelper.asyncPref.getString(PREFS_DB_OWNER_USER_ID), '42');
      });

      test('parses access_token from data', () async {
        await seedHeadlessBundle();
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');

        final newAccess = makeJwt({'exp': 1900000000});
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'rotated-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).refreshAccessToken();

        expect(
          (container.read(authProvider).value!.credential as JwtCredential).accessToken,
          newAccess,
        );
        verify(mockSecureStorage.writeRefreshToken('rotated-refresh')).called(1);
      });

      test('response without rotated refresh leaves the stored refresh token alone', () async {
        await seedHeadlessBundle();
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');

        final newAccess = makeJwt({'exp': 1900000000});
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer(
          (_) async => Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).refreshAccessToken();

        verifyNever(mockSecureStorage.writeRefreshToken(any));
      });

      test('no refresh token in secure storage → clears session, keeps DB', () async {
        // PREFS_HAS_EVER_SYNCED is the signal that the next auto-login should
        // take the offline-friendly restored-session path; it must survive an
        // involuntary session clear so the cached DB stays usable on re-login.
        await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => null);

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).refreshAccessToken();

        expect(container.read(authProvider).value!.status, AuthStatus.loggedOut);
        expect(await PreferenceHelper.asyncPref.getBool(PREFS_HAS_EVER_SYNCED), true);
        verifyNever(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        );
      });

      test(
        'secure storage read throws (post-restore Keystore loss) → clears session, no throw',
        () async {
          // Android backup/restore onto a new device restores the encrypted refresh
          // token but not the Keystore key it was sealed with, so the read throws.
          // Must clear the session, not let the exception escape and loop into a
          // fatal dialog on every refresh attempt.
          await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
          when(
            mockSecureStorage.readRefreshToken(),
          ).thenThrow(PlatformException(code: 'BadPaddingException'));

          final container = makeContainer();
          await container.read(authProvider.future);

          // Must complete normally; before the fix the exception escaped here.
          await container.read(authProvider.notifier).refreshAccessToken();

          expect(container.read(authProvider).value!.status, AuthStatus.loggedOut);
          expect(await PreferenceHelper.asyncPref.getBool(PREFS_HAS_EVER_SYNCED), true);
          verifyNever(
            mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          );
        },
      );

      test('secure storage locked (iOS, device locked) → stays logged in, no request', () async {
        // The keychain refuses reads while the device is locked: the token is
        // still there, so the refresh waits for the next attempt (#1417).
        await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
        when(mockSecureStorage.readRefreshToken()).thenThrow(
          SecureStorageLockedException(PlatformException(code: 'locked', details: -25308)),
        );

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).refreshAccessToken();

        expect(container.read(authProvider).value!.status, AuthStatus.loggedIn);
        expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
        verifyNever(mockSecureStorage.deleteRefreshToken());
        verifyNever(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        );
      });

      test('rejected refresh token (400, 401, 403) → clears session, keeps DB', () async {
        // The refresh token is genuinely dead (expired server-side after a long
        // offline period, or rotated away). allauth's ErrorResponse is a 400.
        // We clear credentials + show a snackbar, but the local DB stays so the
        // user can re-authenticate without losing queued writes.
        for (final status in [400, 401, 403]) {
          await PreferenceHelper.asyncPref.setString(PREFS_ACCESS_TOKEN, accessToken);
          await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
          when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');
          when(
            mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer((_) async => Response('rejected', status));

          final container = makeContainer();
          await container.read(authProvider.future);
          await container.read(authProvider.notifier).refreshAccessToken();

          expect(
            container.read(authProvider).value!.status,
            AuthStatus.loggedOut,
            reason: 'status $status must end the session',
          );
          expect(await PreferenceHelper.asyncPref.getBool(PREFS_HAS_EVER_SYNCED), true);
        }
      });

      test('transient status (5xx, 408, 429) → stays logged in', () async {
        // A proxy answering 502 during a deploy or a restarting container says
        // nothing about the refresh token. Like a network error, the session
        // is kept and the next refresh tries again.
        for (final status in [500, 502, 503, 408, 429]) {
          when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');
          when(
            mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer((_) async => Response('unavailable', status));

          final container = makeContainer();
          await container.read(authProvider.future);
          await container.read(authProvider.notifier).refreshAccessToken();

          expect(
            container.read(authProvider).value!.status,
            AuthStatus.loggedIn,
            reason: 'status $status must keep the session',
          );
          expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
        }
      });

      test('rejected refresh completes even when the PowerSync disconnect hangs', () async {
        // Regression test for a deadlock: the disconnect can block on a sync
        // fetch that awaits this same single-flight refresh, so the session
        // reset must not await it. The refresh must finish and clear the
        // session even when the disconnect never completes.
        await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response('Bad Request', 400));

        final session = _HangingPowerSyncSession();
        final container = makeContainer(
          overrides: [powerSyncSessionProvider.overrideWithValue(session)],
        );
        await container.read(authProvider.future);
        final notifier = container.read(authProvider.notifier);

        // Before the fix this future never completed.
        await notifier.refreshAccessToken().timeout(const Duration(seconds: 5));

        expect(container.read(authProvider).value!.status, AuthStatus.loggedOut);
        expect(session.disconnectCalls, 1);
      });

      test('network error → stays logged in', () async {
        // Pure offline case: we cannot conclude anything about the validity of
        // the refresh token, so keep the session intact and let the user keep
        // accessing local data.
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenThrow(http.ClientException('SocketException: connection refused'));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).refreshAccessToken();

        expect(container.read(authProvider).value!.status, AuthStatus.loggedIn);
      });

      test('200 without tokens (captive portal, bot filter) → stays logged in', () async {
        // The answer may not come from the server at all, so it says nothing
        // about the refresh token.
        for (final body in [
          jsonEncode({'status': 200}),
          '<html>Sign in to Wi-Fi</html>',
        ]) {
          await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
          when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');
          when(
            mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer((_) async => Response(body, 200));

          final container = makeContainer();
          await container.read(authProvider.future);
          await container.read(authProvider.notifier).refreshAccessToken();

          expect(container.read(authProvider).value!.status, AuthStatus.loggedIn, reason: body);
          expect(await PreferenceHelper.asyncPref.containsKey(PREFS_ACCESS_TOKEN), true);
          verifyNever(mockSecureStorage.deleteRefreshToken());
        }
      });

      test('single-flight: concurrent callers share one HTTP request', () async {
        await seedHeadlessBundle();
        when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'old-refresh');

        // Hold the response so both calls overlap.
        final completer = Completer<Response>();
        when(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) => completer.future);

        final container = makeContainer();
        await container.read(authProvider.future);
        final notifier = container.read(authProvider.notifier);

        final f1 = notifier.refreshAccessToken();
        final f2 = notifier.refreshAccessToken();

        final newAccess = makeJwt({'exp': 1900000000});
        completer.complete(
          Response(
            jsonEncode({
              'status': 200,
              'data': {'access_token': newAccess, 'refresh_token': 'new-refresh'},
              'meta': {'is_authenticated': true},
            }),
            200,
          ),
        );
        await Future.wait([f1, f2]);

        verify(
          mockClient.post(tRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
        ).called(1);
      });
    });

    group('involuntary logout surfacing', () {
      /// Replaces the legacy seed from setUp with a restored headless-JWT
      /// session whose access token expires at [expiresAt].
      Future<void> seedJwtSession({required DateTime expiresAt}) async {
        final prefs = PreferenceHelper.asyncPref;
        await prefs.setString(
          PREFS_ACCESS_TOKEN,
          makeJwt({'sub': '42', 'exp': expiresAt.millisecondsSinceEpoch ~/ 1000}),
        );
        await prefs.setInt(PREFS_ACCESS_EXPIRES_AT, expiresAt.millisecondsSinceEpoch);
        await prefs.setString(PREFS_SERVER_URL, serverUrl);
      }

      setUp(() async {
        await PreferenceHelper.asyncPref.setBool(PREFS_HAS_EVER_SYNCED, true);
      });

      test('revalidation rejection sets sessionExpired for the login screen', () async {
        when(
          mockClient.get(tProbe, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('Unauthorized', 401));

        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;

        final state = container.read(authProvider).value;
        expect(state?.status, AuthStatus.loggedOut);
        expect(state?.sessionExpired, true);
      });

      test('user-driven logout does not set sessionExpired', () async {
        final container = makeContainer();
        await container.read(authProvider.future);
        await container.read(authProvider.notifier).revalidationDone;
        await container.read(authProvider.notifier).logout();

        final state = container.read(authProvider).value;
        expect(state?.status, AuthStatus.loggedOut);
        expect(state?.sessionExpired, false);
      });

      test(
        'app resume with a stale token revalidates; a rejected refresh ends the session',
        () async {
          // The access token expires inside the pre-emptive refresh leeway, so
          // the startup revalidation and the resume hook both treat it as stale.
          final expiry = DateTime.now().add(const Duration(seconds: 10));
          await seedJwtSession(expiresAt: expiry);
          when(mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'stored-refresh');

          // Startup revalidation refreshes successfully; the minted token is
          // again short-lived so the resume hook sees it as stale too.
          final freshJwt = makeJwt({'sub': '42', 'exp': expiry.millisecondsSinceEpoch ~/ 1000});
          when(
            mockClient.post(tHeadlessRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer(
            (_) async => Response(
              jsonEncode({
                'status': 200,
                'data': {'access_token': freshJwt, 'refresh_token': 'rotated'},
              }),
              200,
            ),
          );

          final container = makeContainer();
          await container.read(authProvider.future);
          await container.read(authProvider.notifier).revalidationDone;
          expect(container.read(authProvider).value?.status, AuthStatus.loggedIn);

          // The server now rejects the refresh token (expired server-side).
          when(
            mockClient.post(tHeadlessRefresh, headers: anyNamed('headers'), body: anyNamed('body')),
          ).thenAnswer((_) async => Response('{"status": 400}', 400));

          // Background -> foreground transition must trigger the resume hook.
          // The intermediate states mirror what the engine dispatches; jumping
          // straight to resumed would violate AppLifecycleListener's asserts.
          final binding = TestWidgetsFlutterBinding.instance;
          binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await container.read(authProvider.notifier).revalidationDone;

          final state = container.read(authProvider).value;
          expect(state?.status, AuthStatus.loggedOut);
          expect(state?.sessionExpired, true);
        },
      );
    });
  });
}

/// Connectivity stub backed by a caller-controlled stream so reconnect events
/// can be driven from inside a test.
class _StreamFakeConnectivity extends ConnectivityPlatform with MockPlatformInterfaceMixin {
  _StreamFakeConnectivity(this._stream);

  final Stream<List<ConnectivityResult>> _stream;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => const [ConnectivityResult.wifi];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => _stream;
}
