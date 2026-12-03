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
import 'package:wger/features/trophies/models/user_trophy_context_data.dart';

void main() {
  // As the server's PersonalRecordChecker writes it
  final json = {
    'log_id': '42',
    'date': '2026-03-10T17:30:00+00:00',
    'session_id': '9',
    'exercise_id': 1,
    'repetitions_unit_id': 1,
    'repetitions': 5.0,
    'weight_unit_id': 1,
    'weight': 100.0,
    'iteration': null,
    'one_rep_max_estimate': 116.67,
  };

  test('the log date is read as an instant', () {
    final data = ContextData.fromJson(json);

    expect(data.date.isAtSameMomentAs(DateTime.utc(2026, 3, 10, 17, 30)), isTrue);
    expect(data.date.isUtc, isFalse);
  });
}
