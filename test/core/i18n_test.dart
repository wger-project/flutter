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
import 'package:wger/core/i18n.dart';

import '../helpers/pump_app.dart';

void main() {
  /// Translates [value] in the German locale.
  Future<String> translate(WidgetTester tester, String value) async {
    late String result;
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          result = getServerStringTranslation(value, context);
          return const SizedBox();
        },
      ),
      locale: const Locale('de'),
    );
    return result;
  }

  testWidgets('translates a string the server sends in English', (tester) async {
    expect(await translate(tester, 'Chest'), 'Brust');
  });

  testWidgets('a string the app does not know yet stays as the server sent it', (tester) async {
    // A category added on the server must not show up blank in an older app
    expect(await translate(tester, 'Neck'), 'Neck');
  });
}
