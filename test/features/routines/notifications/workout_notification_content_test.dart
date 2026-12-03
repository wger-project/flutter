/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c)  2026 wger Team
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
import 'package:wger/core/consts.dart';
import 'package:wger/features/exercises/models/image.dart';
import 'package:wger/features/routines/models/day_data.dart';
import 'package:wger/features/routines/models/log.dart';
import 'package:wger/features/routines/models/page_progress.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/notifications/workout_notification_content.dart';
import 'package:wger/features/routines/providers/gym_state.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

import '../../../../test_data/routines.dart';

/// The test routine with a third slot on the first gym day, repeating its
/// first slot under a slot entry of its own
Routine withThirdSlot(Routine routine) {
  final firstDay = routine.dayDataGym.first;
  final firstSlot = firstDay.slots.first;
  return routine.copyWith(
    dayDataGym: [
      DayData(
        iteration: firstDay.iteration,
        date: firstDay.date,
        day: firstDay.day,
        slots: [
          ...firstDay.slots,
          makeSlotData(
            comment: firstSlot.comment,
            setConfigs: [
              for (final config in firstSlot.setConfigs) config.copyWith(slotEntryId: 4),
            ],
          ),
        ],
      ),
      ...routine.dayDataGym.skip(1),
    ],
  );
}

