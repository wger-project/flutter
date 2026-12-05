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

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:powersync/powersync.dart' as ps;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/core/network/auth_credentials_storage.dart';
import 'package:wger/core/shared_preferences.dart';
import 'package:wger/features/health/models/health_metric.dart';
import 'package:wger/features/health/models/health_reading.dart';
import 'package:wger/features/health/providers/health_importer.dart';
import 'package:wger/features/health/providers/health_repository.dart';
import 'package:wger/features/measurements/models/measurement_category.dart';
import 'package:wger/features/measurements/models/measurement_entry.dart';
import 'package:wger/features/measurements/providers/measurement_repository.dart';

import '../../../helpers/dst.dart';
import 'health_importer_test.mocks.dart';

// Platform record ids are UUIDs in production and only pass through unchanged
// if they are, so the fixtures use real ones behind readable names.
const _idBf1 = '00000001-0000-4000-8000-000000000001'; // bf-1
const _idBf2 = '00000002-0000-4000-8000-000000000002'; // bf-2
const _idBp1 = '00000003-0000-4000-8000-000000000003'; // bp-1
const _idH1 = '00000004-0000-4000-8000-000000000004'; // h-1
const _idHInterval = '00000005-0000-4000-8000-000000000005'; // h-interval
const _idHr1 = '00000006-0000-4000-8000-000000000006'; // hr-1
const _idHr2 = '00000007-0000-4000-8000-000000000007'; // hr-2
const _idHr3 = '00000008-0000-4000-8000-000000000008'; // hr-3
const _idRhr1 = '00000009-0000-4000-8000-000000000009'; // rhr-1
const _idS1 = '0000000a-0000-4000-8000-000000000010'; // s-1
const _idS2 = '0000000b-0000-4000-8000-000000000011'; // s-2
const _idS3 = '0000000c-0000-4000-8000-000000000012'; // s-3
const _idS4 = '0000000f-0000-4000-8000-000000000015'; // s-4
const _idW1 = '0000000d-0000-4000-8000-000000000013'; // w-1
const _idWLb = '0000000e-0000-4000-8000-000000000014'; // w-lb

// Category ids are UUIDs too, and dailyAggregateExternalId parses them as the
// v5 namespace.
const _catHrId = 'aaaaaaaa-0000-4000-8000-000000000001';
const _catSleepId = 'bbbbbbbb-0000-4000-8000-000000000002';

