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
import 'package:wger/core/search_options.dart';
import 'package:wger/features/exercises/models/category.dart';
import 'package:wger/features/exercises/models/exercise_filters.dart';
import 'package:wger/features/exercises/providers/exercise_filters_riverpod.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/widgets/exercise_filter_dialog.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../test_data/exercises.dart';
import '../../../helpers/pump_app.dart';

void main() {
  final i18n = AppLocalizationsEn();

  late ProviderContainer container;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  ExerciseFilters filters() => container.read(exerciseFiltersSyncProvider);

  /// Opens the dialog the way the search field does.
  Future<void> openDialog(WidgetTester tester) async {
    container = ProviderContainer.test(
      overrides: [
        exerciseCategoriesProvider.overrideWith(
          (ref) => Stream<List<ExerciseCategory>>.value(const [testCategoryArms, testCategoryLegs]),
        ),
      ],
    );
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const ExerciseFilterDialog(),
            ),
            child: const Text('open'),
          ),
        ),
      ),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 1200),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('the search language is picked from the dropdown', (tester) async {
    await openDialog(tester);

    await tester.tap(find.byType(DropdownButton<SearchLanguage>));
    await tester.pumpAndSettle();
    await tapText(tester, i18n.searchLanguageAll);

    expect(filters().searchLanguage, SearchLanguage.all);
  });

  testWidgets('the search mode switches to exact matching', (tester) async {
    await openDialog(tester);
    expect(filters().searchMode, ExerciseSearchMode.fulltext);

    await tapText(tester, i18n.searchModeExact);

    expect(filters().searchMode, ExerciseSearchMode.exact);
  });

  testWidgets('a category chip toggles the category', (tester) async {
    await openDialog(tester);

    await tapText(tester, testCategoryLegs.name);
    expect(filters().selectedCategories, {testCategoryLegs});
    expect(
      tester.widget<FilterChip>(find.widgetWithText(FilterChip, testCategoryLegs.name)).selected,
      isTrue,
    );

    await tapText(tester, testCategoryLegs.name);
    expect(filters().selectedCategories, isEmpty);
  });

  testWidgets('reset goes back to the defaults', (tester) async {
    await openDialog(tester);
    await tapText(tester, i18n.searchModeExact);
    await tapText(tester, testCategoryArms.name);

    await tapText(tester, i18n.reset);

    expect(filters().searchMode, const ExerciseFilters().searchMode);
    expect(filters().selectedCategories, isEmpty);
    expect(find.byType(ExerciseFilterDialog), findsOneWidget);
  });

  testWidgets('close keeps the filters and closes the dialog', (tester) async {
    await openDialog(tester);
    await tapText(tester, testCategoryArms.name);

    await tapText(tester, 'Close');

    expect(find.byType(ExerciseFilterDialog), findsNothing);
    expect(filters().selectedCategories, {testCategoryArms});
  });
}
