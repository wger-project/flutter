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

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

/// Validates an optional decimal text field.
///
/// Empty input is allowed and returns `null`. Non-empty input must be
/// parseable by [numberFormat]; otherwise an `enterValidNumber` error
/// message is returned. When [max] is set, the value must also be within
/// `0..max` (inclusive).
String? validateOptionalDecimal(
  String? text,
  NumberFormat numberFormat,
  BuildContext context, {
  num? max,
}) {
  final trimmed = (text ?? '').trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final parsed = numberFormat.tryParse(trimmed);
  if (parsed == null) {
    return AppLocalizations.of(context).enterValidNumber;
  }
  if (max != null && (parsed < 0 || parsed > max)) {
    return AppLocalizations.of(context).formMinMaxValues(0, max.toInt());
  }
  return null;
}

/// Validates an optional whole-number field. Empty input is allowed and returns
/// `null`; otherwise the value, read with [numberFormat], must be an integer
/// within [min]..[max] inclusive.
String? validateOptionalIntegerInRange(
  String? value,
  NumberFormat numberFormat,
  int min,
  int max,
  AppLocalizations i18n,
) {
  if (value == null || value.isEmpty) {
    return null;
  }
  final parsed = numberFormat.tryParse(value);
  if (parsed == null || parsed != parsed.truncate()) {
    return i18n.enterValidNumber;
  }
  if (parsed < min || parsed > max) {
    return i18n.formMinMaxValues(min, max);
  }
  return null;
}
