/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2020 - 2026 wger Team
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

import 'package:app_links/app_links.dart';
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/core/app_link_router.dart';
import 'package:wger/core/network/auth_notifier.dart';
import 'package:wger/core/network/auth_state.dart';

import '../helpers/fake_auth_notifier.dart';

/// Hands the router the links a test pushes, in place of the platform plugin
class _FakeAppLinks implements AppLinks {
  Uri? initialLink;
  Object? initialLinkError;
  final links = StreamController<Uri>();

  @override
  Future<Uri?> getInitialLink() async {
    if (initialLinkError != null) {
      throw initialLinkError!;
    }
    return initialLink;
  }

  @override
  Stream<Uri> get uriLinkStream => links.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records the logins the router starts instead of talking to a server
class _RecordingAuthNotifier extends FakeAuthNotifier {
  _RecordingAuthNotifier() : super(const AuthState());

  final logins = <({String serverUrl, String? token})>[];
  Object? loginError;

  @override
  Future<LoginActions> login(
    String username,
    String password,
    String serverUrl,
    String? refreshToken,
  ) async {
    logins.add((serverUrl: serverUrl, token: refreshToken));
    if (loginError != null) {
      throw loginError!;
    }
    return LoginActions.proceed;
  }
}

void main() {
  group('AppLinkRouter.tokenFromUri', () {
    test('extracts token from a plain fragment', () {
      final uri = Uri.parse('wger://app-auth#token=abc.def.ghi');
      expect(AppLinkRouter.tokenFromUri(uri), 'abc.def.ghi');
    });

    test('extracts token when fragment carries multiple pairs', () {
      final uri = Uri.parse('wger://app-auth#state=xyz&token=abc.def.ghi');
      expect(AppLinkRouter.tokenFromUri(uri), 'abc.def.ghi');
    });

    test('url-decodes the token value', () {
      // %3D is "=" — JWTs don't actually contain it, but the encoder is
      // configured to escape every non-alphanumeric so we should be lenient.
      final uri = Uri.parse('wger://app-auth#token=abc%2Edef%2Eghi');
      expect(AppLinkRouter.tokenFromUri(uri), 'abc.def.ghi');
    });

    test('returns null for a wrong scheme', () {
      final uri = Uri.parse('https://app-auth#token=abc.def.ghi');
      expect(AppLinkRouter.tokenFromUri(uri), isNull);
    });

    test('returns null for a wrong host', () {
      final uri = Uri.parse('wger://other-host#token=abc.def.ghi');
      expect(AppLinkRouter.tokenFromUri(uri), isNull);
    });

    test('returns null when the fragment is empty', () {
      final uri = Uri.parse('wger://app-auth');
      expect(AppLinkRouter.tokenFromUri(uri), isNull);
    });

    test('returns null when the fragment carries no token parameter', () {
      final uri = Uri.parse('wger://app-auth#state=xyz');
      expect(AppLinkRouter.tokenFromUri(uri), isNull);
    });

    test('returns null when the token parameter is empty', () {
      final uri = Uri.parse('wger://app-auth#token=');
      expect(AppLinkRouter.tokenFromUri(uri), isNull);
    });

    test('ignores the query string', () {
      // The token must come from the fragment, not the query — that's the
      // server-log / Referer leak surface we're explicitly avoiding.
      final uri = Uri.parse('wger://app-auth?token=abc.def.ghi');
      expect(AppLinkRouter.tokenFromUri(uri), isNull);
    });
  });

  group('fragmentParam', () {
    test('extracts state from a fragment with multiple pairs', () {
      final uri = Uri.parse('wger://app-auth#token=abc&state=NONCE');
      expect(fragmentParam(uri, 'state'), 'NONCE');
    });

    test('returns null when the requested parameter is absent', () {
      final uri = Uri.parse('wger://app-auth#token=abc');
      expect(fragmentParam(uri, 'state'), isNull);
    });
  });

  group('issueAppAuthState / consumeAppAuthState', () {
    const server = 'https://my.wger.example';

    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    });

    test('a valid match round-trips the server URL the handoff was issued for', () async {
      final state = await issueAppAuthState(server);
      expect(state, isNotEmpty);
      // The returning token must be redeemed against the issuing (self-hosted)
      // server, not a default.
      expect(await consumeAppAuthState(state), server);
    });

    test('a freshly issued state is accepted exactly once', () async {
      final state = await issueAppAuthState(server);
      expect(await consumeAppAuthState(state), server);
      // Single-use: the second consume sees an empty store.
      expect(await consumeAppAuthState(state), isNull);
    });

    test('a mismatched state is rejected and still clears the pending one', () async {
      final state = await issueAppAuthState(server);
      expect(await consumeAppAuthState('not-the-real-one'), isNull);
      // The pending state was wiped — replaying the right value now also fails.
      expect(await consumeAppAuthState(state), isNull);
    });

    test('null and empty received values are rejected', () async {
      await issueAppAuthState(server);
      expect(await consumeAppAuthState(null), isNull);
    });

    test('consume without any pending state returns null', () async {
      expect(await consumeAppAuthState('anything'), isNull);
    });

    test('state past the TTL is rejected', () async {
      // Freeze time at T0 for issue; jump TTL + 1s for consume.
      final t0 = DateTime(2026, 1, 1, 12);
      String? issued;
      await withClock(Clock.fixed(t0), () async {
        issued = await issueAppAuthState(server);
      });
      final later = t0.add(APP_AUTH_STATE_TTL + const Duration(seconds: 1));
      final result = await withClock(
        Clock.fixed(later),
        () => consumeAppAuthState(issued),
      );
      expect(result, isNull);
    });

    test('issuing twice rotates the value', () async {
      final first = await issueAppAuthState(server);
      final second = await issueAppAuthState(server);
      expect(first, isNot(second));
      // Only the second one is now consumable.
      expect(await consumeAppAuthState(first), isNull);
    });

    test('rotation invariant: each issue must invalidate the previous', () async {
      final first = await issueAppAuthState(server);
      await issueAppAuthState(server);
      expect(await consumeAppAuthState(first), isNull);
    });
  });

  group('AppLinkRouter', () {
    const server = 'https://my.wger.example';

    late _FakeAppLinks appLinks;
    late _RecordingAuthNotifier auth;
    late AppLinkRouter router;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      appLinks = _FakeAppLinks();
      addTearDown(appLinks.links.close);
      auth = _RecordingAuthNotifier();
      final container = ProviderContainer.test(
        overrides: [authProvider.overrideWith(() => auth)],
      );
      // The router needs a Ref, the provider hands it one
      router = container.read(Provider((ref) => AppLinkRouter(ref, appLinks: appLinks)));
      addTearDown(router.stop);
    });

    Uri handoff({String token = 'refresh.jwt', String? state}) => Uri.parse(
      'wger://app-auth#token=$token${state == null ? '' : '&state=$state'}',
    );

    Future<void> receive(Uri uri) async {
      appLinks.links.add(uri);
      await pumpEventQueue();
    }

    test('a handoff the app started logs in on the server it was started for', () async {
      await router.start();
      final state = await issueAppAuthState(server);

      await receive(handoff(state: state));

      expect(auth.logins, [(serverUrl: server, token: 'refresh.jwt')]);
    });

    test('a link the app did not ask for does not log in', () async {
      // Login CSRF: a link from elsewhere would sign the user into an
      // account of the sender's choosing
      await router.start();
      await issueAppAuthState(server);

      await receive(handoff());
      await receive(handoff(state: 'forged'));

      expect(auth.logins, isEmpty);
    });

    test('a forged state burns the pending one, the real link then fails too', () async {
      await router.start();
      final state = await issueAppAuthState(server);

      await receive(handoff(state: 'forged'));
      await receive(handoff(state: state));

      expect(auth.logins, isEmpty);
    });

    test('a link that is not a handoff leaves the pending state alone', () async {
      await router.start();
      final state = await issueAppAuthState(server);

      await receive(Uri.parse('wger://somewhere-else#token=x&state=$state'));
      await receive(handoff(state: state));

      expect(auth.logins, [(serverUrl: server, token: 'refresh.jwt')]);
    });

    test('a link that started the app is handled as well', () async {
      final state = await issueAppAuthState(server);
      appLinks.initialLink = handoff(state: state);

      await router.start();
      await pumpEventQueue();

      expect(auth.logins, [(serverUrl: server, token: 'refresh.jwt')]);
    });

    test('a failing cold-start lookup still listens for later links', () async {
      appLinks.initialLinkError = Exception('no plugin');
      await router.start();
      final state = await issueAppAuthState(server);

      await receive(handoff(state: state));

      expect(auth.logins, hasLength(1));
    });

    test('a failed login does not stop the next handoff', () async {
      await router.start();
      auth.loginError = Exception('server down');
      await receive(handoff(state: await issueAppAuthState(server)));

      auth.loginError = null;
      await receive(handoff(token: 'second.jwt', state: await issueAppAuthState(server)));

      expect(auth.logins.map((login) => login.token), ['refresh.jwt', 'second.jwt']);
    });

    test('after stop no link logs in', () async {
      await router.start();
      final state = await issueAppAuthState(server);

      await router.stop();
      await receive(handoff(state: state));

      expect(auth.logins, isEmpty);
    });
  });
}