@GenerateMocks([HealthRepository, MeasurementRepository, AuthCredentialsStorage])
void main() {
  // SharedPreferencesAsync needs a binding for its platform channel
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockHealthRepository health;
  late MockMeasurementRepository measurements;
  late MockAuthCredentialsStorage credentials;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    // SharedPreferencesAsync captures the platform instance in its constructor,
    // and PreferenceHelper builds its own once for the whole run, so the line
    // above only takes effect for the first test. Clear what this suite writes
    await PreferenceHelper.instance.clearHealthSyncPreferences();
    await PreferenceHelper.instance.setHealthSyncEnabled(true);

    health = MockHealthRepository();
    measurements = MockMeasurementRepository();
    credentials = MockAuthCredentialsStorage();
    when(credentials.dbOwnerUserId()).thenAnswer((_) async => '2');

    when(health.ensureAuthorized(any)).thenAnswer((_) async => true);
    when(health.readableTypes(any)).thenAnswer(
      (invocation) async => (invocation.positionalArguments.first as List<HealthDataType>).toSet(),
    );
    when(health.sourceName).thenReturn('apple');
    // iOS by default: summed metrics stay raw sums
    when(health.hasPlatformTotals).thenReturn(false);
    when(health.platformTotal(any, any, any)).thenAnswer((_) async => null);
    when(measurements.addLocalDrift(any)).thenAnswer((_) async {});
    when(measurements.updateLocalDrift(any)).thenAnswer((_) async {});
    when(measurements.addLocalDriftCategory(any)).thenAnswer((_) async {});
    when(measurements.addLocalDriftCategoryGroup(any)).thenAnswer((_) async {});
    when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
    when(measurements.getExternalIds(any)).thenAnswer((_) async => <String>{});
    when(
      measurements.getEntriesByExternalId(any),
    ).thenAnswer((_) async => <String, MeasurementEntry>{});
    when(measurements.hasEntries(any)).thenAnswer((_) async => false);
  });

  HealthImporter createImporter({void Function(HealthSyncProgress)? onProgress}) => HealthImporter(
    health: health,
    measurements: measurements,
    prefs: PreferenceHelper.instance,
    credentials: credentials,
    onProgress: onProgress,
  );

  /// One run, reduced to the number of entries it wrote.
  Future<int> runImport() async => (await createImporter().run()).imported;

  /// A watermark for every enabled metric, i.e. what an install that has
  /// imported before looks like.
  Future<void> seedWatermarks(String timestamp) =>
      PreferenceHelper.instance.setHealthSyncWatermarks({
        for (final metric in healthMetrics) metric.metricType.name: timestamp,
      });

  /// How far [type] has been imported, null while it has no watermark.
  Future<String?> watermarkOf(MetricType type) async =>
      (await PreferenceHelper.instance.getHealthSyncWatermarks())[type.name];

  /// A category for every enabled metric, components included, all on the ids
  /// the sync derives. Without them the sync reads the full history instead of
  /// starting from the watermark.
  List<MeasurementCategory> categoriesForEveryMetric() {
    final categories = <MeasurementCategory>[];
    for (final metric in healthMetrics) {
      if (metric.metricType == MetricType.bodyWeight) {
        categories.add(
          MeasurementCategory(
            id: 'official-body-weight',
            name: 'Body weight',
            unit: 'kg',
            metricType: MetricType.bodyWeight,
            isOfficial: true,
          ),
        );
        continue;
      }

      final parentId = deterministicCategoryId('2', metric.metricType);
      categories.add(
        MeasurementCategory(
          id: parentId,
          name: metric.canonicalName,
          unit: metric.unit,
          metricType: metric.metricType,
        ),
      );
      for (final (order, metricType) in metric.metricType.components.indexed) {
        categories.add(
          MeasurementCategory(
            id: deterministicCategoryId('2', metricType),
            name: metricType.canonicalName,
            unit: metricType.defaultUnit,
            metricType: metricType,
            parentId: parentId,
            order: order,
          ),
        );
      }
    }
    return categories;
  }

  /// The start of the window the sync asked the platform for, per data type.
  ///
  /// Every metric is read separately and a metric that aggregates per day
  /// starts at the beginning of its own day, so the starts differ.
  Map<HealthDataType, DateTime> capturedReadStarts() {
    final captured = verify(
      health.read(
        types: captureAnyNamed('types'),
        start: captureAnyNamed('start'),
        end: anyNamed('end'),
        window: anyNamed('window'),
        onBatch: anyNamed('onBatch'),
        onWindow: anyNamed('onWindow'),
      ),
    ).captured;

    final starts = <HealthDataType, DateTime>{};
    for (var i = 0; i < captured.length; i += 2) {
      for (final type in captured[i] as List<HealthDataType>) {
        starts[type] = captured[i + 1] as DateTime;
      }
    }
    return starts;
  }

  /// The start of the window for the metric reading [type], body weight by
  /// default: a plain sample metric, which reads from the unrounded start
  DateTime capturedReadStart([HealthDataType type = HealthDataType.WEIGHT]) =>
      capturedReadStarts()[type]!;

  /// How many windows the platform reads the sync asked for add up to, i.e.
  /// how often [HealthRepository.read] queries the platform.
  int capturedWindowCount() {
    final captured = verify(
      health.read(
        types: anyNamed('types'),
        start: captureAnyNamed('start'),
        end: captureAnyNamed('end'),
        window: captureAnyNamed('window'),
        onBatch: anyNamed('onBatch'),
        onWindow: anyNamed('onWindow'),
      ),
    ).captured;

    var windows = 0;
    for (var i = 0; i < captured.length; i += 3) {
      final span = (captured[i + 1] as DateTime).difference(captured[i] as DateTime);
      windows += (span.inMicroseconds / (captured[i + 2] as Duration).inMicroseconds).ceil();
    }
    return windows;
  }

  /// Every health data type the sync asked the platform for
  List<HealthDataType> capturedReadTypes() => verify(
    health.read(
      types: captureAnyNamed('types'),
      start: anyNamed('start'),
      end: anyNamed('end'),
      window: anyNamed('window'),
      onBatch: anyNamed('onBatch'),
      onWindow: anyNamed('onWindow'),
    ),
  ).captured.cast<List<HealthDataType>>().expand((types) => types).toList();

  /// Stubs the platform read to hand [readings] over as one batch whose
  /// window ends at the end of the read.
  void stubReadings(List<HealthReading> readings) {
    when(
      health.read(
        types: anyNamed('types'),
        start: anyNamed('start'),
        end: anyNamed('end'),
        window: anyNamed('window'),
        onBatch: anyNamed('onBatch'),
        onWindow: anyNamed('onWindow'),
      ),
    ).thenAnswer((invocation) async {
      if (readings.isEmpty) {
        return;
      }
      final onBatch =
          invocation.namedArguments[#onBatch]
              as Future<void> Function(List<HealthReading>, DateTime);
      await onBatch(readings, invocation.namedArguments[#end] as DateTime);
    });
  }

  /// Stubs the platform read to hand the metric reading [type] its
  /// [batches] in order, each with its window end; a null window end means
  /// the end of the read. Every other metric reads empty.
  void stubBatchesFor(HealthDataType type, List<(List<HealthReading>, DateTime?)> batches) {
    when(
      health.read(
        types: anyNamed('types'),
        start: anyNamed('start'),
        end: anyNamed('end'),
        window: anyNamed('window'),
        onBatch: anyNamed('onBatch'),
        onWindow: anyNamed('onWindow'),
      ),
    ).thenAnswer((invocation) async {
      if (!(invocation.namedArguments[#types] as List<HealthDataType>).contains(type)) {
        return;
      }
      final onBatch =
          invocation.namedArguments[#onBatch]
              as Future<void> Function(List<HealthReading>, DateTime);
      for (final (readings, windowEnd) in batches) {
        await onBatch(readings, windowEnd ?? invocation.namedArguments[#end] as DateTime);
      }
    });
  }

  group('run', () {
    test('never asks for permissions itself, it would prompt out of nowhere', () async {
      stubReadings([]);

      await runImport();

      verify(health.readableTypes(any)).called(1);
      verifyNever(health.ensureAuthorized(any));
    });

    test('flags missing permissions instead of reading', () async {
      when(health.readableTypes(any)).thenAnswer((_) async => <HealthDataType>{});

      final result = await createImporter().run();

      expect(result.imported, 0);
      expect(result.issue, HealthSyncIssue.permissionsMissing);
      verifyNever(
        health.read(
          types: anyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: anyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      );
    });

    test('a metric without access costs only itself its import', () async {
      // Both platforms hand out access per type, and Health Connect invites
      // the user to untick single ones, so one declined type must not stop
      // everything else
      final bloodPressure = healthMetrics.firstWhere(
        (m) => m.metricType == MetricType.bloodPressure,
      );
      when(health.readableTypes(any)).thenAnswer(
        (invocation) async => (invocation.positionalArguments.first as List<HealthDataType>)
            .toSet()
            .difference(bloodPressure.dataTypes.toSet()),
      );
      stubReadings([
        HealthReading(
          type: HealthDataType.BODY_FAT_PERCENTAGE,
          value: 0.2,
          date: DateTime(2026, 1, 1),
          externalId: _idBf1,
        ),
      ]);

      final result = await createImporter().run();

      expect(result.imported, 1);
      expect(result.issue, isNull);
      // The declined types are not even asked for
      final requested = capturedReadTypes();
      expect(requested, isNot(contains(HealthDataType.BLOOD_PRESSURE_SYSTOLIC)));
      expect(requested, contains(HealthDataType.BODY_FAT_PERCENTAGE));
    });

    test('reads the full history when a type becomes readable', () async {
      // Granting access to a type that was declined leaves the same hole as a
      // deleted category: nothing was ever imported for it
      await seedWatermarks('2026-06-01T12:00:00.000');
      await PreferenceHelper.instance.setHealthSyncReadableTypes([
        HealthDataType.BODY_FAT_PERCENTAGE.name,
      ]);
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();

      expect(capturedReadStart(), DateTime(2020));
    });

    test('only the metrics of a newly readable type read their full history', () async {
      // One granted permission used to send every metric back to 2020, which
      // is years of platform records read to import nothing
      await seedWatermarks('2026-06-01T12:00:00.000');
      await PreferenceHelper.instance.setHealthSyncReadableTypes([
        for (final metric in healthMetrics)
          for (final type in metric.dataTypes)
            if (type != HealthDataType.BODY_FAT_PERCENTAGE) type.name,
      ]);
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();

      // Read once: every verify() consumes the calls it matched
      final starts = capturedReadStarts();
      expect(starts[HealthDataType.BODY_FAT_PERCENTAGE], DateTime(2020));
      expect(starts[HealthDataType.WEIGHT], DateTime(2026, 5, 2, 12));
    });

    test('stays on the watermark while the readable types are unchanged', () async {
      await seedWatermarks('2026-06-01T12:00:00.000');
      await PreferenceHelper.instance.setHealthSyncReadableTypes([
        for (final metric in healthMetrics)
          for (final type in metric.dataTypes) type.name,
      ]);
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();

      expect(capturedReadStart(), DateTime(2026, 5, 2, 12));
    });

    test('reads the history of the summed metrics once more for the platform totals', () async {
      // Their days imported before held the double counted raw sum
      await seedWatermarks('2026-06-01T12:00:00.000');
      await PreferenceHelper.instance.setHealthSyncReadableTypes([
        for (final metric in healthMetrics)
          for (final type in metric.dataTypes) type.name,
      ]);
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      when(health.hasPlatformTotals).thenReturn(true);
      stubReadings([]);

      await runImport();

      final starts = capturedReadStarts();
      expect(starts[HealthDataType.STEPS], DateTime(2020));
      expect(starts[HealthDataType.DISTANCE_DELTA], DateTime(2020));
      expect(starts[HealthDataType.ACTIVE_ENERGY_BURNED], DateTime(2020));
      expect(starts[HealthDataType.WEIGHT], DateTime(2026, 5, 2, 12));

      await runImport();

      expect(capturedReadStarts()[HealthDataType.STEPS]!.isAfter(DateTime(2020)), isTrue);
    });

    test('a read the platform refuses for authorization is a permission issue', () async {
      // The one permission problem iOS reports at all, and what a reinstall
      // leaves behind: the preference says enabled, HealthKit disagrees
      when(
        health.read(
          types: anyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: anyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      ).thenThrow(
        PlatformException(
          code: 'HEALTH_ERROR',
          message: 'Error getting health data: Authorization not determined',
        ),
      );

      final result = await createImporter().run();

      expect(result.imported, 0);
      expect(result.issue, HealthSyncIssue.permissionsMissing);
    });

    test('any other failure is reported as a plain failure', () async {
      when(
        health.read(
          types: anyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: anyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      ).thenThrow(Exception('boom'));

      final result = await createImporter().run();

      expect(result.imported, 0);
      expect(result.issue, HealthSyncIssue.failed);
    });

    test('without an owner of the local database nothing is read', () async {
      // The category ids are derived from the user, without one another
      // device could not recognise the categories this run would create
      when(credentials.dbOwnerUserId()).thenAnswer((_) async => null);

      final result = await createImporter().run();

      expect(result, (imported: 0, issue: HealthSyncIssue.failed, completed: false));
      verifyNever(measurements.getCategoriesOnce());
      verifyNever(
        health.read(
          types: anyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: anyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      );
    });

    group('giving up before the first metric', () {
      test('a refused authorization is a permission issue', () async {
        when(health.readableTypes(any)).thenThrow(
          PlatformException(
            code: 'HEALTH_ERROR',
            message: 'Error getting health data: Authorization not determined',
          ),
        );

        final result = await createImporter().run();

        expect(result, (
          imported: 0,
          issue: HealthSyncIssue.permissionsMissing,
          completed: false,
        ));
      });

      test('anything else is a plain failure', () async {
        when(measurements.getCategoriesOnce()).thenThrow(Exception('database closed'));

        final result = await createImporter().run();

        expect(result, (imported: 0, issue: HealthSyncIssue.failed, completed: false));
      });
    });

    test('one failing metric does not cost the others their import', () async {
      // Writing the body fat entry fails; height must still make it in, and
      // the watermark must stay put so the lost readings stay in the window
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      when(measurements.addLocalDrift(any)).thenAnswer((invocation) async {
        final entry = invocation.positionalArguments.first as MeasurementEntry;
        if (entry.value == 20) {
          throw Exception('write failed');
        }
      });
      stubReadings([
        HealthReading(
          type: HealthDataType.BODY_FAT_PERCENTAGE,
          value: 0.2,
          date: DateTime(2026, 1, 1),
          externalId: _idBf1,
        ),
        HealthReading(
          type: HealthDataType.HEIGHT,
          value: 1.8,
          date: DateTime(2026, 1, 2),
          externalId: _idH1,
        ),
      ]);

      final result = await createImporter().run();

      expect(result.imported, 1);
      expect(result.issue, HealthSyncIssue.failed);
      // Body fat keeps its full-window read, height moves on without it
      expect(await watermarkOf(MetricType.bodyFat), isNull);
      expect(await watermarkOf(MetricType.height), isNotNull);
    });

    test('imports enabled metrics into new categories with converted values', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.BODY_FAT_PERCENTAGE,
          value: 0.2,
          date: DateTime(2026, 1, 1),
          externalId: _idBf1,
        ),
        HealthReading(
          type: HealthDataType.HEIGHT,
          // 1.803 * 100 is 180.29999999999998 in double arithmetic; the
          // server's Decimal(2) validation requires the stored value to be
          // rounded to exactly 180.3
          value: 1.803,
          date: DateTime(2026, 1, 2),
          externalId: _idH1,
        ),
        // A blood pressure reading is the systolic/diastolic pair sharing one
        // timestamp; Health Connect also shares the record uuid between them
        HealthReading(
          type: HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
          value: 120,
          date: DateTime(2026, 1, 3),
          externalId: _idBp1,
        ),
        HealthReading(
          type: HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
          value: 80,
          date: DateTime(2026, 1, 3),
          externalId: _idBp1,
        ),
      ]);

      final count = await runImport();
      expect(count, 4);

      // Leaf categories are single inserts, a group arrives as one
      // transactional write of the parent with its children
      final createdCategories = [
        ...verify(
          measurements.addLocalDriftCategory(captureAny),
        ).captured.cast<MeasurementCategory>(),
        ...verify(
          measurements.addLocalDriftCategoryGroup(captureAny),
        ).captured.cast<List<MeasurementCategory>>().flattened,
      ];
      expect(
        createdCategories.map((c) => c.metricType),
        containsAll([MetricType.bodyFat, MetricType.height, MetricType.bloodPressure]),
      );

      // Blood pressure becomes a group: the typed parent stays entry-free,
      // the readings go into its ordered children
      final bloodPressure = createdCategories.firstWhere(
        (c) => c.metricType == MetricType.bloodPressure,
      );
      expect(bloodPressure.parentId, isNull);
      final systolic = createdCategories.firstWhere(
        (c) => c.metricType == MetricType.bloodPressureSystolic,
      );
      final diastolic = createdCategories.firstWhere(
        (c) => c.metricType == MetricType.bloodPressureDiastolic,
      );
      expect(systolic.name, 'Systolic');
      expect(systolic.parentId, bloodPressure.id);
      expect(systolic.order, 0);
      expect(diastolic.name, 'Diastolic');
      expect(diastolic.parentId, bloodPressure.id);
      expect(diastolic.order, 1);

      // Every created category takes the id derived from user and metric
      // type, which is the one the server derives as well
      for (final category in createdCategories) {
        expect(category.id, deterministicCategoryId('2', category.metricType));
      }

      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();

      final bodyFat = entries.firstWhere((e) => e.externalId == _idBf1);
      expect(bodyFat.value, closeTo(20, 0.001)); // fraction -> percent
      expect(bodyFat.source, 'apple');
      // No unit key (category unit applies), but the conversion provenance
      // keeps the platform's original value
      expect(bodyFat.extraData, {
        'recording_method': 'unknown',
        'record_type': 'BODY_FAT_PERCENTAGE',
        'source_value': 0.2,
      });

      final height = entries.firstWhere((e) => e.externalId == _idH1);
      expect(height.value, 180.3); // meters -> cm, rounded to two decimals

      final systolicEntry = entries.firstWhere((e) => e.categoryId == systolic.id);
      final diastolicEntry = entries.firstWhere((e) => e.categoryId == diastolic.id);
      expect(systolicEntry.value, 120);
      expect(diastolicEntry.value, 80);
      // The pair keeps its shared timestamp and record uuid
      expect(systolicEntry.date, diastolicEntry.date);
      expect(systolicEntry.externalId, _idBp1);
      expect(diastolicEntry.externalId, _idBp1);
      expect(entries, hasLength(4));

      // The newest imported reading date becomes the metric's next watermark
      expect(
        await watermarkOf(MetricType.bloodPressure),
        DateTime(2026, 1, 3).toIso8601String(),
      );
    });

    test('folds a non-UUID platform id into a UUID and keeps the original', () async {
      // Health Connect only documents Metadata.id as a String; a non-UUID would
      // be rejected permanently by the server's UUIDField
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.HEIGHT,
          value: 1.8,
          date: DateTime(2026, 1, 2),
          externalId: 'not-a-uuid-42',
        ),
      ]);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.externalId, matches(RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')));
      // The platform's own id survives for the later delete sync
      expect(entry.extraData?['source_record_id'], 'not-a-uuid-42');
    });

    test('passes a valid platform UUID through untouched', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.HEIGHT,
          value: 1.8,
          date: DateTime(2026, 1, 2),
          externalId: '3f2504e0-4f89-41d3-9a0c-0305e82c3301',
        ),
      ]);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.externalId, '3f2504e0-4f89-41d3-9a0c-0305e82c3301');
      expect(entry.extraData, isNot(contains('source_record_id')));
    });

    test('dedups folded ids on re-import', () async {
      // The fold is deterministic, so the second sync recognises the entry
      final existing = MeasurementCategory(
        id: _catHrId,
        name: 'Height',
        unit: 'cm',
        metricType: MetricType.height,
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [existing]);
      stubReadings([
        HealthReading(
          type: HealthDataType.HEIGHT,
          value: 1.8,
          date: DateTime(2026, 1, 2),
          externalId: 'not-a-uuid-42',
        ),
      ]);

      await runImport();
      final firstId =
          (verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry)
              .externalId!;

      // Same reading again, with the entry already stored under the folded id
      when(measurements.getExternalIds(_catHrId)).thenAnswer((_) async => {firstId});

      final count = await runImport();

      expect(count, 0);
      verifyNever(measurements.addLocalDrift(any));
    });

    test('skips readings already imported (dedup by externalId)', () async {
      final existing = MeasurementCategory(
        id: 'cat-bf',
        name: 'Body fat',
        unit: '%',
        metricType: MetricType.bodyFat,
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [existing]);
      when(measurements.getExternalIds('cat-bf')).thenAnswer((_) async => {_idBf1});
      stubReadings([
        HealthReading(
          type: HealthDataType.BODY_FAT_PERCENTAGE,
          value: 0.2,
          date: DateTime(2026, 1, 1),
          externalId: _idBf1, // already imported
        ),
        HealthReading(
          type: HealthDataType.BODY_FAT_PERCENTAGE,
          value: 0.22,
          date: DateTime(2026, 1, 3),
          externalId: _idBf2, // new
        ),
      ]);

      final count = await runImport();
      expect(count, 1);
      verifyNever(measurements.addLocalDriftCategory(any));

      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      expect(entries.single.externalId, _idBf2);
    });

    test('drops a reading outside the limits of its metric type', () async {
      stubReadings([
        HealthReading(
          type: HealthDataType.BODY_FAT_PERCENTAGE,
          value: 0.9, // 90 %, more than the server accepts
          date: DateTime(2026, 1, 1),
          externalId: _idBf1,
        ),
        HealthReading(
          type: HealthDataType.BODY_FAT_PERCENTAGE,
          value: 0.22,
          date: DateTime(2026, 1, 3),
          externalId: _idBf2,
        ),
      ]);

      final count = await runImport();

      expect(count, 1);
      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      expect(entries.single.externalId, _idBf2);
    });

    test('imports weight only into the official body weight category', () async {
      // A user-created lookalike must not receive the readings
      final lookalike = MeasurementCategory(
        id: 'cat-custom',
        name: 'Weight',
        unit: 'kg',
        metricType: MetricType.bodyWeight,
      );
      final official = MeasurementCategory(
        id: 'cat-official',
        name: 'Weight',
        unit: 'kg',
        metricType: MetricType.bodyWeight,
        isOfficial: true,
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [lookalike, official]);
      stubReadings([
        HealthReading(
          type: HealthDataType.WEIGHT,
          value: 80.5,
          date: DateTime(2026, 1, 1),
          externalId: _idW1,
        ),
      ]);

      final count = await runImport();
      expect(count, 1);
      verifyNever(measurements.addLocalDriftCategory(any));

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.categoryId, 'cat-official');
      // Stored unconverted, with the unit and the recording provenance stamped
      expect(entry.value, 80.5);
      expect(entry.extraData, {
        'unit': 'kg',
        'recording_method': 'unknown',
        'record_type': 'WEIGHT',
      });
    });

    test('converts pound readings to kg and keeps the original', () async {
      final official = MeasurementCategory(
        id: 'cat-official',
        name: 'Weight',
        unit: 'kg',
        metricType: MetricType.bodyWeight,
        isOfficial: true,
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [official]);
      stubReadings([
        HealthReading(
          type: HealthDataType.WEIGHT,
          value: 177.0,
          unit: HealthDataUnit.POUND,
          date: DateTime(2026, 1, 1),
          externalId: _idWLb,
          recordingMethod: RecordingMethod.manual,
          sourceName: 'Withings Body+',
        ),
      ]);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      // 177 lb * 0.45359237 = 80.29 kg
      expect(entry.value, 80.29);
      expect(entry.extraData, {
        'unit': 'kg',
        'recording_method': 'manual',
        'record_type': 'WEIGHT',
        'source_name': 'Withings Body+',
        'source_value': 177.0,
        'source_unit': 'lb',
      });
    });

    test('aggregates heart rate into one entry per day', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.HEART_RATE,
          value: 60,
          date: DateTime(2026, 1, 1, 8),
          externalId: _idHr1,
        ),
        HealthReading(
          type: HealthDataType.HEART_RATE,
          value: 71,
          date: DateTime(2026, 1, 1, 20),
          externalId: _idHr2,
        ),
        HealthReading(
          type: HealthDataType.HEART_RATE,
          value: 64,
          date: DateTime(2026, 1, 2, 9),
          externalId: _idHr3,
        ),
      ]);

      final count = await runImport();

      // Three samples become two daily entries
      expect(count, 2);
      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      expect(entries, hasLength(2));

      final categoryId =
          (verify(measurements.addLocalDriftCategory(captureAny)).captured.single
                  as MeasurementCategory)
              .id!;

      final day1 = entries.firstWhere(
        (e) => e.externalId == dailyAggregateExternalId(categoryId, DateTime(2026, 1, 1)),
      );
      expect(day1.date, DateTime(2026, 1, 1));
      expect(day1.value, 65.5); // (60 + 71) / 2
      expect(day1.extraData, {
        'min': 60,
        'max': 71,
        'sample_count': 2,
        'record_type': 'HEART_RATE',
      });

      final day2 = entries.firstWhere(
        (e) => e.externalId == dailyAggregateExternalId(categoryId, DateTime(2026, 1, 2)),
      );
      expect(day2.value, 64);
      expect(day2.extraData?['sample_count'], 1);

      // The watermark tracks the newest sample, not the aggregate's date
      expect(
        await watermarkOf(MetricType.heartRate),
        DateTime(2026, 1, 2, 9).toIso8601String(),
      );
    });

    test('takes a summed day total from the platform, not the raw sum', () async {
      // A watch writes a workout's steps twice, once in its interval buckets
      // and once as a record of its own. Health Connect counts the overlap
      // once; adding up the raw records counts it twice.
      when(health.hasPlatformTotals).thenReturn(true);
      when(health.platformTotal(HealthDataType.STEPS, any, any)).thenAnswer((_) async => 7873);
      stubReadings([
        HealthReading(
          type: HealthDataType.STEPS,
          value: 3866,
          date: DateTime(2026, 10, 4, 11),
          dateTo: DateTime(2026, 10, 4, 11, 30),
          externalId: _idS1,
        ),
        HealthReading(
          type: HealthDataType.STEPS,
          value: 4007,
          date: DateTime(2026, 10, 4, 11, 30),
          dateTo: DateTime(2026, 10, 4, 12),
          externalId: _idS2,
        ),
        HealthReading(
          type: HealthDataType.STEPS,
          value: 7813,
          date: DateTime(2026, 10, 4, 11, 8),
          dateTo: DateTime(2026, 10, 4, 11, 55),
          externalId: _idS3,
        ),
      ]);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.date, DateTime(2026, 10, 4));
      expect(entry.value, 7873); // not 15686
      expect(entry.extraData!['aggregated_by'], 'platform');
      verify(
        health.platformTotal(HealthDataType.STEPS, DateTime(2026, 10, 4), DateTime(2026, 10, 5)),
      ).called(1);
    });

    // Back to back, like a watch's interval buckets
    final adjacentSteps = [
      HealthReading(
        type: HealthDataType.STEPS,
        value: 3866,
        date: DateTime(2026, 10, 4, 11),
        dateTo: DateTime(2026, 10, 4, 11, 30),
        externalId: _idS1,
      ),
      HealthReading(
        type: HealthDataType.STEPS,
        value: 133,
        date: DateTime(2026, 10, 4, 10, 30),
        dateTo: DateTime(2026, 10, 4, 11),
        externalId: _idS2,
      ),
    ];
    final overlappingSteps = [
      ...adjacentSteps,
      HealthReading(
        type: HealthDataType.STEPS,
        value: 1000,
        date: DateTime(2026, 10, 4, 10, 45),
        dateTo: DateTime(2026, 10, 4, 11, 15),
        externalId: _idS3,
      ),
    ];

    test('sums records that do not overlap without asking the platform', () async {
      when(health.hasPlatformTotals).thenReturn(true);
      stubReadings(adjacentSteps);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.value, 3999);
      verifyNever(health.platformTotal(any, any, any));
    });

    test('falls back to the raw sum when the platform has no total', () async {
      when(health.hasPlatformTotals).thenReturn(true);
      stubReadings(overlappingSteps);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.value, 4999);
      expect(entry.extraData, isNot(contains('aggregated_by')));
      verify(health.platformTotal(HealthDataType.STEPS, any, any)).called(1);
    });

    test('falls back to the raw sum when the platform total is 0', () async {
      when(health.hasPlatformTotals).thenReturn(true);
      when(health.platformTotal(HealthDataType.STEPS, any, any)).thenAnswer((_) async => 0);
      stubReadings(overlappingSteps);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.value, 4999);
    });

    test('keeps the raw sum where the platform has no totals', () async {
      stubReadings(overlappingSteps);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.value, 4999);
      verifyNever(health.platformTotal(any, any, any));
    });

    test('converts a platform total into the category unit', () async {
      when(health.hasPlatformTotals).thenReturn(true);
      when(
        health.platformTotal(HealthDataType.DISTANCE_DELTA, any, any),
      ).thenAnswer((_) async => 6800);
      stubReadings([
        for (final r in overlappingSteps)
          HealthReading(
            type: HealthDataType.DISTANCE_DELTA,
            value: r.value,
            date: r.date,
            dateTo: r.dateTo,
            externalId: r.externalId,
          ),
      ]);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.value, 6.8);
    });

    test('aggregates a day split across two read windows once', () async {
      // The batches arrive per window, but a day whose samples straddle a
      // window boundary must still become a single aggregate of all of them
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubBatchesFor(HealthDataType.HEART_RATE, [
        (
          [
            HealthReading(
              type: HealthDataType.HEART_RATE,
              value: 60,
              date: DateTime(2026, 1, 1, 8),
              externalId: _idHr1,
            ),
          ],
          DateTime(2026, 1, 1, 12),
        ),
        (
          [
            HealthReading(
              type: HealthDataType.HEART_RATE,
              value: 70,
              date: DateTime(2026, 1, 1, 20),
              externalId: _idHr2,
            ),
            HealthReading(
              type: HealthDataType.HEART_RATE,
              value: 64,
              date: DateTime(2026, 1, 2, 9),
              externalId: _idHr3,
            ),
          ],
          null,
        ),
      ]);

      final count = await runImport();

      expect(count, 2);
      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      expect(entries, hasLength(2));

      final categoryId =
          (verify(measurements.addLocalDriftCategory(captureAny)).captured.single
                  as MeasurementCategory)
              .id!;
      final day1 = entries.firstWhere(
        (e) => e.externalId == dailyAggregateExternalId(categoryId, DateTime(2026, 1, 1)),
      );
      expect(day1.value, 65); // (60 + 70) / 2, across the boundary
      expect(day1.extraData?['sample_count'], 2);
    });

    test('a raw metric imports every window into one category', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubBatchesFor(HealthDataType.BODY_FAT_PERCENTAGE, [
        (
          [
            HealthReading(
              type: HealthDataType.BODY_FAT_PERCENTAGE,
              value: 0.2,
              date: DateTime(2026, 1, 1),
              externalId: _idBf1,
            ),
          ],
          DateTime(2026, 2, 1),
        ),
        (
          [
            HealthReading(
              type: HealthDataType.BODY_FAT_PERCENTAGE,
              value: 0.22,
              date: DateTime(2026, 2, 10),
              externalId: _idBf2,
            ),
          ],
          null,
        ),
      ]);

      final count = await runImport();

      expect(count, 2);
      // The category is resolved on the first delivering batch and reused
      final created = verify(
        measurements.addLocalDriftCategory(captureAny),
      ).captured.cast<MeasurementCategory>();
      expect(created.single.metricType, MetricType.bodyFat);
      expect(
        await watermarkOf(MetricType.bodyFat),
        DateTime(2026, 2, 10).toIso8601String(),
      );
    });

    test('keeps resting heart rate in its own category, imported raw', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.HEART_RATE,
          value: 70,
          date: DateTime(2026, 1, 1, 8),
          externalId: _idHr1,
        ),
        HealthReading(
          type: HealthDataType.RESTING_HEART_RATE,
          value: 52,
          date: DateTime(2026, 1, 1, 4),
          externalId: _idRhr1,
        ),
      ]);

      await runImport();

      final categories = verify(
        measurements.addLocalDriftCategory(captureAny),
      ).captured.cast<MeasurementCategory>();
      final heartRate = categories.firstWhere((c) => c.metricType == MetricType.heartRate);
      final resting = categories.firstWhere((c) => c.metricType == MetricType.restingHeartRate);
      expect(resting.id, isNot(heartRate.id));

      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      final restingEntry = entries.firstWhere((e) => e.categoryId == resting.id);
      // Raw import: the platform record uuid and timestamp are kept as-is,
      // no day- key and no aggregate extra_data
      expect(restingEntry.externalId, _idRhr1);
      expect(restingEntry.date, DateTime(2026, 1, 1, 4));
      expect(restingEntry.value, 52);
      expect(restingEntry.extraData, isNot(contains('sample_count')));
    });

    test('sums a night of sleep onto the wake day', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        // One night, split into segments across midnight: everything from
        // 18:00 onwards counts towards the following day
        HealthReading(
          type: HealthDataType.SLEEP_ASLEEP,
          value: 90,
          date: DateTime(2026, 1, 1, 22, 30),
          dateTo: DateTime(2026, 1, 2, 0, 0),
          externalId: _idS1,
        ),
        HealthReading(
          type: HealthDataType.SLEEP_ASLEEP,
          value: 360,
          date: DateTime(2026, 1, 2, 0, 0),
          dateTo: DateTime(2026, 1, 2, 6, 0),
          externalId: _idS2,
        ),
        // A nap in the afternoon lands on its own calendar day
        HealthReading(
          type: HealthDataType.SLEEP_ASLEEP,
          value: 30,
          date: DateTime(2026, 1, 2, 14, 0),
          dateTo: DateTime(2026, 1, 2, 14, 30),
          externalId: _idS3,
        ),
      ]);

      final count = await runImport();

      // All three segments belong to 2026-01-02, and only the total collects
      // them: the stage categories have no samples of their own here
      expect(count, 1);
      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      final categoryId = _sleepCategoryId(measurements, MetricType.sleepTotal);
      expect(entry.categoryId, categoryId);
      expect(entry.externalId, dailyAggregateExternalId(categoryId, DateTime(2026, 1, 2)));
      expect(entry.date, DateTime(2026, 1, 2));
      expect(entry.value, 480); // 90 + 360 + 30 minutes
      expect(entry.extraData, {
        'sample_count': 3,
        'record_type': 'SLEEP_ASLEEP',
        // The window the segments really cover, since the entry's date is the
        // wake day rather than the samples' calendar day
        'date_from': DateTime(2026, 1, 1, 22, 30).toIso8601String(),
        'date_to': DateTime(2026, 1, 2, 14, 30).toIso8601String(),
      });
      // A summed metric has no meaningful per-sample min/max
      expect(entry.extraData, isNot(contains('min')));
    });

    test('splits sleep into separate days at the rollover hour', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        // 17:59 still belongs to the first day, 18:00 already to the next
        HealthReading(
          type: HealthDataType.SLEEP_ASLEEP,
          value: 20,
          date: DateTime(2026, 1, 1, 17, 59),
          externalId: _idS1,
        ),
        HealthReading(
          type: HealthDataType.SLEEP_ASLEEP,
          value: 400,
          date: DateTime(2026, 1, 1, 18, 0),
          externalId: _idS2,
        ),
      ]);

      final count = await runImport();

      expect(count, 2);
      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      final categoryId = _sleepCategoryId(measurements, MetricType.sleepTotal);
      final byDay = {
        for (final e in entries) e.externalId: e.value,
      };
      expect(byDay[dailyAggregateExternalId(categoryId, DateTime(2026, 1, 1))], 20);
      expect(byDay[dailyAggregateExternalId(categoryId, DateTime(2026, 1, 2))], 400);
    });

    test(
      'keeps a night across a time change as one aggregate',
      () async {
        // A night that starts on the day the local zone switches, which is
        // 23 or 25 hours long. With +24h the two halves of the night key apart
        // but format to the same date, so both would claim one external id
        final day = requireDstDay(2026);
        DateTime at(int dayOffset, int hour) =>
            DateTime(day.year, day.month, day.day + dayOffset, hour);

        when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
        stubReadings([
          HealthReading(
            type: HealthDataType.SLEEP_ASLEEP,
            value: 120,
            date: at(0, 23),
            dateTo: at(1, 1),
            externalId: _idS1,
          ),
          HealthReading(
            type: HealthDataType.SLEEP_ASLEEP,
            value: 300,
            date: at(1, 1),
            dateTo: at(1, 6),
            externalId: _idS2,
          ),
        ]);

        final count = await runImport();

        expect(count, 1);
        final entry =
            verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
        final categoryId = _sleepCategoryId(measurements, MetricType.sleepTotal);
        final wakeUpDay = DateTime(day.year, day.month, day.day + 1);
        expect(entry.externalId, dailyAggregateExternalId(categoryId, wakeUpDay));
        expect(entry.date, wakeUpDay);
        expect(entry.value, 420);
      },
      skip: dstSkip(2026),
    );

    test('imports each sleep stage into its own category', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        // A night as a watch records it: stages rather than one asleep block
        HealthReading(
          type: HealthDataType.SLEEP_LIGHT,
          value: 120,
          date: DateTime(2026, 1, 1, 23, 0),
          dateTo: DateTime(2026, 1, 2, 1, 0),
          externalId: _idS1,
        ),
        HealthReading(
          type: HealthDataType.SLEEP_DEEP,
          value: 90,
          date: DateTime(2026, 1, 2, 1, 0),
          dateTo: DateTime(2026, 1, 2, 2, 30),
          externalId: _idS2,
        ),
        HealthReading(
          type: HealthDataType.SLEEP_REM,
          value: 60,
          date: DateTime(2026, 1, 2, 2, 30),
          dateTo: DateTime(2026, 1, 2, 3, 30),
          externalId: _idS3,
        ),
        HealthReading(
          type: HealthDataType.SLEEP_AWAKE,
          value: 15,
          date: DateTime(2026, 1, 2, 3, 30),
          dateTo: DateTime(2026, 1, 2, 3, 45),
          externalId: _idS4,
        ),
      ]);

      await runImport();

      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      final categories = verify(
        measurements.addLocalDriftCategoryGroup(captureAny),
      ).captured.cast<List<MeasurementCategory>>().flattened;
      final typeOf = {for (final c in categories) c.id: c.metricType};
      final byType = {for (final e in entries) typeOf[e.categoryId]: e.value};

      expect(byType[MetricType.sleepLight], 120);
      expect(byType[MetricType.sleepDeep], 90);
      expect(byType[MetricType.sleepRem], 60);
      expect(byType[MetricType.sleepAwake], 15);
      // The stages roll up into the total, the waking quarter hour does not
      expect(byType[MetricType.sleepTotal], 270);
      // The group itself never carries entries
      expect(byType.containsKey(MetricType.sleep), isFalse);
    });

    test('counts a night reported by two sources once', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        // The phone writes the whole night as undifferentiated sleep while the
        // watch writes the very same night as its stages. Adding the durations
        // up would report twice the sleep.
        HealthReading(
          type: HealthDataType.SLEEP_ASLEEP,
          value: 240,
          date: DateTime(2026, 1, 1, 23, 0),
          dateTo: DateTime(2026, 1, 2, 3, 0),
          externalId: _idS1,
        ),
        HealthReading(
          type: HealthDataType.SLEEP_LIGHT,
          value: 180,
          date: DateTime(2026, 1, 1, 23, 0),
          dateTo: DateTime(2026, 1, 2, 2, 0),
          externalId: _idS2,
        ),
        HealthReading(
          type: HealthDataType.SLEEP_DEEP,
          value: 60,
          date: DateTime(2026, 1, 2, 2, 0),
          dateTo: DateTime(2026, 1, 2, 3, 0),
          externalId: _idS3,
        ),
      ]);

      await runImport();

      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      final totalId = _sleepCategoryId(measurements, MetricType.sleepTotal);
      final total = entries.firstWhere((e) => e.categoryId == totalId);

      expect(total.value, 240);
      expect(total.extraData!['record_type'], 'SLEEP_ASLEEP,SLEEP_DEEP,SLEEP_LIGHT');
    });

    test('updates a daily aggregate when later samples change it', () async {
      final existing = MeasurementCategory(
        id: _catHrId,
        name: 'Heart rate',
        unit: 'bpm',
        metricType: MetricType.heartRate,
      );
      final stored = MeasurementEntry(
        id: 'e1',
        categoryId: _catHrId,
        date: DateTime(2026, 1, 1),
        value: 60,
        notes: '',
        externalId: dailyAggregateExternalId(_catHrId, DateTime(2026, 1, 1)),
        extraData: const {
          'min': 60,
          'max': 60,
          'sample_count': 1,
          'record_type': 'HEART_RATE',
        },
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [existing]);
      when(
        measurements.getEntriesByExternalId(_catHrId),
      ).thenAnswer((_) async => {stored.externalId!: stored});
      stubReadings([
        HealthReading(
          type: HealthDataType.HEART_RATE,
          value: 60,
          date: DateTime(2026, 1, 1, 8),
          externalId: _idHr1,
        ),
        // A sample that arrived after the previous sync
        HealthReading(
          type: HealthDataType.HEART_RATE,
          value: 70,
          date: DateTime(2026, 1, 1, 20),
          externalId: _idHr2,
        ),
      ]);

      final count = await runImport();

      expect(count, 1);
      verifyNever(measurements.addLocalDrift(any));
      final updated =
          verify(measurements.updateLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(updated.id, 'e1');
      expect(updated.value, 65);
      expect(updated.extraData, {
        'min': 60,
        'max': 70,
        'sample_count': 2,
        'record_type': 'HEART_RATE',
      });
    });

    test('leaves an unchanged daily aggregate alone', () async {
      final existing = MeasurementCategory(
        id: _catHrId,
        name: 'Heart rate',
        unit: 'bpm',
        metricType: MetricType.heartRate,
      );
      final stored = MeasurementEntry(
        id: 'e1',
        categoryId: _catHrId,
        date: DateTime(2026, 1, 1),
        value: 60,
        notes: '',
        externalId: dailyAggregateExternalId(_catHrId, DateTime(2026, 1, 1)),
        extraData: const {
          'min': 60,
          'max': 60,
          'sample_count': 1,
          'record_type': 'HEART_RATE',
        },
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [existing]);
      when(
        measurements.getEntriesByExternalId(_catHrId),
      ).thenAnswer((_) async => {stored.externalId!: stored});
      stubReadings([
        HealthReading(
          type: HealthDataType.HEART_RATE,
          value: 60,
          date: DateTime(2026, 1, 1, 8),
          externalId: _idHr1,
        ),
      ]);

      // Re-reading the same samples within the overlap window must not queue
      // a pointless sync upload
      final count = await runImport();

      expect(count, 0);
      verifyNever(measurements.addLocalDrift(any));
      verifyNever(measurements.updateLocalDrift(any));
    });

    test('imports blood pressure into an existing group by component type', () async {
      // The user's own group with different names: components map onto the
      // children by their metric type, not by name
      final parent = MeasurementCategory(
        id: 'bp',
        name: 'BP',
        unit: 'mmHg',
        metricType: MetricType.bloodPressure,
      );
      final upper = MeasurementCategory(
        id: 'upper',
        name: 'Upper',
        unit: 'mmHg',
        metricType: MetricType.bloodPressureSystolic,
        parentId: 'bp',
      );
      final lower = MeasurementCategory(
        id: 'lower',
        name: 'Lower',
        unit: 'mmHg',
        metricType: MetricType.bloodPressureDiastolic,
        parentId: 'bp',
        order: 1,
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [parent, upper, lower]);
      stubReadings([
        HealthReading(
          type: HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
          value: 120,
          date: DateTime(2026, 1, 3),
          externalId: _idBp1,
        ),
        HealthReading(
          type: HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
          value: 80,
          date: DateTime(2026, 1, 3),
          externalId: _idBp1,
        ),
      ]);

      final count = await runImport();
      expect(count, 2);
      verifyNever(measurements.addLocalDriftCategory(any));
      verifyNever(measurements.addLocalDriftCategoryGroup(any));

      final entries = verify(
        measurements.addLocalDrift(captureAny),
      ).captured.cast<MeasurementEntry>();
      expect(entries.firstWhere((e) => e.value == 120).categoryId, 'upper');
      expect(entries.firstWhere((e) => e.value == 80).categoryId, 'lower');
    });

    test('creates a group with its children in one transactional write', () async {
      // A throw between single inserts would leave the group without the
      // children its readings live in
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
          value: 120,
          date: DateTime(2026, 1, 3),
          externalId: _idBp1,
        ),
      ]);

      await runImport();

      final written =
          verify(
                measurements.addLocalDriftCategoryGroup(captureAny),
              ).captured.single
              as List<MeasurementCategory>;
      verifyNever(measurements.addLocalDriftCategory(any));
      final parent = written.firstWhere((c) => c.metricType == MetricType.bloodPressure);
      expect(parent.parentId, isNull);
      expect(written.where((c) => c.parentId == parent.id), hasLength(2));
    });

    test('creates the missing children of an existing group in one write', () async {
      // The state a crash between the old single inserts could leave behind
      final parent = MeasurementCategory(
        id: 'bp',
        name: 'Blood pressure',
        unit: 'mmHg',
        metricType: MetricType.bloodPressure,
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [parent]);
      stubReadings([
        HealthReading(
          type: HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
          value: 120,
          date: DateTime(2026, 1, 3),
          externalId: _idBp1,
        ),
      ]);

      await runImport();

      final written =
          verify(
                measurements.addLocalDriftCategoryGroup(captureAny),
              ).captured.single
              as List<MeasurementCategory>;
      verifyNever(measurements.addLocalDriftCategory(any));
      // Only the children; the parent already exists
      expect(written.map((c) => c.parentId), everyElement('bp'));
      expect(written, hasLength(2));
    });

    test(
      'a category with the canonical name is not adopted, only the metric type counts',
      () async {
        // Matching by name made the target depend on the UI language, so a
        // hand-kept category is only used once it carries the metric type
        final handMade = MeasurementCategory(id: 'own', name: 'Body fat', unit: '%');
        when(measurements.getCategoriesOnce()).thenAnswer((_) async => [handMade]);
        stubReadings([
          HealthReading(
            type: HealthDataType.BODY_FAT_PERCENTAGE,
            value: 0.2,
            date: DateTime(2026, 1, 1),
            externalId: _idBf1,
          ),
        ]);

        await runImport();

        final created = verify(
          measurements.addLocalDriftCategory(captureAny),
        ).captured.cast<MeasurementCategory>();
        expect(created.single.metricType, MetricType.bodyFat);
        expect(created.single.id, deterministicCategoryId('2', MetricType.bodyFat));

        final entries = verify(
          measurements.addLocalDrift(captureAny),
        ).captured.cast<MeasurementEntry>();
        expect(entries.single.categoryId, created.single.id);
      },
    );

    test('skips blood pressure when the matching category holds entries', () async {
      await seedWatermarks('2020-01-01T00:00:00.000');
      // A plain leaf category of the blood pressure type: attaching children
      // would make its entries invalid (measurements only on leaves), so the
      // import must not touch it
      final leaf = MeasurementCategory(
        id: 'bp',
        name: 'Blood pressure',
        unit: 'mmHg',
        metricType: MetricType.bloodPressure,
      );
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => [leaf]);
      when(measurements.hasEntries('bp')).thenAnswer((_) async => true);
      stubReadings([
        HealthReading(
          type: HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
          value: 120,
          date: DateTime(2026, 1, 3),
          externalId: _idBp1,
        ),
      ]);

      final count = await runImport();

      // Nothing is written and the watermark holds, so the readings are
      // retried once the conflict is resolved
      expect(count, 0);
      verifyNever(measurements.addLocalDriftCategory(any));
      verifyNever(measurements.addLocalDriftCategoryGroup(any));
      verifyNever(measurements.addLocalDrift(any));
      expect(await watermarkOf(MetricType.bloodPressure), '2020-01-01T00:00:00.000');
    });

    test('duration records keep their interval end as date_to', () async {
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.HEIGHT,
          value: 180,
          date: DateTime.utc(2026, 1, 1, 8),
          dateTo: DateTime.utc(2026, 1, 1, 9),
          externalId: _idHInterval,
        ),
      ]);

      await runImport();

      final entry =
          verify(measurements.addLocalDrift(captureAny)).captured.single as MeasurementEntry;
      expect(entry.extraData?['date_to'], '2026-01-01T09:00:00.000Z');
    });

    test('skips weight while the official category has not been synced', () async {
      await seedWatermarks('2020-01-01T00:00:00.000');
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.WEIGHT,
          value: 80.5,
          date: DateTime(2026, 1, 1),
          externalId: _idW1,
        ),
      ]);

      final count = await runImport();

      // Never creates the official category; the reading stays unimported (no
      // watermark advance) and is retried on the next sync
      expect(count, 0);
      verifyNever(measurements.addLocalDriftCategory(any));
      verifyNever(measurements.addLocalDrift(any));
      expect(await watermarkOf(MetricType.bodyWeight), '2020-01-01T00:00:00.000');
    });

    test('a skipped metric holds its watermark while the others move on', () async {
      await seedWatermarks('2020-01-01T00:00:00.000');
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => <MeasurementCategory>[]);
      stubReadings([
        HealthReading(
          type: HealthDataType.WEIGHT,
          value: 80.5,
          date: DateTime(2026, 1, 1),
          externalId: _idW1,
        ),
        HealthReading(
          type: HealthDataType.HEIGHT,
          value: 1.8,
          date: DateTime(2026, 1, 2),
          externalId: _idH1,
        ),
      ]);

      final count = await runImport();

      // Weight must not advance past readings it could not import: they would
      // leave the overlap window before the official category ever syncs and
      // be lost for good. Height has no such problem and is not held back
      expect(count, 1);
      expect(await watermarkOf(MetricType.bodyWeight), '2020-01-01T00:00:00.000');
      expect(await watermarkOf(MetricType.height), DateTime(2026, 1, 2).toIso8601String());
    });

    test('a metric that found nothing still advances its own watermark', () async {
      // Otherwise a metric the platform has no data for would read the full
      // history on every single run
      await seedWatermarks('2026-06-01T12:00:00.000');
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();

      expect(await watermarkOf(MetricType.height), isNotNull);
      expect(await watermarkOf(MetricType.height), isNot('2026-06-01T12:00:00.000'));
    });

    test('each metric reads from its own watermark', () async {
      // What the per-metric watermarks are for: a first import that died after
      // height resumes at 2020 for the rest and at the watermark for height
      await PreferenceHelper.instance.setHealthSyncWatermarks({
        MetricType.height.name: '2026-06-01T12:00:00.000',
      });
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();

      final starts = capturedReadStarts();
      expect(starts[HealthDataType.HEIGHT], DateTime(2026, 5, 2, 12));
      expect(starts[HealthDataType.BODY_FAT_PERCENTAGE], DateTime(2020));
    });

    test('reads with an overlap window before the stored watermark', () async {
      await seedWatermarks('2026-06-01T12:00:00.000');
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();

      // 30 days before the watermark, so late-arriving backdated records
      // (e.g. a scale syncing days after the measurement) are still picked up
      expect(capturedReadStart(), DateTime(2026, 5, 2, 12));
    });

    test('a metric the platform has nothing for stops forcing the full history', () async {
      // No reading means no category, and a metric without one is what asks
      // for the full window: it would do so on every sync, for every metric
      await seedWatermarks('2026-06-01T12:00:00.000');
      when(measurements.getCategoriesOnce()).thenAnswer(
        (_) async =>
            categoriesForEveryMetric().where((c) => c.metricType != MetricType.bodyFat).toList(),
      );
      stubReadings([]);

      await runImport();
      expect(capturedReadStart(HealthDataType.BODY_FAT_PERCENTAGE), DateTime(2020));

      // The metric it happened to is the only one dragged back
      await runImport();
      expect(
        capturedReadStart(HealthDataType.BODY_FAT_PERCENTAGE),
        isNot(DateTime(2020)),
      );
    });

    test('a deleted category is read again even after an empty run', () async {
      // Only a metric without a category is remembered as empty, so deleting
      // the category of one that has data still gets its history back
      await seedWatermarks('2026-06-01T12:00:00.000');
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();
      expect(capturedReadStart(HealthDataType.BODY_FAT_PERCENTAGE), DateTime(2026, 5, 2, 12));

      when(measurements.getCategoriesOnce()).thenAnswer(
        (_) async =>
            categoriesForEveryMetric().where((c) => c.metricType != MetricType.bodyFat).toList(),
      );

      await runImport();
      expect(capturedReadStart(HealthDataType.BODY_FAT_PERCENTAGE), DateTime(2020));
    });

    test('an aggregating metric reads from the start of its own day', () async {
      // The overlap start is a time of day, and a daily aggregate is
      // recomputed from what the window returns: cutting into the day would
      // overwrite that day's stored value with the part that was read
      await seedWatermarks('2026-06-01T12:00:00.000');
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => categoriesForEveryMetric());
      stubReadings([]);

      await runImport();

      final starts = capturedReadStarts();
      // A sample metric has no aggregate to protect and reads from the
      // watermark minus the overlap
      expect(starts[HealthDataType.WEIGHT], DateTime(2026, 5, 2, 12));
      // Heart rate is stored as one aggregate per calendar day
      expect(starts[HealthDataType.HEART_RATE], DateTime(2026, 5, 2));
      // The sleep day of 2 May began at 18:00 on 1 May
      expect(starts[HealthDataType.SLEEP_ASLEEP], DateTime(2026, 5, 1, 18));
    });

    test('reads the full history when a category was deleted', () async {
      // Deleting a category takes its entries with it, and the watermark says
      // nothing about a metric that has no history left: reading from it would
      // import only what happened since and leave the rest missing
      await seedWatermarks('2026-06-01T12:00:00.000');
      final remaining = categoriesForEveryMetric()
          .where((c) => c.metricType != MetricType.bodyFat)
          .toList();
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => remaining);
      stubReadings([]);

      await runImport();

      final starts = capturedReadStarts();
      expect(starts[HealthDataType.BODY_FAT_PERCENTAGE], DateTime(2020));
      // The metric that lost its category is the only one sent back
      expect(starts[HealthDataType.WEIGHT], DateTime(2026, 5, 2, 12));
    });

    test('reads the full history when one component of a group was deleted', () async {
      // The readings live in the components, so a group that lost one of them
      // has the same hole as a metric without any category
      await seedWatermarks('2026-06-01T12:00:00.000');
      final remaining = categoriesForEveryMetric()
          .where((c) => c.metricType != MetricType.bloodPressureDiastolic)
          .toList();
      when(measurements.getCategoriesOnce()).thenAnswer((_) async => remaining);
      stubReadings([]);

      await runImport();

      expect(
        capturedReadStart(HealthDataType.BLOOD_PRESSURE_SYSTOLIC),
        DateTime(2020),
      );
    });

    test('the progress totals the windows the metrics are read in', () async {
      stubReadings([]);
      final reports = <HealthSyncProgress>[];

      await createImporter(onProgress: reports.add).run();

      // Known before the first read, so the settings show a share of the
      // whole run rather than a spinner
      expect(reports.first.windowsDone, 0);
      expect(reports.first.windowsTotal, capturedWindowCount());
      expect(reports.last.windowsDone, reports.last.windowsTotal);
    });

    test('counts the windows a metric reports while it reads', () async {
      when(
        health.read(
          types: anyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: anyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      ).thenAnswer((invocation) async {
        final onWindow = invocation.namedArguments[#onWindow] as void Function();
        onWindow();
        onWindow();
      });
      final reports = <HealthSyncProgress>[];

      await createImporter(onProgress: reports.add).run();

      expect(reports.take(3).map((r) => r.windowsDone), [0, 1, 2]);
    });

    test('a metric that gave up still hands over its share of the progress', () async {
      // Nothing else counts the windows it did not read, and a bar that stops
      // at 40% is worse than no bar at all
      when(
        health.read(
          types: anyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: anyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      ).thenThrow(Exception('boom'));
      final reports = <HealthSyncProgress>[];

      await createImporter(onProgress: reports.add).run();

      expect(reports.last.windowsTotal, greaterThan(0));
      expect(reports.last.windowsDone, reports.last.windowsTotal);
    });

    test('a finished metric persists its watermark before the next one runs', () async {
      // A first sync reads years of history for a dozen metrics; an app the
      // user closes meanwhile must not start over from the beginning
      Map<String, String>? watermarksDuringSteps;
      when(
        health.read(
          types: anyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: anyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      ).thenAnswer((invocation) async {
        final types = invocation.namedArguments[#types] as List<HealthDataType>;
        // Steps is read long after height, see healthMetrics
        if (types.contains(HealthDataType.STEPS)) {
          watermarksDuringSteps = await PreferenceHelper.instance.getHealthSyncWatermarks();
        }
        if (!types.contains(HealthDataType.HEIGHT)) {
          return;
        }
        final onBatch =
            invocation.namedArguments[#onBatch]
                as Future<void> Function(List<HealthReading>, DateTime);
        await onBatch([
          HealthReading(
            type: HealthDataType.HEIGHT,
            value: 1.8,
            date: DateTime(2026, 1, 2),
            externalId: _idH1,
          ),
        ], invocation.namedArguments[#end] as DateTime);
      });

      await runImport();

      expect(watermarksDuringSteps, contains(MetricType.height.name));
    });

    test('each metric is read with the window its density affords', () async {
      // A month of heart rate does not fit into the Android app heap, a month
      // of scale readings is nothing, so the window comes from the metric
      stubReadings([]);

      await runImport();

      final calls = verify(
        health.read(
          types: captureAnyNamed('types'),
          start: anyNamed('start'),
          end: anyNamed('end'),
          window: captureAnyNamed('window'),
          onBatch: anyNamed('onBatch'),
          onWindow: anyNamed('onWindow'),
        ),
      ).captured;
      final windowByType = <HealthDataType, Duration>{
        for (var i = 0; i < calls.length; i += 2)
          for (final type in calls[i] as List<HealthDataType>) type: calls[i + 1] as Duration,
      };

      expect(windowByType[HealthDataType.HEART_RATE], highVolumeReadWindow);
      expect(windowByType[HealthDataType.BODY_FAT_PERCENTAGE], defaultReadWindow);
    });
  });

  group('dailyAggregateExternalId', () {
    test('is a UUID', () {
      // The server stores external_id as a UUIDField and rejects anything
      // else permanently, so a readable day key would silently lose every
      // aggregate on push
      expect(
        dailyAggregateExternalId(_catHrId, DateTime(2026, 1, 1)),
        matches(RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')),
      );
    });

    test('derives the id from the plain calendar day', () {
      // Pinned rather than recomputed: the ids of everything already imported
      // depend on this exact input, so a reformatted day (localized digits,
      // a time component) would re-import every aggregate as a new entry
      expect(
        dailyAggregateExternalId(_catHrId, DateTime(2026, 1, 1)),
        ps.uuid.v5(_catHrId, '2026-01-01'),
      );
    });

    test('is stable per category and day, and differs across both', () {
      final id = dailyAggregateExternalId(_catHrId, DateTime(2026, 1, 1));
      expect(dailyAggregateExternalId(_catHrId, DateTime(2026, 1, 1)), id);
      expect(dailyAggregateExternalId(_catHrId, DateTime(2026, 1, 2)), isNot(id));
      expect(dailyAggregateExternalId(_catSleepId, DateTime(2026, 1, 1)), isNot(id));
    });
  });
}

/// The id of the sleep category with [metricType] among the ones the sync
/// created. Sleep is a group, so a run creates the group plus one child per
/// stage in one write; consumes the recorded calls, so call it once per test.
String _sleepCategoryId(MockMeasurementRepository measurements, MetricType metricType) =>
    verify(
          measurements.addLocalDriftCategoryGroup(captureAny),
        ).captured
        .cast<List<MeasurementCategory>>()
        .flattened
        .firstWhere((c) => c.metricType == metricType)
        .id!;
