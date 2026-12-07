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

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/core/network/wger_base.dart';
import 'package:wger/features/trophies/models/trophy.dart';
import 'package:wger/features/trophies/models/user_trophy.dart';
import 'package:wger/features/trophies/models/user_trophy_progression.dart';

part 'trophy_repository.g.dart';

@riverpod
TrophyRepository trophyRepository(Ref ref) {
  final base = ref.read(wgerBaseProvider);
  return TrophyRepository(base);
}

/// REST data access for trophy-related entities. Failures are passed on, so
/// the notifier can keep what it has instead of taking them for an empty list.
class TrophyRepository {
  final WgerBaseProvider base;
  final trophiesPath = 'trophy';
  final userTrophiesPath = 'user-trophy';
  final userTrophyProgressionPath = 'trophy/progress';

  TrophyRepository(this.base);

  Future<List<Trophy>> fetchTrophies({String? language}) async {
    final url = base.makeUrl(trophiesPath, query: {'limit': API_MAX_PAGE_SIZE});
    final trophyData = await base.fetchPaginated(url, language: language);
    return trophyData.map((e) => Trophy.fromJson(e)).toList();
  }

  Future<List<UserTrophy>> fetchUserTrophies({
    Map<String, String>? filterQuery,
    String? language,
  }) async {
    final query = {'limit': API_MAX_PAGE_SIZE};
    if (filterQuery != null) {
      query.addAll(filterQuery);
    }

    final url = base.makeUrl(userTrophiesPath, query: query);
    final trophyData = await base.fetchPaginated(url, language: language);
    return trophyData.map((e) => UserTrophy.fromJson(e)).toList();
  }

  Future<List<UserTrophyProgression>> fetchProgression({
    Map<String, String>? filterQuery,
    String? language,
  }) async {
    final url = base.makeUrl(userTrophyProgressionPath, query: filterQuery);
    final List<dynamic> data = await base.fetch(url, language: language);
    return data.map((e) => UserTrophyProgression.fromJson(e)).toList();
  }
}
