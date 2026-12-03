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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:wger/core/network/auth_notifier.dart';
import 'package:wger/core/network/auth_state.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/widgets/about.dart';
import 'package:wger/features/exercises/screens/add_exercise_screen.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../helpers/fake_auth_notifier.dart';
import '../../helpers/pump_app.dart';

class _FakeUrlLauncher extends Fake with MockPlatformInterfaceMixin implements UrlLauncherPlatform {
  final launched = <String>[];

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

void main() {
  final i18n = AppLocalizationsEn();

  late _FakeUrlLauncher launcher;

  setUp(() {
    launcher = _FakeUrlLauncher();
    final original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = original);
  });

  final app = PackageInfo(
    appName: 'wger',
    packageName: 'de.wger.flutter',
    version: '1.2.3',
    buildNumber: '45',
  );

  Future<void> pumpAbout(
    WidgetTester tester, {
    String? serverUrl = 'https://my.wger.example/sub',
    bool online = true,
  }) async {
    await pumpApp(
      tester,
      const AboutPage(),
      overrides: [
        authProvider.overrideWith(
          () => FakeAuthNotifier(
            AuthState(
              status: AuthStatus.loggedIn,
              serverUrl: serverUrl,
              serverVersion: '2.5',
              applicationVersion: app,
            ),
          ),
        ),
        networkStatusProvider.overrideWithValue(online),
      ],
      routes: {AddExerciseScreen.routeName: (_) => const Text('add exercise screen')},
      locale: const Locale('en'),
      // Tall enough to show the whole page without scrolling
      size: const Size(800, 2400),
    );
  }

  testWidgets('shows the app and the server version', (tester) async {
    await pumpAbout(tester);

    expect(find.text('App: 1.2.3\nServer: 2.5'), findsOneWidget);
  });

  testWidgets('the privacy policy is the one of the connected server', (tester) async {
    // The terms are the operator's: a self-hosted instance has its own
    await pumpAbout(tester);

    await tester.tap(find.text(i18n.aboutPrivacyPolicyTitle));
    await tester.pumpAndSettle();

    expect(launcher.launched, ['https://my.wger.example/sub/software/terms-of-service']);
  });

  testWidgets('no privacy policy without a server', (tester) async {
    await pumpAbout(tester, serverUrl: null);

    expect(find.text(i18n.aboutPrivacyPolicyTitle), findsNothing);
  });

  testWidgets('the bug report names the server version', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'wger',
      packageName: 'de.wger.flutter',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
    await pumpAbout(tester);

    await tester.tap(find.text(i18n.aboutBugsListTitle));
    await tester.pumpAndSettle();

    final url = Uri.parse(launcher.launched.single);
    expect(url.host, 'github.com');
    expect(url.queryParameters['server-version'], '2.5');
    expect(url.queryParameters['app-version'], startsWith('1.2.3+45'));
  });

  testWidgets('contributing an exercise opens the form while online', (tester) async {
    await pumpAbout(tester);

    await tester.tap(find.text(i18n.contributeExercise));
    await tester.pumpAndSettle();

    expect(find.text('add exercise screen'), findsOneWidget);
  });

  testWidgets('contributing an exercise is disabled while offline', (tester) async {
    // The submission needs the server, the add screen itself only says offline
    await pumpAbout(tester, online: false);

    final tile = find.ancestor(
      of: find.text(i18n.contributeExercise),
      matching: find.byType(ListTile),
    );
    expect(tester.widget<ListTile>(tile).enabled, isFalse);
    expect(find.descendant(of: tile, matching: find.byIcon(Icons.cloud_off)), findsOneWidget);

    await tester.tap(find.text(i18n.contributeExercise));
    await tester.pumpAndSettle();

    expect(find.text('add exercise screen'), findsNothing);
  });
}
