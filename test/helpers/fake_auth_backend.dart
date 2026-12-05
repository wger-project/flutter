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
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/shared_preferences.dart';

/// The server the auth tests talk to.
const testServerUrl = 'https://wger.example';

/// Where that server says its PowerSync instance lives.
const testPowerSyncUrl = 'https://ps.example/';

/// Builds a JWT-shaped string with [payload]. The signature is a sham, the
/// app only decodes the middle segment.
String makeJwt(Map<String, dynamic> payload) {
  String enc(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${enc({'alg': 'HS256', 'typ': 'JWT'})}.${enc(payload)}.signature';
}

/// The endpoints the auth flow calls on its way to a logged-in state.
class AuthBackendUris {
  const AuthBackendUris({this.serverUrl = testServerUrl, this.powerSyncUrl = testPowerSyncUrl});

  final String serverUrl;
  final String powerSyncUrl;

  Uri get version => Uri.parse('$serverUrl/api/v2/version/');
  Uri get minAppVersion => Uri.parse('$serverUrl/api/v2/min-app-version/');

  /// Registered without a trailing slash on the Django side.
  Uri get powerSyncToken => Uri.parse('$serverUrl/api/v2/powersync-token');
  Uri get liveness => Uri.parse('${powerSyncUrl}probes/liveness');

  /// Where the app looks when the advertised PowerSync URL fails its probe.
  Uri get fallbackLiveness => Uri.parse('$serverUrl/ps/probes/liveness');

  /// The authenticated request a restored session checks its token with.
  Uri get probe => Uri.parse('$serverUrl/api/v2/routine/?limit=1');

  Uri get headlessLogin => Uri.parse('$serverUrl/allauth/app/v1/auth/login');
  Uri get headlessSignup => Uri.parse('$serverUrl/allauth/app/v1/auth/signup');
  Uri get headlessRefresh => Uri.parse('$serverUrl/allauth/app/v1/tokens/refresh');
  Uri get mfaAuthenticate => Uri.parse('$serverUrl/allauth/app/v1/auth/2fa/authenticate');
}

/// Stubs the gating chain of a healthy server on [client]: a recent server
/// version, an old enough minimum app version, a PowerSync token and a live
/// PowerSync instance. Tests override what they exercise afterwards; with
/// mockito the stub set last wins, so a catch-all `get(any)` goes before this.
///
/// Stubs that need `any` for a non-nullable parameter stay in the test: only
/// the generated mock classes, which are per test file, accept it.
void stubAuthBackend(http.Client client, {AuthBackendUris uris = const AuthBackendUris()}) {
  when(client.get(uris.version)).thenAnswer((_) async => http.Response('"99.99.99"', 200));
  when(client.get(uris.minAppVersion)).thenAnswer((_) async => http.Response('"0.0.1"', 200));
  when(client.get(uris.powerSyncToken, headers: anyNamed('headers'))).thenAnswer(
    (_) async => http.Response(
      jsonEncode({'token': 'ps-jwt', 'powersync_url': uris.powerSyncUrl}),
      200,
    ),
  );
  when(client.get(uris.liveness)).thenAnswer((_) async => http.Response('OK', 200));
}

/// Persists a logged-in session, so the auth notifier auto-logs in on build.
///
/// The token expires an hour after `clock.now()`, the clock the app checks it
/// against, so no test trips the pre-emptive refresh unless it seeds its own,
/// also under a fixed clock.
Future<void> seedSavedLogin({
  String serverUrl = testServerUrl,
  String accessToken = 'access-token-12345',
}) async {
  final prefs = PreferenceHelper.asyncPref;
  await prefs.setString(PREFS_ACCESS_TOKEN, accessToken);
  await prefs.setInt(
    PREFS_ACCESS_EXPIRES_AT,
    clock.now().add(const Duration(hours: 1)).millisecondsSinceEpoch,
  );
  await prefs.setString(PREFS_SERVER_URL, serverUrl);
}

/// A temp directory behind `path_provider`'s application support directory,
/// where the app keeps (and on logout wipes) the PowerSync database.
class FakePathProvider {
  FakePathProvider._(this.dir);

  static const _channel = MethodChannel('plugins.flutter.io/path_provider');

  /// The directory the app sees as its support directory.
  final Directory dir;

  /// Makes the lookup throw, to exercise a failed wipe.
  bool failLookup = false;

  /// Installs the fake for the current test; it and its directory are removed
  /// when the test ends. Call from `setUp` or a test body.
  static FakePathProvider install({String prefix = 'wger_test'}) {
    final fake = FakePathProvider._(Directory.systemTemp.createTempSync(prefix));
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      if (fake.failLookup) {
        throw PlatformException(code: 'unavailable', message: 'simulated path lookup failure');
      }
      return call.method == 'getApplicationSupportDirectory' ? fake.dir.path : null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(_channel, null);
      if (fake.dir.existsSync()) {
        fake.dir.deleteSync(recursive: true);
      }
    });
    return fake;
  }
}
