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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:wger/features/exercises/widgets/add_exercise/license_info_widget.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../helpers/pump_app.dart';

class _FakeUrlLauncher extends Fake with MockPlatformInterfaceMixin implements UrlLauncherPlatform {
  final launched = <(String, PreferredLaunchMode)>[];

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add((url, options.mode));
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

  testWidgets('the license name opens the license in the browser', (tester) async {
    await pumpApp(
      tester,
      const Scaffold(body: LicenseInfoWidget()),
      locale: const Locale('en'),
      size: const Size(800, 600),
    );

    await tester.tap(find.text(i18n.imageDetailsLicenseNoticeLinkToLicense));
    await tester.pumpAndSettle();

    expect(launcher.launched, [
      ('https://creativecommons.org/licenses/by-sa/4.0/', PreferredLaunchMode.externalApplication),
    ]);
  });
}
