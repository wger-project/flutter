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
import 'package:wger/core/widgets/progress_indicator.dart';
import 'package:wger/features/nutrition/models/ingredient.dart';
import 'package:wger/features/nutrition/providers/ingredient_notifier.dart';
import 'package:wger/features/nutrition/screens/ingredient_detail_screen.dart';
import 'package:wger/features/nutrition/widgets/ingredient_dialogs.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/pump_app.dart';

void main() {
  Future<void> pumpDetail(WidgetTester tester, int? id, {Ingredient? ingredient}) => pumpRoute(
    tester,
    (_) => const IngredientDetailScreen(),
    arguments: id,
    overrides: [
      ingredientByIdStreamProvider(ingredient1.id).overrideWith((ref) => Stream.value(ingredient)),
    ],
    locale: const Locale('en'),
    size: const Size(800, 1600),
    settle: false,
  );

  testWidgets('shows the ingredient with the id it was opened with', (tester) async {
    await pumpDetail(tester, ingredient1.id, ingredient: ingredient1);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, ingredient1.name), findsOneWidget);
    expect(
      tester.widget<IngredientDetails>(find.byType(IngredientDetails)).ingredient,
      ingredient1,
    );
  });

  testWidgets('an ingredient that is not synced yet shows a placeholder', (tester) async {
    await pumpDetail(tester, ingredient1.id);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.help_outline), findsOneWidget);
    expect(find.byType(IngredientDetails), findsNothing);
  });

  testWidgets('without an id it waits', (tester) async {
    await pumpDetail(tester, null);
    await tester.pump();
    await tester.pump();

    expect(find.byType(CenteredProgressIndicator), findsOneWidget);
  });
}