void main() {
  final now = DateTime.utc(2025, 3, 29, 14, 33);
  final i18n = lookupAppLocalizations(const Locale('en'));
  late GymStateNotifier notifier;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final container = ProviderContainer.test();
    notifier = container.read(gymStateProvider.notifier);
    final routine = getTestRoutine();
    notifier.initData(routine, routine.days.first.id!, 1);
  });

  // Fixture: start, then bench press (overview, 3x log/timer, 120 s rest),
  // then side raises (overview, 3x log/timer, no rest time), session, summary
  List<SlotPageEntry> slotPages() => notifier.state.pages.expand((p) => p.slotPages).toList();
  List<SlotPageEntry> logs() => slotPages().where((p) => p.type == SlotPageType.log).toList();
  List<SlotPageEntry> timers() => slotPages().where((p) => p.type == SlotPageType.timer).toList();

  WorkoutNotificationTarget build({
    bool withControls = true,
    List<Log> recentLogs = const [],
    Uri? Function(String? path)? mediaUrl,
  }) => buildWorkoutNotification(
    notifier.state,
    now: now,
    i18n: i18n,
    languageCode: 'en',
    withControls: withControls,
    recentLogs: recentLogs,
    mediaUrl: mediaUrl,
  );

  /// The state keeps a rest by its start, the end of a countdown follows from
  /// the rest length of [page]
  void onPage(SlotPageEntry page, {DateTime? restStartedAt, DateTime? restEndsAt}) {
    final startedAt = restEndsAt == null
        ? restStartedAt
        : restEndsAt.subtract(notifier.state.restDurationFor(page)!);
    notifier.state = notifier.state.copyWith(
      currentPage: page.pageIndex,
      progress: {
        ...notifier.state.progress,
        if (startedAt != null) page.key: PageProgress(timerStartedAt: startedAt),
      },
    );
  }

  test('Nothing without an initialized gym state', () {
    notifier.clear();

    expect(build(), WorkoutNotificationTarget.none);
  });

  group('Rest', () {
    for (final overviews in [false, true]) {
      test('next notification skips completed slots (overviews=$overviews)', () {
        final routine = withThirdSlot(getTestRoutine());
        notifier.state = notifier.state.copyWith(routine: routine, showExercisePages: overviews);
        notifier.calculatePages();
        final slots = notifier.state.pages.where((p) => p.type == PageType.set).toList();
        for (final slot in slots.take(2)) {
          for (final log in slot.slotPages.where((p) => p.type == SlotPageType.log)) {
            notifier.markSlotPageAsDone(log.key, isDone: true);
          }
        }
        final rest = slots.first.slotPages.last;
        final nextLog = slots.last.slotPages.firstWhere((p) => p.type == SlotPageType.log);
        onPage(rest, restEndsAt: now.add(const Duration(seconds: 60)));

        final target = build();

        expect(target.controls!.body, 'Next: Bench press 3x100kg');
        expect(target.alarm!.canLogSet, !overviews);
        expect(target.alarm!.payload.logSlotKey, overviews ? null : nextLog.key);
        expect(
          target.alarm!.body,
          overviews ? 'Next: Bench press 3x100kg' : 'Set 1 of 3 · 3x100kg',
        );

        onPage(rest, restEndsAt: now.subtract(const Duration(seconds: 1)));
        final ended = build().controls!;
        expect(ended.canLogSet, !overviews);
        expect(ended.payload.logSlotKey, overviews ? null : nextLog.key);
      });
    }

    test('does not announce a completed slot when only the session remains', () {
      final slots = notifier.state.pages.where((p) => p.type == PageType.set).toList();
      for (final log in slots.last.slotPages.where((p) => p.type == SlotPageType.log)) {
        notifier.markSlotPageAsDone(log.key, isDone: true);
      }
      onPage(slots.first.slotPages.last, restEndsAt: now.add(const Duration(seconds: 60)));

      final target = build();

      expect(target.controls!.body, isEmpty);
      expect(target.alarm!.body, isEmpty);
      expect(target.alarm!.canLogSet, isFalse);
      expect(target.alarm!.payload.logSlotKey, isNull);
    });

    test('A running countdown gets an alarm at its end and counting down controls', () {
      final endsAt = now.add(const Duration(seconds: 90));
      final timer = timers().first;
      onPage(timer, restStartedAt: now, restEndsAt: endsAt);

      final target = build();

      // The alarm already shows the set, like the page after the rest
      expect(target.alarm!.at, endsAt);
      expect(target.alarm!.title, 'Bench press');
      expect(target.alarm!.subtitle, 'Rest is over');
      expect(target.alarm!.body, 'Set 2 of 3 · 3x100kg');
      expect(target.alarm!.canLogSet, isTrue);
      expect(target.alarm!.payload.logSlotKey, logs()[1].key);
      expect(target.controls!.title, 'Pause');
      expect(target.controls!.body, 'Next: Bench press 3x100kg');
      expect(target.controls!.chronometerAt, endsAt);
      expect(target.controls!.chronometerCountsDown, isTrue);
      expect(target.controls!.canSkipRest, isTrue);
      expect(target.controls!.payload.restSlotKey, timer.key);
    });

    test('With the alert off the controls still switch at the rest end, silently', () {
      notifier.state = notifier.state.copyWith(alertOnCountdownEnd: false);
      final endsAt = now.add(const Duration(seconds: 90));
      onPage(timers().first, restStartedAt: now, restEndsAt: endsAt);

      final target = build();
      expect(target.alarm!.silent, isTrue);
      expect(target.alarm!.at, endsAt);
      expect(target.alarm!.body, 'Set 2 of 3 · 3x100kg');
      expect(target.controls, isNotNull);

      // Without controls there is nothing to switch
      expect(build(withControls: false), WorkoutNotificationTarget.none);
    });

    test('With the alert on the alarm is not silent', () {
      onPage(timers().first, restStartedAt: now, restEndsAt: now.add(const Duration(seconds: 90)));

      expect(build().alarm!.silent, isFalse);
    });

    test('A rest that is already over has no alarm and no chronometer', () {
      onPage(
        timers().first,
        restStartedAt: now.subtract(const Duration(seconds: 150)),
        restEndsAt: now.subtract(const Duration(seconds: 30)),
      );

      final target = build();

      expect(target.alarm, isNull);
      expect(target.controls!.title, 'Bench press');
      expect(target.controls!.subtitle, 'Rest is over');
      expect(target.controls!.body, 'Set 2 of 3 · 3x100kg');
      expect(target.controls!.chronometerAt, isNull);
      expect(target.controls!.canLogSet, isTrue);
      expect(target.controls!.canSkipRest, isFalse);
    });

    test('A rest that counts up shows the time since its start', () {
      final startedAt = now.subtract(const Duration(seconds: 20));
      onPage(timers().last, restStartedAt: startedAt);

      final target = build();

      expect(target.alarm, isNull);
      expect(target.controls!.title, 'Pause');
      expect(target.controls!.chronometerAt, startedAt);
      expect(target.controls!.chronometerCountsDown, isFalse);
    });

    test('The last rest of an exercise names the next one but cannot log it', () {
      // The overview page of the next exercise comes in between
      onPage(timers()[2], restStartedAt: now, restEndsAt: now.add(const Duration(seconds: 90)));

      final target = build();

      expect(target.alarm!.title, 'Rest is over');
      expect(target.alarm!.body, 'Next: Side raises 12x10kg');
      expect(target.alarm!.canLogSet, isFalse);
      expect(target.controls!.canLogSet, isFalse);
    });

    test('A next set without planned values cannot be logged', () {
      logs()[1].setConfigData!
        ..repetitions = null
        ..weight = null;
      onPage(timers().first, restStartedAt: now, restEndsAt: now.add(const Duration(seconds: 90)));

      expect(build().alarm!.canLogSet, isFalse);
    });

    test('Without controls only the alarm remains', () {
      onPage(timers().first, restStartedAt: now, restEndsAt: now.add(const Duration(seconds: 90)));

      final target = build(withControls: false);

      expect(target.alarm, isNotNull);
      expect(target.controls, isNull);
    });
  });

  group('Other pages', () {
    test('A set page shows the exercise and the set number', () {
      onPage(logs()[1]);

      final controls = build().controls!;

      expect(controls.title, 'Bench press');
      expect(controls.body, 'Set 2 of 3 · 3x100kg');
      expect(controls.canLogSet, isTrue);
      expect(controls.canSkipRest, isFalse);
      expect(controls.payload.logSlotKey, logs()[1].key);
    });

    test('The short server text when there is one, without the rest time', () {
      logs()[1].setConfigData!.textReprShort = '3 × 100 kg';
      onPage(logs()[1]);
      expect(build().controls!.body, 'Set 2 of 3 · 3 × 100 kg');

      onPage(timers()[0], restStartedAt: now, restEndsAt: now.add(const Duration(minutes: 2)));
      expect(build().controls!.body, 'Next: Bench press 3 × 100 kg');
    });

    test('A logged set cannot be logged again', () {
      notifier.markSlotPageAsDone(logs()[1].key, isDone: true);
      onPage(logs()[1]);

      expect(build().controls!.canLogSet, isFalse);
    });

    test('Any other page shows the workout in progress', () {
      notifier.state = notifier.state.copyWith(currentPage: 0);

      final target = build();

      expect(target.alarm, isNull);
      expect(target.controls!.title, 'Workout in progress');
      expect(target.controls!.chronometerAt, notifier.state.workoutStart);
      expect(target.controls!.canLogSet, isFalse);
    });

    test('"+30 s" only for a countdown, also once it is over', () {
      final timer = timers().first;
      onPage(timer, restStartedAt: now, restEndsAt: now.add(const Duration(seconds: 90)));
      expect(build().controls!.canExtendRest, isTrue);
      expect(build().alarm!.canExtendRest, isTrue);

      onPage(timer, restStartedAt: now, restEndsAt: now.subtract(const Duration(seconds: 1)));
      expect(build().controls!.canExtendRest, isTrue);

      // The other exercise has no rest time and the countdown setting is off
      onPage(timers().last, restStartedAt: now);
      expect(build().controls!.canExtendRest, isFalse);

      onPage(logs()[1]);
      expect(build().controls!.canExtendRest, isFalse);
    });

    test('Without controls there is nothing outside a rest', () {
      onPage(logs()[1]);

      expect(build(withControls: false), WorkoutNotificationTarget.none);
    });
  });

  group('Quick logs', () {
    Log logOf({
      required num repetitions,
      num? weight,
      num? rir,
      int repetitionsUnitId = REP_UNIT_REPETITIONS_ID,
      int? exerciseId,
    }) {
      final planned = logs()[1].setConfigData!;
      final log = Log(
        exerciseId: exerciseId ?? planned.exerciseId,
        repetitions: repetitions,
        repetitionsUnitId: repetitionsUnitId,
        weight: weight,
        rir: rir,
      );
      log.weightUnit = testWeightUnit1;
      return log;
    }

    test('Newest first, one per label, without the planned values', () {
      final planned = logs()[1].setConfigData!;
      final recent = [
        logOf(repetitions: 9, weight: 60),
        logOf(repetitions: planned.repetitions!, weight: planned.weight),
        logOf(repetitions: 9, weight: 60),
        logOf(repetitions: 8, weight: 62.5, rir: 2),
        logOf(repetitions: 8, weight: 62.5, rir: 3),
        logOf(repetitions: 12),
        logOf(repetitions: 6, weight: 70),
      ];

      final choices = quickLogChoices(planned, recent);

      expect(choices.keys, ['9 × 60 kg', '8 × 62.5 kg', '12']);
      expect(choices['8 × 62.5 kg']!.repetitions, 8);
      expect(choices['8 × 62.5 kg']!.weight, 62.5);
      // The label shows no RiR, so the planned one is logged
      expect(choices['8 × 62.5 kg']!.rir, planned.rir);
      expect(choices['12']!.rir, planned.rir);
    });

    test('Skips other exercises and units the label cannot name', () {
      final planned = logs()[1].setConfigData!;

      final choices = quickLogChoices(planned, [
        logOf(repetitions: 9, weight: 60, exerciseId: planned.exerciseId + 1),
        logOf(repetitions: 30, repetitionsUnitId: testRepetitionUnit2.id),
      ]);

      expect(choices, isEmpty);
    });

    test('The rest end and the set page offer them with "log set", the rest not', () {
      final recent = [logOf(repetitions: 9, weight: 60)];
      final endsAt = now.add(const Duration(seconds: 90));
      onPage(timers().first, restStartedAt: now, restEndsAt: endsAt);

      var target = build(recentLogs: recent);
      expect(target.controls!.quickLogs, isEmpty);
      expect(target.controls!.canLogSet, isFalse);
      expect(target.alarm!.quickLogs, ['9 × 60 kg']);

      onPage(
        timers().first,
        restStartedAt: now,
        restEndsAt: now.subtract(const Duration(seconds: 1)),
      );
      expect(build(recentLogs: recent).controls!.quickLogs, ['9 × 60 kg']);

      onPage(logs()[1]);
      target = build(recentLogs: recent);
      expect(target.controls!.quickLogs, ['9 × 60 kg']);

      notifier.markSlotPageAsDone(logs()[1].key, isDone: true);
      expect(build(recentLogs: recent).controls!.quickLogs, isEmpty);
    });

    test("The notification shows the main image of the set's exercise", () {
      final config = logs()[1].setConfigData!;
      config.exercise = config.exercise.copyWith(
        images: [
          ExerciseImage(
            id: 1,
            uuid: 'image',
            exerciseId: config.exerciseId,
            image: '/media/bench.png',
            isMain: true,
            isAiGenerated: false,
            style: ExerciseImageStyle.photo,
            width: null,
            height: null,
            created: now,
            lastUpdate: now,
            licenseId: 1,
            licenseTitle: '',
            licenseObjectUrl: '',
            licenseAuthor: null,
            licenseAuthorUrl: '',
            licenseDerivativeSourceUrl: '',
          ),
        ],
      );
      Uri? mediaUrl(String? path) => path == null ? null : Uri.parse('https://wger.test$path');
      onPage(timers().first, restStartedAt: now, restEndsAt: now.add(const Duration(seconds: 90)));

      final target = build(mediaUrl: mediaUrl);

      expect(target.controls!.image, Uri.parse('https://wger.test/media/bench.png'));
      expect(target.alarm!.image, Uri.parse('https://wger.test/media/bench.png'));
    });
  });

  group('WorkoutNotificationPayload', () {
    test('Survives the round trip as a string', () {
      final payload = WorkoutNotificationPayload(
        routineId: 1,
        dayId: 2,
        iteration: 3,
        workoutStart: DateTime.utc(2025, 3, 29, 14, 33),
        logSlotKey: 'log',
        restSlotKey: 'rest',
      );

      expect(WorkoutNotificationPayload.decode(payload.encode()), payload);
    });

    test('Foreign or missing payloads decode to null', () {
      expect(WorkoutNotificationPayload.decode(null), isNull);
      expect(WorkoutNotificationPayload.decode('not json'), isNull);
      expect(WorkoutNotificationPayload.decode('{"other": 1}'), isNull);
    });
  });
}
