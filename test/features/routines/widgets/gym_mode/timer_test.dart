/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 wger Team
 *
 * wger Workout Manager is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * wger Workout Manager is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/features/routines/models/day_data.dart';
import 'package:wger/features/routines/models/page_progress.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/providers/gym_state.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';
import 'package:wger/features/routines/widgets/gym_mode/timer.dart';

import '../../../../../test_data/routines.dart' as testdata;
import '../../../../helpers/pump_app.dart';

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
          testdata.makeSlotData(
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
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Timer up-next', () {
    late ProviderContainer container;

    // Page structure of the test routine (exercise + timer pages enabled):
    //   start(0)
    //   slot 1 (bench press): overview(1), log(2), timer(3), log(4), timer(5), log(6), timer(7)
    //   slot 2 (side raises): overview(8), log(9), timer(10), log(11), timer(12), log(13), timer(14)
    //   session(15), summary(16)
    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      container = ProviderContainer.test();
      final notifier = container.read(gymStateProvider.notifier);
      final routine = testdata.getTestRoutine();
      notifier.initData(routine, routine.days.first.id!, 1);
    });

    Future<void> pumpTimer(WidgetTester tester, int timerPageIndex, {bool countsUp = false}) async {
      final slotPage = container.read(gymStateProvider).getSlotEntryPageByIndex(timerPageIndex)!;
      expect(slotPage.type, SlotPageType.timer);

      // No pumpAndSettle: the widgets keep a periodic UI timer alive, which
      // would never settle.
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Builder(
              builder: (context) {
                final controller = PageController();
                return PageView(
                  controller: controller,
                  children: [
                    if (countsUp)
                      TimerWidget(controller, slotPage.key)
                    else
                      TimerCountdownWidget(controller, 90, slotPage.key),
                  ],
                );
              },
            ),
          ),
          container: container,
          locale: const Locale('en'),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows the next set of the same exercise for a rest between sets', (tester) async {
      await pumpTimer(tester, 3);

      expect(find.text('Up next'), findsOneWidget);
      expect(find.text('Bench press'), findsOneWidget);
      expect(find.text('3x100kg'), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
    });

    testWidgets('shows the next exercise after the final rest of an exercise', (tester) async {
      await pumpTimer(tester, 7);

      expect(find.text('Up next'), findsOneWidget);
      expect(find.text('Side raises'), findsOneWidget);
      expect(find.text('12x10kg'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
    });

    testWidgets('shows nothing after the last set of the day', (tester) async {
      await pumpTimer(tester, 14);

      expect(find.text('Up next'), findsNothing);
    });

    for (final countsUp in [false, true]) {
      testWidgets('up next skips a completed slot (countsUp=$countsUp)', (tester) async {
        final routine = withThirdSlot(testdata.getTestRoutine());
        final notifier = container.read(gymStateProvider.notifier);
        notifier.initData(routine, routine.days.first.id!, 1);
        notifier.calculatePages();
        final slots = notifier.state.pages.where((p) => p.type == PageType.set).toList();
        expect(slots, hasLength(3));
        for (final slot in slots.take(2)) {
          for (final log in slot.slotPages.where((p) => p.type == SlotPageType.log)) {
            notifier.markSlotPageAsDone(log.key, isDone: true);
          }
        }

        await pumpTimer(tester, slots.first.slotPages.last.pageIndex, countsUp: countsUp);

        expect(find.text('Up next'), findsOneWidget);
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.text('Side raises'), findsNothing);
        expect(find.text('1 / 3'), findsOneWidget);
      });
    }

    testWidgets('countdown continues when the page is disposed and re-created', (tester) async {
      final t0 = DateTime(2024, 5, 2, 12);

      await withClock(Clock.fixed(t0), () async {
        await pumpTimer(tester, 3);
        expect(find.text('1:30'), findsOneWidget);
      });

      // 30s later the countdown kept running (re-pumping forces a rebuild,
      // in the app the periodic UI timer does this every second)
      await withClock(Clock.fixed(t0.add(const Duration(seconds: 30))), () async {
        await pumpTimer(tester, 3);
        expect(find.text('1:00'), findsOneWidget);
      });

      // Leaving the page disposes the widget ...
      await withClock(Clock.fixed(t0.add(const Duration(seconds: 45))), () async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();

        // ... and coming back must not restart the countdown
        await pumpTimer(tester, 3);
        expect(find.text('0:45'), findsOneWidget);
      });
    });

    testWidgets('alerts once, but not again when returning to an expired countdown', (
      tester,
    ) async {
      final haptics = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final t0 = DateTime(2024, 5, 2, 12);

      await withClock(Clock.fixed(t0), () => pumpTimer(tester, 3));

      // The 90s countdown runs out while the page is shown
      await withClock(Clock.fixed(t0.add(const Duration(seconds: 95))), () => pumpTimer(tester, 3));
      expect(haptics, hasLength(1));

      // Leaving and coming back re-creates the widget
      await withClock(Clock.fixed(t0.add(const Duration(seconds: 120))), () async {
        await tester.pumpWidget(const SizedBox());
        await pumpTimer(tester, 3);
      });
      expect(haptics, hasLength(1));
    });

    testWidgets('alerts again when the rest is extended after its end', (tester) async {
      final haptics = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final t0 = DateTime(2024, 5, 2, 12);
      final key = container.read(gymStateProvider).getSlotEntryPageByIndex(3)!.key;

      await withClock(Clock.fixed(t0), () => pumpTimer(tester, 3));
      await withClock(Clock.fixed(t0.add(const Duration(seconds: 95))), () => pumpTimer(tester, 3));
      expect(haptics, hasLength(1));
      expect(haptics.single.arguments, isNull, reason: 'the full vibration, not a light impact');

      // Extending moves the start, so the countdown ends 30 s later
      final notifier = container.read(gymStateProvider.notifier);
      notifier.state = notifier.state.copyWith(
        progress: {key: PageProgress(timerStartedAt: t0.add(const Duration(seconds: 30)))},
      );
      await withClock(
        Clock.fixed(t0.add(const Duration(seconds: 100))),
        () => pumpTimer(tester, 3),
      );
      expect(find.text('0:20'), findsOneWidget);
      expect(haptics, hasLength(1));

      await withClock(
        Clock.fixed(t0.add(const Duration(seconds: 125))),
        () => pumpTimer(tester, 3),
      );
      expect(haptics, hasLength(2));
    });

    testWidgets('counts up from the start in the gym state', (tester) async {
      final t0 = DateTime(2024, 5, 2, 12);
      final key = container.read(gymStateProvider).getSlotEntryPageByIndex(3)!.key;
      final notifier = container.read(gymStateProvider.notifier);
      notifier.state = notifier.state.copyWith(
        progress: {key: PageProgress(timerStartedAt: t0.subtract(const Duration(seconds: 30)))},
      );

      await withClock(Clock.fixed(t0), () => pumpTimer(tester, 3, countsUp: true));

      expect(find.text('0:30'), findsOneWidget);
    });
  });
}
