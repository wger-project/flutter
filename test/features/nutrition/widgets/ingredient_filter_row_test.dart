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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/features/nutrition/providers/ingredient_filters_notifier.dart';
import 'package:wger/features/nutrition/widgets/ingredient_filter_dialog.dart';
import 'package:wger/features/nutrition/widgets/ingredient_filter_row.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../helpers/pump_app.dart';

void main() {
  final i18n = AppLocalizationsEn();

  late ProviderContainer container;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  String searchTerm() => container.read(ingredientFiltersSyncProvider).searchTerm;

  Future<void> pumpRow(WidgetTester tester, {String searchTerm = ''}) async {
    container = ProviderContainer.test();
    container.listen(ingredientFiltersProvider, (_, _) {});
    // The filters load from the preferences first
    await tester.pump();
    if (searchTerm.isNotEmpty) {
      container.read(ingredientFiltersProvider.notifier).setSearchTerm(searchTerm);
    }
    await pumpApp(
      tester,
      const Scaffold(body: IngredientFilterRow()),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 1200),
    );
  }

  testWidgets('typing sets the search term', (tester) async {
    await pumpRow(tester);
    expect(find.byTooltip(i18n.clearSearchTerm), findsNothing);

    await tester.enterText(find.byType(TextFormField), 'oats');
    await tester.pump();

    expect(searchTerm(), 'oats');
    expect(find.byTooltip(i18n.clearSearchTerm), findsOneWidget);
  });

  testWidgets('the field starts with the current search term', (tester) async {
    await pumpRow(tester, searchTerm: 'milk');

    expect(find.widgetWithText(TextFormField, 'milk'), findsOneWidget);
  });

  testWidgets('the clear button empties the field and the search term', (tester) async {
    await pumpRow(tester);
    await tester.enterText(find.byType(TextFormField), 'oats');
    await tester.pump();

    await tester.tap(find.byTooltip(i18n.clearSearchTerm));
    await tester.pump();

    expect(searchTerm(), '');
    expect(find.widgetWithText(TextFormField, 'oats'), findsNothing);
    expect(find.byTooltip(i18n.clearSearchTerm), findsNothing);
  });

  testWidgets('the filter button opens the filters', (tester) async {
    await pumpRow(tester);

    await tester.tap(find.byIcon(Icons.filter_alt));
    await tester.pumpAndSettle();

    expect(find.byType(IngredientFilterDialog), findsOneWidget);
  });
}
