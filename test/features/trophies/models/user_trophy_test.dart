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
import 'package:wger/features/trophies/models/user_trophy.dart';

void main() {
  final trophyJson = {
    'id': 1,
    'uuid': '550e8400-e29b-41d4-a716-446655440000',
    'name': 'First Steps',
    'description': 'Awarded for the first workout',
    'image': 'https://example.org/trophy.png',
    'trophy_type': 'count',
    'is_hidden': false,
    'is_progressive': false,
  };

  // A trophy other than a record comes without context data
  test('the award time is read as an instant', () {
    final trophy = UserTrophy.fromJson({
      'id': 4,
      'trophy': trophyJson,
      'earned_at': '2026-03-10T17:30:00Z',
      'progress': 100,
      'is_notified': true,
      'context_data': null,
    });

    expect(trophy.earnedAt.isAtSameMomentAs(DateTime.utc(2026, 3, 10, 17, 30)), isTrue);
    expect(trophy.earnedAt.isUtc, isFalse);
  });
}
