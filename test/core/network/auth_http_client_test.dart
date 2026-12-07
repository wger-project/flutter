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

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/network/auth_http_client.dart';
import 'package:wger/core/network/auth_notifier.dart';
import 'package:wger/core/network/auth_state.dart';
import 'package:wger/core/network/network_provider.dart'
    show ReachabilityReportingClient, authHttpClientProvider;

import 'auth_http_client_test.mocks.dart';

/// Records the calls the provider's closures are supposed to route to the
/// notifier, and hands out a credential that a refresh can replace.
class _RecordingAuthNotifier extends AuthNotifier {
  _RecordingAuthNotifier(this._initial);

  AuthState _initial;
  int refreshCalls = 0;
  int clearSessionCalls = 0;
  AuthState? refreshResult;

  @override
  Future<AuthState> build() async => _initial;

  @override
  Future<void> refreshAccessToken() async {
    refreshCalls++;
    final refreshed = refreshResult;
    if (refreshed != null) {
      _initial = refreshed;
      state = AsyncData(refreshed);
    }
  }

  @override
  Future<void> clearSessionOnly() async {
    clearSessionCalls++;
    _initial = const AuthState();
    state = const AsyncData(AuthState());
  }
}

/// What SimpleJWT answers with when the access token has expired.
const tokenNotValid =
    '{"detail":"Given token not valid for any token type",'
    '"code":"token_not_valid",'
    '"messages":[{"token_class":"AccessToken","token_type":"access",'
    '"message":"Token is expired"}]}';

