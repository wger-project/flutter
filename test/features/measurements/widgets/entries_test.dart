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
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/features/measurements/charts/range.dart';
import 'package:wger/features/measurements/models/measurement_category.dart';
import 'package:wger/features/measurements/models/measurement_entry.dart';
import 'package:wger/features/measurements/providers/measurement_notifier.dart';
import 'package:wger/features/measurements/providers/measurement_repository.dart';
import 'package:wger/features/measurements/widgets/charts/distribution_chart.dart';
import 'package:wger/features/measurements/widgets/charts/stacked_bar_chart.dart';
import 'package:wger/features/measurements/widgets/entries.dart';
import 'package:wger/features/nutrition/providers/ingredient_repository.dart';
import 'package:wger/features/nutrition/providers/nutrition_repository.dart';

import '../../../../test_data/measurements.dart';
import '../../../helpers/measurement_chart_buckets.dart';
import '../../../helpers/measurement_repository_stubs.dart';
import '../../../helpers/pump_app.dart';
import 'entries_test.mocks.dart';

@GenerateMocks([MeasurementRepository, NutritionRepository, IngredientRepository])
void main() {
  final userEntry = MeasurementEntry(
    id: 'e-user',
    categoryId: 'c1',
    date: DateTime(2026, 1, 2),
    value: 20,
    notes: '',
  );
  final importedEntry = MeasurementEntry(
    id: 'e-import',
    categoryId: 'c1',
    date: DateTime(2026, 1, 1),
    value: 21,
    notes: '',
    source: 'apple',
    externalId: 'bf-1',
  );

  Widget createEntriesList(
    MeasurementCategory category,
    Map<String, List<MeasurementEntry>> entries, {
    MockMeasurementRepository? repo,
  }) {
    final mockRepo = repo ?? MockMeasurementRepository();
    stubMeasurementReads(mockRepo, [category], entries);

    return testApp(
      Scaffold(
        body: EntriesList(
          category,
          range: ChartRange.last3Months,
          onRangeChanged: (_) {},
        ),
      ),
      overrides: [
        measurementRepositoryProvider.overrideWithValue(mockRepo),
        nutritionRepositoryProvider.overrideWithValue(MockNutritionRepository()),
        ingredientRepositoryProvider.overrideWithValue(MockIngredientRepository()),
        // The chart reads its points from the aggregated query
        measurementChartBucketsProvider.overrideWith(chartBucketsFrom(entries)),
        measurementGroupBucketsProvider.overrideWith(groupBucketsFrom([category], entries)),
      ],
    );
  }

  final bodyFat = MeasurementCategory(id: 'c1', name: 'Body fat', unit: '%');

  /// Opens the entry menu of [row] (the entries are listed newest first) and
  /// taps delete.
  Future<void> tapDelete(WidgetTester tester, {required int row}) async {
    await tester.tap(find.byTooltip('Show menu').at(row));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
  }

  testWidgets('Imported entries have the edit menu and carry a warning badge', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      createEntriesList(bodyFat, {
        'c1': [userEntry, importedEntry],
      }),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Show menu'), findsNWidgets(2));
    expect(find.byIcon(Icons.monitor_heart_outlined), findsOneWidget);
  });

  testWidgets('An imported entry is only deleted after confirming the warning', (
    WidgetTester tester,
  ) async {
    final repo = MockMeasurementRepository();
    when(repo.deleteLocalDrift(any)).thenAnswer((_) async {});
    await tester.pumpWidget(
      createEntriesList(bodyFat, {
        'c1': [userEntry, importedEntry],
      }, repo: repo),
    );
    await tester.pumpAndSettle();

    await tapDelete(tester, row: 1);

    verifyNever(repo.deleteLocalDrift(any));
    expect(
      find.text('Changes to this entry may be overwritten by the app it came from'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('delete-button')));
    await tester.pumpAndSettle();

    verify(repo.deleteLocalDrift('e-import')).called(1);
  });

  testWidgets('A manual entry is deleted without asking', (WidgetTester tester) async {
    final repo = MockMeasurementRepository();
    when(repo.deleteLocalDrift(any)).thenAnswer((_) async {});
    await tester.pumpWidget(
      createEntriesList(bodyFat, {
        'c1': [userEntry, importedEntry],
      }, repo: repo),
    );
    await tester.pumpAndSettle();

    await tapDelete(tester, row: 0);

    verify(repo.deleteLocalDrift('e-user')).called(1);
    expect(find.byKey(const ValueKey('delete-button')), findsNothing);
  });

  testWidgets('A calculated category is marked and its entries are read-only', (
    WidgetTester tester,
  ) async {
    final category = MeasurementCategory(
      id: 'c1',
      name: 'BMI',
      unit: 'kg/m²',
      dynamicType: 'BMI',
    );
    final calculated = MeasurementEntry(
      id: 'e-calc',
      categoryId: 'c1',
      date: DateTime(2026, 1, 2),
      value: 22,
      notes: '',
      source: 'calculated',
    );

    await tester.pumpWidget(
      createEntriesList(category, {
        'c1': [calculated],
      }),
    );
    await tester.pumpAndSettle();

    // The mark sits on the category, the rows carry no menu at all
    expect(find.text('Calculated'), findsOneWidget);
    expect(find.text('From your body weight and the height in your profile'), findsOneWidget);
    expect(find.byTooltip('Show menu'), findsNothing);
    // A calculated value is read-only for a different reason than an import,
    // and says so
    expect(find.byIcon(Icons.calculate_outlined), findsOneWidget);
    expect(
      find.byTooltip('This value is calculated by wger and cannot be edited'),
      findsOneWidget,
    );
  });

  testWidgets('A group charts its components and lists the readings', (
    WidgetTester tester,
  ) async {
    // The list defaults to the last three months, the clock keeps the night
    // inside them
    final today = DateTime(2026, 3, 15, 12);
    final night = DateTime(2026, 3, 14, 23);
    final group = getSleepGroup(components: const [MetricType.sleepTotal, MetricType.sleepDeep]);
    final entries = {
      for (final (id, value) in [('total', 480), ('deep', 90)])
        id: [MeasurementEntry(id: 'e-$id', categoryId: id, date: night, value: value, notes: '')],
    };

    await withClock(Clock.fixed(today), () async {
      await tester.pumpWidget(createEntriesList(group, entries));
      await tester.pumpAndSettle();
    });

    // The group holds no entries itself, so its own list would be empty: it
    // shows the components' readings instead, the roll-up leading
    expect(find.byType(MeasurementStackedBarChartWidgetFl), findsOneWidget);
    // A duration is read in hours and minutes, not in the minutes it is stored as
    expect(find.text('8:00 h'), findsOneWidget);
    // The component is listed under the group's own "Sleep" heading, so its
    // label drops the word: the stored name is "Deep sleep", the label "Deep"
    expect(find.textContaining('Deep 1:30'), findsOneWidget);
    // Each component is a way into its own screen
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
  });

  testWidgets('scrolling a group list asks for the next page', (WidgetTester tester) async {
    // A page is entries, a row is a reading, and a blood pressure page of
    // fifty entries lists twenty-five: reading "more to come" off the rows
    // left the list stuck on its first page
    final today = DateTime(2026, 3, 15, 12);
    final group = testMeasurementCategoryBloodPressure;
    final entries = {
      for (final (id, value) in [('sys', 120), ('dia', 80)])
        id: entriesEndingAt(today, 40, categoryId: id, value: (_) => value),
    };
    final mockRepo = MockMeasurementRepository();
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await withClock(Clock.fixed(today), () async {
      await tester.pumpWidget(createEntriesList(group, entries, repo: mockRepo));
      await tester.pumpAndSettle();
      verify(mockRepo.watchGroupEntries('bp', limit: 50)).called(greaterThanOrEqualTo(1));

      // Past the end, so the assertion does not hang on a row height
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();

      verify(mockRepo.watchGroupEntries('bp', limit: 100)).called(greaterThanOrEqualTo(1));
      // The larger page loads under a new provider; showing nothing meanwhile
      // emptied the list and threw the user back to the top
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first,
      );
      expect(scrollable.position.pixels, greaterThan(0));
    });
  });

  testWidgets('A tall screen lists the entries past the first few', (WidgetTester tester) async {
    // The list used to sit in a box of fixed height, so a tablet showed a
    // handful of rows and left the rest of the screen empty (#1002)
    final today = DateTime(2026, 3, 15, 12);
    final entries = entriesEndingAt(today, 30, categoryId: 'c1', value: (day) => 100 + day);
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await withClock(Clock.fixed(today), () async {
      await tester.pumpWidget(createEntriesList(bodyFat, {'c1': entries}));
      await tester.pumpAndSettle();
    });

    // Newest first, so the fifteenth row is the value 114
    expect(find.text('114 %'), findsOneWidget);
  });

  testWidgets('A distribution category draws its histogram in the chart box', (
    WidgetTester tester,
  ) async {
    // The histogram fills the height it is given, and the list around it is a
    // scrollable: an unbounded box reaching it is a layout error
    final category = MeasurementCategory(
      id: 'c1',
      name: 'Bizeps',
      unit: 'cm',
      chartType: ChartType.distribution,
    );
    final today = DateTime(2026, 3, 15, 12);
    final entries = entriesEndingAt(today, 30, categoryId: 'c1', value: (day) => 30 + day % 5);

    await withClock(Clock.fixed(today), () async {
      await tester.pumpWidget(createEntriesList(category, {'c1': entries}));
      await tester.pumpAndSettle();
    });

    expect(find.byType(MeasurementDistributionWidgetFl), findsOneWidget);
  });
}
