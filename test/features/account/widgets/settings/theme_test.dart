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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wger/core/app_settings_notifier.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/features/account/widgets/settings/theme.dart';
import 'package:wger/theme/dynamic_color.dart';

import '../../../../helpers/pump_app.dart';
import 'theme_test.mocks.dart';

@GenerateMocks([
  SharedPreferencesAsync,
])
void main() {
  // Fresh per test: verify(...).called(n) counts every call on the mock
  late MockSharedPreferencesAsync mockSharedPreferences;

  setUp(() {
    mockSharedPreferences = MockSharedPreferencesAsync();
    when(mockSharedPreferences.getBool(any)).thenAnswer((_) async => null);
    when(mockSharedPreferences.getString(any)).thenAnswer((_) async => null);
    when(
      mockSharedPreferences.getAll(allowList: anyNamed('allowList')),
    ).thenAnswer((_) async => {});
    when(
      mockSharedPreferences.setBool(any, any),
    ).thenAnswer((_) async {});
    when(
      mockSharedPreferences.setString(any, any),
    ).thenAnswer((_) async {});
    when(
      mockSharedPreferences.remove(any),
    ).thenAnswer((_) async {});
  });

  Widget createSettingsScreen({bool dynamicColorAvailable = true}) {
    return testApp(
      const Scaffold(body: SingleChildScrollView(child: SettingsTheme())),
      overrides: [
        appSettingsPrefsProvider.overrideWithValue(mockSharedPreferences),
        // The plugin has no test implementation and would report the toggle as
        // unsupported, which hides it.
        dynamicColorAvailableProvider.overrideWith((ref) async => dynamicColorAvailable),
      ],
      locale: const Locale('en'),
    );
  }

  group('Theme settings', () {
    testWidgets('Test changing the theme mode in preferences', (WidgetTester tester) async {
      await tester.pumpWidget(createSettingsScreen());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('themeModeDropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Always light mode'));
      await tester.pumpAndSettle();

      verify(mockSharedPreferences.setBool(PREFS_USER_DARK_THEME, false)).called(1);
    });

    testWidgets('toggling dynamic color persists the preference', (WidgetTester tester) async {
      await tester.pumpWidget(createSettingsScreen());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('useDynamicColorSwitch')));
      await tester.pumpAndSettle();

      verify(mockSharedPreferences.setBool(PREFS_USE_DYNAMIC_COLOR, true)).called(1);
    });

    testWidgets('dynamic color switch reflects a stored preference', (WidgetTester tester) async {
      when(
        mockSharedPreferences.getAll(allowList: anyNamed('allowList')),
      ).thenAnswer((_) async => {PREFS_USE_DYNAMIC_COLOR: true});

      await tester.pumpWidget(createSettingsScreen());
      await tester.pumpAndSettle();

      final switchWidget = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('useDynamicColorSwitch')),
      );
      expect(switchWidget.value, true);
    });

    testWidgets('dynamic color switch is hidden where the platform has none', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(createSettingsScreen(dynamicColorAvailable: false));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('useDynamicColorSwitch')), findsNothing);
      expect(find.byKey(const ValueKey('themeModeDropdown')), findsOneWidget);
    });
  });
}
