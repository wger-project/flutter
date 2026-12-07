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

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/shared_preferences.dart';

import 'fake_auth_backend.dart';
import 'fake_auth_environment.dart';

void main() {
  installFakeAuthEnvironment();

  test('seedSavedLogin lets the token expire an hour after the fixed clock', () async {
    // Far from the wall clock: a token dated from it would long be expired
    final now = DateTime.utc(2100);

    await withClock(Clock.fixed(now), seedSavedLogin);

    final expiresAt = await PreferenceHelper.asyncPref.getInt(PREFS_ACCESS_EXPIRES_AT);
    expect(
      DateTime.fromMillisecondsSinceEpoch(expiresAt!, isUtc: true),
      now.add(const Duration(hours: 1)),
    );
  });
}