@GenerateMocks([http.Client])
void main() {
  // The provider's onSessionExpired shows a snackbar through
  // scaffoldMessengerKey. Initialising the binding makes that key return null
  // (no widget tree), so the snackbar is skipped instead of throwing.
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockClient inner;
  late AuthState? auth;
  late int refreshCalls;
  late int sessionExpiredCalls;
  Future<void> Function() onRefresh = () async {};

  AuthHttpClient buildClient() => AuthHttpClient(
    inner: inner,
    readAuth: () => auth,
    refresh: () async {
      refreshCalls++;
      await onRefresh();
    },
    onSessionExpired: () async {
      sessionExpiredCalls++;
      auth = const AuthState();
    },
  );

  /// Stubs a single response and returns the headers captured from the
  /// matching inner-client invocation.
  Future<Map<String, String>> sendAndCapture(
    http.BaseRequest request, {
    int statusCode = 200,
    String body = '',
  }) async {
    when(inner.send(any)).thenAnswer(
      (inv) async => http.StreamedResponse(
        Stream.value(body.codeUnits),
        statusCode,
      ),
    );
    await buildClient().send(request);
    final captured = verify(inner.send(captureAny)).captured.last as http.BaseRequest;
    return captured.headers;
  }

  setUp(() {
    inner = MockClient();
    auth = null;
    refreshCalls = 0;
    sessionExpiredCalls = 0;
    onRefresh = () async {};
  });

  group('header injection', () {
    test('JWT credential → Authorization: Bearer <access>', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'jwt-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );

      final headers = await sendAndCapture(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(headers[HttpHeaders.authorizationHeader], 'Bearer jwt-access');
      expect(refreshCalls, 0);
    });

    test('no auth state → no Authorization header set', () async {
      auth = null;
      final headers = await sendAndCapture(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );
      expect(headers.containsKey(HttpHeaders.authorizationHeader), isFalse);
    });

    test('logged-out state (no credential) → no Authorization header set', () async {
      auth = const AuthState();
      final headers = await sendAndCapture(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );
      expect(headers.containsKey(HttpHeaders.authorizationHeader), isFalse);
    });
  });

  group('pre-emptive refresh', () {
    test('fires when accessExpiresAt is within the leeway window', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(seconds: 5)),
        ),
      );
      onRefresh = () async {
        auth = AuthState(
          credential: JwtCredential(
            accessToken: 'new-access',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
      };

      final headers = await sendAndCapture(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(refreshCalls, 1);
      expect(headers[HttpHeaders.authorizationHeader], 'Bearer new-access');
    });

    test('does not fire when accessExpiresAt is far in the future', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'fresh-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );

      await sendAndCapture(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(refreshCalls, 0);
    });

    test('does not fire when accessExpiresAt is null', () async {
      auth = const AuthState(credential: JwtCredential(accessToken: 'opaque-jwt'));

      await sendAndCapture(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(refreshCalls, 0);
    });
  });

  group('refresh and retry on a refused credential', () {
    Future<http.StreamedResponse> stubTwoResponses(
      http.StreamedResponse first,
      http.StreamedResponse second,
    ) {
      var call = 0;
      when(inner.send(any)).thenAnswer((_) async {
        call++;
        return call == 1 ? first : second;
      });
      return Future.value(first);
    }

    test('replayable Request: refresh + retry succeeds → returns retry response', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      onRefresh = () async {
        auth = AuthState(
          credential: JwtCredential(
            accessToken: 'new-access',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
      };
      await stubTwoResponses(
        http.StreamedResponse(Stream.value(<int>[]), 401),
        http.StreamedResponse(Stream.value('OK'.codeUnits), 200),
      );

      final request = http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/'))
        ..body = 'irrelevant';
      final response = await buildClient().send(request);

      expect(response.statusCode, 200);
      expect(refreshCalls, 1);

      final captured = verify(inner.send(captureAny)).captured;
      expect(captured.length, 2);
      expect(
        (captured[0] as http.BaseRequest).headers[HttpHeaders.authorizationHeader],
        'Bearer old-access',
      );
      expect(
        (captured[1] as http.BaseRequest).headers[HttpHeaders.authorizationHeader],
        'Bearer new-access',
      );
    });

    test('replayable Request: a retried POST carries the original body', () async {
      // Without the copied body the retry would reach the server as an empty
      // POST: a save made just as the token expired would be lost
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      onRefresh = () async {
        auth = AuthState(
          credential: JwtCredential(
            accessToken: 'new-access',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
      };
      await stubTwoResponses(
        http.StreamedResponse(Stream.value(<int>[]), 401),
        http.StreamedResponse(Stream.value('{"id":7}'.codeUnits), 201),
      );

      const payload = '{"name":"Bankdrücken","weight":80.5}';
      final url = Uri.parse('https://wger.example/api/v2/routine/');
      final request = http.Request('POST', url)
        ..headers[HttpHeaders.contentTypeHeader] = 'application/json; charset=utf-8'
        ..body = payload;
      final response = await buildClient().send(request);

      expect(response.statusCode, 201);
      final retry = verify(inner.send(captureAny)).captured[1] as http.Request;
      expect(retry, isNot(same(request)));
      expect(retry.method, 'POST');
      expect(retry.url, url);
      expect(retry.body, payload);
      expect(retry.headers[HttpHeaders.contentTypeHeader], 'application/json; charset=utf-8');
      expect(retry.headers[HttpHeaders.authorizationHeader], 'Bearer new-access');
    });

    test('replayable Request: retry also 401 → session expired + synthetic 401', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      onRefresh = () async {
        auth = AuthState(
          credential: JwtCredential(
            accessToken: 'new-access',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
      };
      await stubTwoResponses(
        http.StreamedResponse(Stream.value(<int>[]), 401),
        http.StreamedResponse(Stream.value(<int>[]), 401),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 401);
      expect(refreshCalls, 1);
      expect(sessionExpiredCalls, 1);
    });

    test('refresh that returns no fresh access token → synthetic 401, no retry', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      onRefresh = () async {
        // Simulates a refresh that gave up and logged out.
        auth = const AuthState();
      };
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), 401),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 401);
      expect(refreshCalls, 1);
      verify(inner.send(any)).called(1); // No retry attempted.
    });

    test('refresh that leaves the credential untouched → 401 through, no logout', () async {
      // What _runRefresh does on a network error: it keeps the session so
      // local data stays accessible. A retry with the very same token can
      // only 401 again, which must not count as a revoked session
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      // The default onRefresh is a no-op, like a refresh that failed on the
      // network and returned without touching the credential
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), 401),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 401);
      expect(refreshCalls, 1);
      expect(sessionExpiredCalls, 0);
      verify(inner.send(any)).called(1); // No retry with the same token.
    });

    test('401 without a credential → no retry, original 401 surfaces', () async {
      auth = const AuthState();
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), 401),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 401);
      expect(refreshCalls, 0);
    });

    test('403 for an expired token → refresh + retry, like a 401', () async {
      // The API answers an expired token with 403, not 401, because
      // SessionAuthentication runs first. Without this the stale token is never
      // renewed and every request keeps failing (issue #1350).
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'expired-access',
          // Already past, as it is when a refresh failed on the network and the
          // offline carve-out kept the token
          expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        ),
      );
      // The pre-emptive refresh fails on the network and keeps the token (the
      // carve-out); only the refresh after the 403 delivers
      onRefresh = () async {
        if (refreshCalls == 1) {
          return;
        }
        auth = AuthState(
          credential: JwtCredential(
            accessToken: 'new-access',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
      };
      var call = 0;
      when(inner.send(any)).thenAnswer(
        (_) async => ++call == 1
            ? http.StreamedResponse(Stream.value(tokenNotValid.codeUnits), 403)
            : http.StreamedResponse(Stream.value('OK'.codeUnits), 200),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 200);
      // Once pre-emptively for the expired token, once for the 403
      expect(refreshCalls, 2);
      final captured = verify(inner.send(captureAny)).captured;
      expect(
        (captured.first as http.BaseRequest).headers[HttpHeaders.authorizationHeader],
        'Bearer expired-access',
      );
      expect(
        (captured.last as http.BaseRequest).headers[HttpHeaders.authorizationHeader],
        'Bearer new-access',
      );
    });

    test('403 for an expired token that survives the refresh → session revoked', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      onRefresh = () async {
        auth = AuthState(
          credential: JwtCredential(
            accessToken: 'new-access',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
      };
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(tokenNotValid.codeUnits), 403),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 401);
      expect(refreshCalls, 1);
      expect(sessionExpiredCalls, 1);
    });

    test('403 without the token_not_valid body → no refresh, response unchanged', () async {
      // A permission denial, or the plain 403 of a request the server saw as
      // anonymous. Refreshing would not help and logging the user out is wrong,
      // so the body has to reach the caller untouched.
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      const body = '{"detail":"You do not have permission to perform this action."}';
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(body.codeUnits), 403),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 403);
      expect(await response.stream.bytesToString(), body);
      expect(refreshCalls, 0);
      expect(sessionExpiredCalls, 0);
      verify(inner.send(any)).called(1);
    });

    test('403 with a non-JSON body → no refresh, response unchanged', () async {
      // What a proxy in front of the server answers with, and what Django's
      // own HttpResponseForbidden looks like
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value('<h1>Forbidden</h1>'.codeUnits), 403),
      );

      final response = await buildClient().send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 403);
      expect(await response.stream.bytesToString(), '<h1>Forbidden</h1>');
      expect(refreshCalls, 0);
    });

    test('MultipartRequest 401 → no retry (body not replayable)', () async {
      auth = AuthState(
        credential: JwtCredential(
          accessToken: 'old-access',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
      );
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), 401),
      );

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://wger.example/api/v2/exerciseimage/'),
      )..fields['name'] = 'test';
      final response = await buildClient().send(request);

      expect(response.statusCode, 401);
      expect(refreshCalls, 0);
      verify(inner.send(any)).called(1);
    });
  });

  group('authenticatedHttpClientProvider', () {
    // The tests above build the client with hand-written closures. These cover
    // the wiring the app actually runs: the closures the provider hands to
    // AuthHttpClient have to reach the notifier, or every request goes out
    // unauthenticated and an expired session is never noticed.
    late _RecordingAuthNotifier notifier;

    test('the raw client is wrapped for reachability reporting', () {
      // Wrapping sits at the bottom of the stack, so login and refresh
      // traffic through the raw client feeds the network status as well.
      final container = ProviderContainer.test();
      expect(container.read(authHttpClientProvider), isA<ReachabilityReportingClient>());
    });

    JwtCredential jwt(String token) => JwtCredential(
      accessToken: token,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );

    http.Client buildFromProvider(AuthState initial) {
      notifier = _RecordingAuthNotifier(initial);
      final container = ProviderContainer.test(
        overrides: [
          authHttpClientProvider.overrideWithValue(inner),
          authProvider.overrideWith(() => notifier),
        ],
      );
      // The provider reads authProvider synchronously, so the state has to be
      // resolved before the first request
      container.read(authProvider);
      return container.read(authenticatedHttpClientProvider);
    }

    test('signs requests with the credential held by authProvider', () async {
      final client = buildFromProvider(AuthState(credential: jwt('from-notifier')));
      await pumpEventQueue();
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), 200),
      );

      await client.send(http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')));

      final captured = verify(inner.send(captureAny)).captured.single as http.BaseRequest;
      expect(captured.headers[HttpHeaders.authorizationHeader], 'Bearer from-notifier');
    });

    test('a 401 refreshes through the notifier and retries with the new token', () async {
      final client = buildFromProvider(AuthState(credential: jwt('stale')));
      await pumpEventQueue();
      notifier.refreshResult = AuthState(credential: jwt('refreshed'));
      var call = 0;
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), ++call == 1 ? 401 : 200),
      );

      final response = await client.send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 200);
      expect(notifier.refreshCalls, 1);
      final captured = verify(inner.send(captureAny)).captured;
      expect(
        (captured.last as http.BaseRequest).headers[HttpHeaders.authorizationHeader],
        'Bearer refreshed',
      );
    });

    test('a 401 that survives the refresh clears the session', () async {
      final client = buildFromProvider(AuthState(credential: jwt('stale')));
      await pumpEventQueue();
      notifier.refreshResult = AuthState(credential: jwt('also-stale'));
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), 401),
      );

      final response = await client.send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 401);
      expect(notifier.clearSessionCalls, 1);
    });

    test('a 401 whose refresh does not deliver keeps the session', () async {
      final client = buildFromProvider(AuthState(credential: jwt('stale')));
      await pumpEventQueue();
      // refreshResult stays null: the notifier hit a network error on the
      // refresh endpoint and kept the session for offline use
      when(inner.send(any)).thenAnswer(
        (_) async => http.StreamedResponse(Stream.value(<int>[]), 401),
      );

      final response = await client.send(
        http.Request('GET', Uri.parse('https://wger.example/api/v2/routine/')),
      );

      expect(response.statusCode, 401);
      expect(notifier.refreshCalls, 1);
      expect(notifier.clearSessionCalls, 0);
      verify(inner.send(any)).called(1);
    });
  });
}
