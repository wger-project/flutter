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
import 'package:wger/core/network/auth_credential.dart';

void main() {
  group('JwtCredential.needsRefresh', () {
    final now = DateTime.utc(2026, 3, 7, 18, 30);
    const leeway = Duration(minutes: 1);

    bool needsRefresh(DateTime? expiresAt) => withClock(
      Clock.fixed(now),
      () => JwtCredential(accessToken: 'token', expiresAt: expiresAt).needsRefresh(leeway),
    );

    test('a token valid beyond the leeway is kept', () {
      expect(needsRefresh(now.add(const Duration(minutes: 2))), isFalse);
    });

    test('a token expiring within the leeway is refreshed ahead of time', () {
      expect(needsRefresh(now.add(const Duration(seconds: 30))), isTrue);
    });

    test('an expired token is refreshed', () {
      expect(needsRefresh(now.subtract(const Duration(seconds: 1))), isTrue);
    });

    test('a local expiry compares as the same instant', () {
      // expiresAt may come back from storage in the local zone
      expect(needsRefresh(now.add(const Duration(minutes: 2)).toLocal()), isFalse);
      expect(needsRefresh(now.add(const Duration(seconds: 30)).toLocal()), isTrue);
    });

    test('a token without expiry is never refreshed', () {
      expect(needsRefresh(null), isFalse);
    });
  });
}
