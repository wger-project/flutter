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
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/core/widgets/progress_indicator.dart';
import 'package:wger/features/nutrition/models/ingredient.dart';
import 'package:wger/features/nutrition/providers/ingredient_notifier.dart';
import 'package:wger/features/nutrition/screens/ingredients_screen.dart';
import 'package:wger/features/nutrition/widgets/ingredient_list_tile.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/pump_app.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    Future<List<Ingredient>> Function()? search,
    Stream<List<Ingredient>>? local,
  }) async {
    await pumpApp(
      tester,
      const IngredientsScreen(),
      overrides: [
        allLocalIngredientsProvider.overrideWith(
          (ref) => local ?? Stream.value([ingredient1, ingredient2]),
        ),
        searchedIngredientsProvider.overrideWith((ref) => (search ?? () async => [milk])()),
      ],
      locale: const Locale('en'),
      size: const Size(800, 1600),
      settle: false,
    );
    await tester.pump();
  }

  List<Ingredient> listed(WidgetTester tester) => tester
      .widgetList<IngredientListTile>(find.byType(IngredientListTile))
      .map((t) => t.ingredient)
      .toList();

  testWidgets('without a search term it lists the local ingredients', (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();

    expect(listed(tester), [ingredient1, ingredient2]);
  });

  testWidgets('a search term switches to the search results', (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'milk');
    await tester.pumpAndSettle();

    expect(listed(tester), [milk]);
  });

  testWidgets('shows a spinner while loading', (tester) async {
    await pumpScreen(tester, local: const Stream.empty());

    expect(find.byType(CenteredProgressIndicator), findsOneWidget);
    expect(listed(tester), isEmpty);
  });

  testWidgets('a failed search says so', (tester) async {
    await pumpScreen(tester, search: () async => throw StateError('offline'));
    await tester.enterText(find.byType(TextFormField), 'milk');
    await tester.pumpAndSettle();

    expect(find.textContaining('offline'), findsOneWidget);
    expect(listed(tester), isEmpty);
  });
}
