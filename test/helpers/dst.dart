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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The first calendar day of [year] that the local zone makes 23 or 25 hours
/// long, or null in a zone without daylight saving time.
///
/// The zone belongs to the process, so a test cannot pick its own. Building
/// the fixture around the day this finds lets a DST test run in every zone
/// that has a switch (spring forward or fall back, either hemisphere) instead
/// of only in the one CI pins.
DateTime? firstDstDay(int year) {
  for (var day = DateTime(year); day.year == year; day = _next(day)) {
    if (day.timeZoneOffset != _next(day).timeZoneOffset) {
      return day;
    }
  }
  return null;
}

/// The first calendar day of [year] that the local zone makes 23 hours long,
/// the switch to summer time, or null in a zone without daylight saving time.
///
/// For tests of code that measures elapsed time instead of calendar days:
/// that comes up short only over this switch (in the southern hemisphere it
/// is not the first one of the year, so [firstDstDay] won't do).
DateTime? firstSpringForwardDay(int year) {
  for (var day = DateTime(year); day.year == year; day = _next(day)) {
    if (_next(day).difference(day) < const Duration(hours: 24)) {
      return day;
    }
  }
  return null;
}

/// [firstSpringForwardDay], failing the test where the zone has none.
DateTime requireSpringForwardDay(int year) =>
    firstSpringForwardDay(year) ??
    fail('No daylight saving time in the local zone; run with e.g. TZ=Europe/Berlin');

DateTime _next(DateTime day) => DateTime(day.year, day.month, day.day + 1);

/// The `skip:` value for a test that needs [firstDstDay].
///
/// Locally, a zone without DST skips the test. On CI it does not: there the
/// test runs and fails through [requireDstDay], so dropping the zone pin can't
/// turn it into a silent skip.
Object dstSkip(int year) => firstDstDay(year) != null || Platform.environment.containsKey('CI')
    ? false
    : 'needs a time zone with daylight saving time (CI: Europe/Berlin)';

/// [firstDstDay], failing the test where the zone has none.
DateTime requireDstDay(int year) =>
    firstDstDay(year) ??
    fail('No daylight saving time in the local zone; run with e.g. TZ=Europe/Berlin');
