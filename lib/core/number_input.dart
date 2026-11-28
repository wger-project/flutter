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

import 'package:flutter/services.dart';

/// A [TextInputFormatter] for non-negative decimal numbers.
///
/// A numeric keyboard cannot be pinned to a locale, so a user may only be able
/// to type '.' even when the locale expects ','. This formatter accepts both
/// '.' and ',' and rewrites the separator to [decimalSeparator], so the field
/// content always matches the active locale and parses correctly with
/// `NumberFormat.parse`. Digits are kept, at most one separator is allowed,
/// at most [maxDecimalPlaces] digits are kept after it, and every other
/// character (grouping separators, spaces, letters) is dropped.
///
/// Latin, Arabic-Indic and Persian digits are all accepted and written in the
/// locale's own ones ([zeroDigit]), which is what `NumberFormat.parse` expects:
/// a Persian format does not read "80".
class LocalizedDecimalInputFormatter extends TextInputFormatter {
  LocalizedDecimalInputFormatter(
    this.decimalSeparator, {
    this.zeroDigit = '0',
    this.maxDecimalPlaces = 2,
  });

  /// Decimal separator of the active locale, e.g. obtained from
  /// `NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP`.
  final String decimalSeparator;

  /// Zero digit of the active locale, e.g. obtained from
  /// `NumberFormat.decimalPattern(locale).symbols.ZERO_DIGIT`.
  final String zeroDigit;

  /// Maximum digits kept after the separator; extra fractional digits are
  /// dropped, mirroring the backend's `decimal_places`. With 0 the separator
  /// is dropped as well, for whole-number fields.
  final int maxDecimalPlaces;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    final filtered = _filter(text);

    final base = newValue.selection.baseOffset;
    final cursor = (base < 0 || base > text.length)
        ? filtered.length
        : _filter(text.substring(0, base)).length;

    return TextEditingValue(
      text: filtered,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }

  /// The value of a Latin, Arabic-Indic or Persian digit, null for anything else
  static int? _digitValue(int codeUnit) {
    for (final zero in const [0x30, 0x0660, 0x06F0]) {
      if (codeUnit >= zero && codeUnit <= zero + 9) {
        return codeUnit - zero;
      }
    }
    return null;
  }

  String _filter(String input) {
    final zero = zeroDigit.codeUnitAt(0);
    final buffer = StringBuffer();
    var hasSeparator = false;
    var decimals = 0;
    for (var i = 0; i < input.length; i++) {
      final char = input[i];
      final digit = _digitValue(char.codeUnitAt(0));
      if (digit != null) {
        if (hasSeparator) {
          if (decimals >= maxDecimalPlaces) {
            continue;
          }
          decimals++;
        }
        buffer.writeCharCode(zero + digit);
      } else if (char == '.' || char == ',' || char == decimalSeparator) {
        if (!hasSeparator) {
          // A whole number keeps no separator, the digits after it still go
          if (maxDecimalPlaces > 0) {
            buffer.write(decimalSeparator);
          }
          hasSeparator = true;
        }
      }
    }
    return buffer.toString();
  }
}
