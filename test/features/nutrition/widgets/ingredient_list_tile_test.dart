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
import 'package:material_ui/material_ui.dart';
import 'package:wger/features/nutrition/screens/ingredient_detail_screen.dart';
import 'package:wger/features/nutrition/widgets/ingredient_list_tile.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/pump_app.dart';

void main() {
  testWidgets('shows energy and macros, and opens the ingredient by its id', (tester) async {
    Object? openedWith;
    await pumpApp(
      tester,
      Scaffold(body: IngredientListTile(ingredient: ingredient1)),
      routes: {
        IngredientDetailScreen.routeName: (context) {
          openedWith = ModalRoute.of(context)!.settings.arguments;
          return const Text('detail page');
        },
      },
      locale: const Locale('en'),
      size: const Size(800, 600),
    );

    expect(find.text(ingredient1.name), findsOneWidget);
    expect(find.text('500 kcal • P: 5g / C: 10g / F: 20g'), findsOneWidget);

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();

    expect(find.text('detail page'), findsOneWidget);
    expect(openedWith, ingredient1.id);
  });
}
