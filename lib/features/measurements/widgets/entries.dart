/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2020 - 2026 wger Team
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
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/form_screen.dart';
import 'package:wger/core/formatting/formatting.dart';
import 'package:wger/core/snackbar.dart';
import 'package:wger/core/widgets/confirm_delete_dialog.dart';
import 'package:wger/core/widgets/error.dart';
import 'package:wger/features/measurements/charts/data.dart';
import 'package:wger/features/measurements/charts/range.dart';
import 'package:wger/features/measurements/charts/series.dart';
import 'package:wger/features/measurements/models/measurement_category.dart';
import 'package:wger/features/measurements/models/measurement_entry.dart';
import 'package:wger/features/measurements/models/unit_conversion.dart';
import 'package:wger/features/measurements/providers/measurement_notifier.dart';
import 'package:wger/features/measurements/widgets/calculation_mark.dart';
import 'package:wger/features/measurements/widgets/chart_range_selector.dart';
import 'package:wger/features/measurements/widgets/helpers.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

import 'forms/entry.dart';

class EntriesList extends ConsumerWidget {
  final MeasurementCategory category;

  /// Range the entries were read for. Owned by the screen, because it decides
  /// how far back the query reaches, not just what the chart draws.
  final ChartRange range;
  final ValueChanged<ChartRange> onRangeChanged;

  /// Name the category is presented under, `category.name` by default. Body
  /// weight is created by the server and is titled in the user's language
  /// instead of with the name it was stored with.
  final String? title;

  /// Unit the values are converted to, `category.unit` by default. Body weight
  /// is shown in the profile unit, since its entries can be stored in either.
  final String? displayUnit;

  /// Label for [displayUnit], the unit itself by default. The two differ where
  /// the unit is translated (kg reads كغم in Arabic).
  final String? displayUnitLabel;

  /// Form the edit action opens, [MeasurementEntryForm] by default. Body
  /// weight has one of its own, with quick steppers and a unit dropdown.
  final Widget Function(MeasurementEntry entry)? editFormBuilder;

