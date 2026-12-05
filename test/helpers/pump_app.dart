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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/widgets/legacy_material_scope.dart';
import 'package:wger/l10n/generated/app_localizations.dart';
import 'package:wger/l10n/localizations_delegates.dart';

/// The app shell a widget test needs: a provider scope and a localized
/// [MaterialApp] around [home].
///
/// Pass [container] to share a [ProviderContainer] the test reads from or
/// seeds itself (wrapped in an [UncontrolledProviderScope]); otherwise a
/// [ProviderScope] with [overrides] is built. Like the app, it wraps the
/// navigator in a [LegacyMaterialScope]. [locale] null follows the test
/// platform, as a plain [MaterialApp] does. [home] may be null when [routes]
/// or [initialRoute] decide what is shown.
Widget testApp(
  Widget? home, {
  List<Override> overrides = const [],
  ProviderContainer? container,
  Locale? locale,
  Map<String, WidgetBuilder> routes = const {},
  String? initialRoute,
  GlobalKey<NavigatorState>? navigatorKey,
  GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey,
}) {
  assert(
    container == null || overrides.isEmpty,
    'Overrides belong into the container when one is passed',
  );

  final app = MaterialApp(
    locale: locale,
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    navigatorKey: navigatorKey,
    scaffoldMessengerKey: scaffoldMessengerKey,
    initialRoute: initialRoute,
    routes: routes,
    home: home,
    // As in main.dart: routes pushed by SDK-Material packages (dialogs of
    // multi_select_flutter, ...) need the bridge above the navigator
    builder: (context, child) => LegacyMaterialScope(ink: false, child: child!),
  );

  return container != null
      ? UncontrolledProviderScope(container: container, child: app)
      : ProviderScope(overrides: overrides, child: app);
}

/// Pumps [testApp] and settles.
///
/// [size] is the logical size of the test view; it is applied through
/// `tester.view` and reset when the test ends, so it can't leak into the next
/// test the way `setSurfaceSize` does. Without it the test keeps the default
/// 800x600; [devicePixelRatio] only applies together with [size]. Pass `settle: false` to inspect the first frame or to settle
/// yourself (e.g. inside `mockNetworkImagesFor`).
Future<void> pumpApp(
  WidgetTester tester,
  Widget? home, {
  List<Override> overrides = const [],
  ProviderContainer? container,
  Locale? locale,
  Map<String, WidgetBuilder> routes = const {},
  String? initialRoute,
  GlobalKey<NavigatorState>? navigatorKey,
  GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey,
  Size? size,
  double devicePixelRatio = 1.0,
  bool settle = true,
}) async {
  assert(
    size != null || devicePixelRatio == 1.0,
    'devicePixelRatio only applies together with a size',
  );
  if (size != null) {
    setTestViewSize(tester, size, devicePixelRatio: devicePixelRatio);
  }

  await tester.pumpWidget(
    testApp(
      home,
      overrides: overrides,
      container: container,
      locale: locale,
      routes: routes,
      initialRoute: initialRoute,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

/// Sets the logical size of the test view and resets it when the test ends.
void setTestViewSize(WidgetTester tester, Size size, {double devicePixelRatio = 1.0}) {
  tester.view.physicalSize = size * devicePixelRatio;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);
}

/// Key of the button [pumpRoute] taps to open the screen.
const routeLauncherKey = Key('test-route-launcher');

/// Pumps an app whose first screen only opens [screen] as a pushed route,
/// then opens it.
///
/// For screens that read their route arguments or pop back: they need a
/// route below them and [arguments] in their settings, which `home` can't
/// provide.
Future<void> pumpRoute(
  WidgetTester tester,
  WidgetBuilder screen, {
  Object? arguments,
  List<Override> overrides = const [],
  ProviderContainer? container,
  Locale? locale,
  Map<String, WidgetBuilder> routes = const {},
  Size? size,
  double devicePixelRatio = 1.0,
  bool settle = true,
}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            key: routeLauncherKey,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                settings: RouteSettings(arguments: arguments),
                builder: screen,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
    overrides: overrides,
    container: container,
    locale: locale,
    routes: routes,
    size: size,
    devicePixelRatio: devicePixelRatio,
    settle: false,
  );
  await tester.tap(find.byKey(routeLauncherKey));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}
