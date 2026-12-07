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

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/features/nutrition/models/log.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';
import 'package:wger/features/nutrition/screens/nutritional_diary_screen.dart';
import 'package:wger/features/nutrition/widgets/nutrition_tiles.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/pump_app.dart';
import 'nutritional_diary_screen_test.mocks.dart';

@GenerateMocks([NutritionRepository])
void main() {
  final i18n = AppLocalizationsEn();
  const planId = 'cc000000-0000-4000-8000-000000000001';

  LogItem log(String id, DateTime datetime) => LogItem(
    id: id,
    planId: planId,
    ingredientId: ingredient1.id,
    ingredient: ingredient1,
    amount: 100,
    datetime: datetime,
  );

  final breakfast = log('log-1', DateTime(2026, 3, 10, 8));
  final lunch = log('log-2', DateTime(2026, 3, 10, 12));
  final nextDay = log('log-3', DateTime(2026, 3, 11, 8));
  final plan = NutritionalPlan(
    id: planId,
    description: 'plan',
    startDate: DateTime(2026, 3, 1),
    diaryEntries: [breakfast, lunch, nextDay],
  );

  late MockNutritionRepository repo;
  late StreamController<List<LogItem>> logs;

  setUp(() {
    repo = MockNutritionRepository();
    logs = StreamController<List<LogItem>>.broadcast();
    addTearDown(logs.close);
    when(repo.watchAllDrift()).thenAnswer((_) => Stream.value([plan.copyWith(diaryEntries: [])]));
    when(repo.watchAllMealsHydrated()).thenAnswer((_) => Stream.value(const []));
    when(repo.watchAllLogsHydrated()).thenAnswer(
      (_) async* {
        yield plan.diaryEntries;
        yield* logs.stream;
      },
    );
    when(repo.deleteLogLocalDrift(any)).thenAnswer((inv) async {
      final id = inv.positionalArguments.single as String;
      logs.add(plan.diaryEntries.where((l) => l.id != id).toList());
    });
  });

  Future<void> pumpDiary(WidgetTester tester) => pumpRoute(
    tester,
    (_) => const NutritionalDiaryScreen(),
    arguments: NutritionalDiaryArguments(plan, DateTime(2026, 3, 10)),
    overrides: [nutritionRepositoryProvider.overrideWithValue(repo)],
    locale: const Locale('en'),
    size: const Size(800, 1600),
  );

  List<LogItem> shownLogs(WidgetTester tester) => tester
      .widgetList<DiaryEntryTile>(find.byType(DiaryEntryTile))
      .map((t) => t.diaryEntry)
      .toList();

  testWidgets('shows the logs of the day it was opened for', (tester) async {
    await pumpDiary(tester);

    expect(find.widgetWithText(AppBar, '3/10/2026'), findsOneWidget);
    expect(shownLogs(tester), [breakfast, lunch]);
  });

  testWidgets('a deleted log disappears from the diary', (tester) async {
    await pumpDiary(tester);

    await tester.tap(find.byTooltip(i18n.delete).first);
    await tester.pumpAndSettle();

    verify(repo.deleteLogLocalDrift(breakfast.id)).called(1);
    expect(shownLogs(tester).map((l) => l.id), [lunch.id]);
  });
}