  const EntriesList(
    this.category, {
    required this.range,
    required this.onRangeChanged,
    this.title,
    this.displayUnit,
    this.displayUnitLabel,
    this.editFormBuilder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The overrides describe a single category and only apply to the leaf
    // branch below; a group is presented through its components
    final name = title ?? category.displayName(context);
    final unit = displayUnit ?? category.unit;
    final unitLabel = displayUnitLabel ?? unit;

    // A group carries no entries of its own, its readings live in the
    // components, so everything below would chart an empty list
    if (category.hasChildren) {
      return _buildGroup(context, ref, category);
    }

    // Plan periods only matter where a nutrition plan can plausibly move the
    // metric; other categories skip the watch, so nutrition edits don't
    // rebuild them
    final planPeriods = category.metricType.correlatesWithNutrition
        ? [
            for (final plan
                in ref.watch(nutritionProvider).value?.plans ?? const <NutritionalPlan>[])
              (
                range: DateTimeRange(start: plan.startDate, end: plan.endDate ?? clock.now()),
                name: plan.getLabel(context),
              ),
          ]
        : const <PlanPeriod>[];

    return _scrollView(
      header: [
        if (category.isCalculated)
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 8, 15, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: CalculationMark(category),
            ),
          ),
        ChartRangeSelector(
          value: range,
          onChanged: onRangeChanged,
        ),
        MeasurementChartArea<List<MeasurementChartEntry>>(
          identity: category.id!,
          // Values are read through the unit helper; for plain categories
          // without per-entry units this is a pass-through
          watch: (ref) => chartPointsFor(ref, category, range, targetUnit: unit),
          builder: (context, points) => _chart(context, points, name, unit, unitLabel, planPeriods),
          onError: (_, error) => [StreamErrorIndicator(error.toString())],
        ),
      ],
      list: _EntryList(
        category: category,
        unit: unit,
        unitLabel: unitLabel,
        editFormBuilder: editFormBuilder,
      ),
    );
  }

  /// The screen's scroll view: [header] on top, then [list], which scrolls
  /// with it instead of in a box of its own.
  Widget _scrollView({required List<Widget> header, required Widget list}) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: Column(children: header)),
        list,
      ],
    );
  }

  /// The chart, its overall change and the legend, over the range the points
  /// were read for.
  List<Widget> _chart(
    BuildContext context,
    List<MeasurementChartEntry> allPoints,
    String name,
    String unit,
    String unitLabel,
    List<PlanPeriod> planPeriods,
  ) {
    final settings = category.chartSettings;
    final (:entries, :average) = chartSeriesFor(allPoints, range, settings);

    return buildSeriesChartSection(
      context,
      name: name,
      entriesAll: entries,
      average: average,
      unit: unitLabel,
      planPeriods: planPeriods,
      metricType: category.metricType,
      chartType: category.chartType,
      settings: settings,
      distribution: MeasurementDistributionChart(
        category: category,
        range: range,
        unitLabel: unitLabel,
        targetUnit: unit,
      ),
    );
  }

  /// Detail view of a multi-value group: one chart over all components, a
  /// legend that doubles as the way into each component, and the readings
  /// themselves.
  ///
  /// Readings are shown but not edited here: one of them is several entries,
  /// and the group form only creates. Editing stays on the component screens,
  /// which the legend rows lead to.
  Widget _buildGroup(BuildContext context, WidgetRef ref, MeasurementCategory category) {
    final i18n = AppLocalizations.of(context);

    return _scrollView(
      header: [
        ChartRangeSelector(
          value: range,
          onChanged: onRangeChanged,
        ),
        MeasurementChartArea<Map<String, List<MeasurementChartEntry>>>(
          identity: category.id!,
          watch: (ref) => groupPointsFor(ref, category, range),
          builder: (context, points) => [
            Container(
              padding: const EdgeInsets.all(15),
              height: 220,
              child: groupHasData(points)
                  ? buildGroupChart(context, category, points)
                  : Center(
                      child: Text(
                        i18n.noDataAvailable,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
            ),
          ],
          onError: (_, error) => [StreamErrorIndicator(error.toString())],
        ),
        GroupComponentRows(
          category,
          trailing: (_, _) => const Icon(Icons.chevron_right),
        ),
        const Divider(),
      ],
      list: _GroupReadingsList(category),
    );
  }
}

/// A category's entries, newest first, read one page at a time.
///
/// A history that runs into five figures is not a list anyone scrolls to the
/// end of, and reading it whole is what the aggregated queries were introduced
/// to stop. The page grows as it is scrolled.
class _EntryList extends ConsumerStatefulWidget {
  const _EntryList({
    required this.category,
    required this.unit,
    required this.unitLabel,
    this.editFormBuilder,
  });

  final MeasurementCategory category;
  final String unit;
  final String unitLabel;
  final Widget Function(MeasurementEntry entry)? editFormBuilder;

  @override
  ConsumerState<_EntryList> createState() => _EntryListState();
}

class _EntryListState extends ConsumerState<_EntryList> with _GrowsWhileScrolled {
  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    final page = ref.watch(measurementEntriesPageProvider(category.id!, limit));
    if (page case AsyncError(:final error)) {
      return SliverToBoxAdapter(child: StreamErrorIndicator(error.toString()));
    }
    final entries = _entriesOf(page);
    final datetimeFormat = localizedDate(context);

    return _pagedList(
      itemCount: entries.length,
      hasMore: entries.length >= limit,
      itemBuilder: (context, index) {
        final currentEntry = entries[index];
        final formattedValue = unitSuffixed(
          measurementValue(
            context,
            currentEntry.valueIn(widget.unit, categoryUnit: category.unit),
            widget.unit,
          ),
          widget.unitLabel,
        );

        return Card(
          child: ListTile(
            title: Text(formattedValue),
            subtitle: Text(datetimeFormat.format(currentEntry.date)),
            // A calculated value belongs to the data it is computed from. An
            // import can be changed, but its app may overwrite that again
            trailing: !currentEntry.isEditable
                ? Tooltip(
                    message: AppLocalizations.of(context).calculationEntryInfo,
                    child: const Icon(Icons.calculate_outlined),
                  )
                : _entryActions(context, currentEntry, formattedValue),
          ),
        );
      },
    );
  }

  Widget _entryActions(BuildContext context, MeasurementEntry entry, String formattedValue) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (entry.isImported)
          Tooltip(
            message: AppLocalizations.of(context).importedEntryOverwriteWarning,
            child: const Icon(Icons.monitor_heart_outlined),
          ),
        PopupMenuButton(
          itemBuilder: (BuildContext context) {
            return [
              PopupMenuItem(
                child: Text(AppLocalizations.of(context).edit),
                onTap: () => Navigator.pushNamed(
                  context,
                  FormScreen.routeName,
                  arguments: FormScreenArguments(
                    AppLocalizations.of(context).edit,
                    widget.editFormBuilder?.call(entry) ??
                        MeasurementEntryForm(widget.category.id!, entry),
                  ),
                ),
              ),
              PopupMenuItem(
                child: Text(AppLocalizations.of(context).delete),
                onTap: () async {
                  final notifier = ref.read(measurementProvider.notifier);
                  if (entry.isImported) {
                    await showConfirmDeleteDialog(
                      context,
                      itemName: formattedValue,
                      warning: AppLocalizations.of(context).importedEntryOverwriteWarning,
                      onConfirm: () => notifier.deleteEntry(entry.id!),
                    );
                    return;
                  }

                  await notifier.deleteEntry(entry.id!);

                  if (context.mounted) {
                    showSnackbar(
                      context,
                      AppLocalizations.of(context).successfullyDeleted,
                      center: true,
                    );
                  }
                },
              ),
            ];
          },
        ),
      ],
    );
  }
}

