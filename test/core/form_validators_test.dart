/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c)  2026 wger Team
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
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/form_validators.dart';
import 'package:wger/l10n/generated/app_localizations.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';
import 'package:wger/l10n/localizations_delegates.dart';

void main() {
  final i18n = AppLocalizationsEn();

  group('validateOptionalIntegerInRange', () {
    final en = NumberFormat.decimalPattern('en')..turnOffGrouping();

    test('accepts empty input (optional)', () {
      expect(validateOptionalIntegerInRange(null, en, 0, 1800, i18n), isNull);
      expect(validateOptionalIntegerInRange('', en, 0, 1800, i18n), isNull);
    });

    test('accepts an integer within range, including the bounds', () {
      expect(validateOptionalIntegerInRange('0', en, 0, 1800, i18n), isNull);
      expect(validateOptionalIntegerInRange('900', en, 0, 1800, i18n), isNull);
      expect(validateOptionalIntegerInRange('1800', en, 0, 1800, i18n), isNull);
    });

    test('rejects a non-integer', () {
      expect(validateOptionalIntegerInRange('12.5', en, 0, 1800, i18n), i18n.enterValidNumber);
      expect(validateOptionalIntegerInRange('abc', en, 0, 1800, i18n), i18n.enterValidNumber);
    });

    test('rejects values outside the range', () {
      expect(
        validateOptionalIntegerInRange('-1', en, 0, 1800, i18n),
        i18n.formMinMaxValues(0, 1800),
      );
      expect(
        validateOptionalIntegerInRange('1801', en, 0, 1800, i18n),
        i18n.formMinMaxValues(0, 1800),
      );
    });

    test('reads the digits of the locale', () {
      final fa = NumberFormat.decimalPattern('fa')..turnOffGrouping();
      expect(validateOptionalIntegerInRange('۹۰', fa, 0, 1800, i18n), isNull);
      expect(validateOptionalIntegerInRange('90', fa, 0, 1800, i18n), i18n.enterValidNumber);
    });
  });

  group('validateOptionalDecimal max bound', () {
    testWidgets('rejects values above max, accepts within and empty', (tester) async {
      final formKey = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Form(
              key: formKey,
              child: Builder(
                builder: (context) => TextFormField(
                  validator: (t) => validateOptionalDecimal(
                    t,
                    NumberFormat.decimalPattern('en'),
                    context,
                    max: 100,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '101');
      expect(formKey.currentState!.validate(), isFalse);

      await tester.enterText(find.byType(TextFormField), '100');
      expect(formKey.currentState!.validate(), isTrue);

      await tester.enterText(find.byType(TextFormField), '');
      expect(formKey.currentState!.validate(), isTrue);
    });
  });
}