/// The readings of a group, newest first, read one page at a time.
///
/// A page is entries, not readings, so it lists fewer rows than it read: a
/// blood pressure page of fifty entries is twenty-five readings. Whether there
/// is more to fetch therefore follows from the entries, not from the list.
class _GroupReadingsList extends ConsumerStatefulWidget {
  const _GroupReadingsList(this.category);

  final MeasurementCategory category;

  @override
  ConsumerState<_GroupReadingsList> createState() => _GroupReadingsListState();
}

class _GroupReadingsListState extends ConsumerState<_GroupReadingsList> with _GrowsWhileScrolled {
  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    final page = ref.watch(measurementGroupEntriesPageProvider(category.id!, limit));
    if (page case AsyncError(:final error)) {
      return SliverToBoxAdapter(child: StreamErrorIndicator(error.toString()));
    }
    final entries = _entriesOf(page);
    final readings = groupReadings(category, entries);
    final datetimeFormat = localizedDate(context);
    final total = category.children.firstWhereOrNull((c) => c.metricType.isGroupTotal)?.id;
    final componentsById = {for (final c in category.children) c.id!: c};

    return _pagedList(
      itemCount: readings.length,
      hasMore: entries.length >= limit,
      itemBuilder: (context, index) {
        final (date, values) = readings[index];
        // A roll-up leads and the parts explain it; without one the values are
        // the reading itself, written the way it is read (a blood pressure as
        // 120/80)
        String formatted(num value) => measurementValue(context, value, category.unit);
        final headline = unitSuffixed(
          quoteGroupReading(category, values, formatted),
          category.unit,
        );
        final parts = [
          for (final MapEntry(key: id, value: value) in values.entries)
            if (id != total) '${componentsById[id]!.displayName(context)} ${formatted(value)}',
        ];

        return Card(
          child: ListTile(
            title: Text(headline),
            subtitle: Text(
              [
                datetimeFormat.format(date),
                if (parts.isNotEmpty) parts.join(', '),
              ].join(' · '),
            ),
          ),
        );
      },
    );
  }
}

/// A sliver list at the end of the screen's scroll view that asks for the
/// next page as the view nears its end.
mixin _GrowsWhileScrolled<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  static const _pageSize = 50;

  int limit = _pageSize;

  /// Whether the current page came back full. Cleared once a larger page is
  /// asked for, so a drag grows it once and not on every scroll update.
  bool _hasMore = false;

  ScrollPosition? _position;

  List<MeasurementEntry> _lastEntries = const [];

  /// The entries of [page], or the previous page's while a larger one loads.
  /// An empty list in between would throw the scroll position back to the top.
  List<MeasurementEntry> _entriesOf(AsyncValue<List<MeasurementEntry>> page) =>
      _lastEntries = page.value ?? _lastEntries;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.of(context).position;
    if (position != _position) {
      _position?.removeListener(_growIfNearEnd);
      _position = position..addListener(_growIfNearEnd);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_growIfNearEnd);
    super.dispose();
  }

  // Grown before the end is reached, so the next page is there by the time
  // the user gets to it
  void _growIfNearEnd() {
    final position = _position;
    if (!mounted || !_hasMore || position == null || !position.hasContentDimensions) {
      return;
    }
    if (position.extentAfter < 200) {
      _hasMore = false;
      setState(() => limit += _pageSize);
    }
  }

  /// [hasMore] says whether the page came back full, i.e. whether asking for
  /// a larger one can yield anything. It cannot be read off [itemCount], which
  /// counts what is listed rather than what was read: a group lists one
  /// reading per several entries.
  Widget _pagedList({
    required int itemCount,
    required bool hasMore,
    required Widget? Function(BuildContext context, int index) itemBuilder,
  }) {
    _hasMore = hasMore;
    // A page too short to scroll sends no scroll updates, so check once laid out
    WidgetsBinding.instance.addPostFrameCallback((_) => _growIfNearEnd());

    return SliverPadding(
      // Bottom space so the FAB does not cover the last entry
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 80),
      sliver: SliverList.builder(
        itemCount: itemCount,
        itemBuilder: itemBuilder,
      ),
    );
  }
}
