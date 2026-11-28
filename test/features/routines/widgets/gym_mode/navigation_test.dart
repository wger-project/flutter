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
import 'package:wger/features/routines/providers/gym_state.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';
import 'package:wger/features/routines/widgets/gym_mode/elapsed_time.dart';
import 'package:wger/features/routines/widgets/gym_mode/navigation.dart';

import '../../../../../test_data/routines.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    container = ProviderContainer(
      overrides: [
        gymStateProvider.overrideWith(() => GymStateNotifier()),
      ],
    );
  });

  tearDown(() {
    container.dispose();
  });

  Future<void> pumpFooter(WidgetTester tester) async {
    final controller = PageController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: NavigationFooter(controller),
          ),
        ),
      ),
    );
  }

  testWidgets('Shows the elapsed workout timer by default', (tester) async {
    await pumpFooter(tester);

    expect(find.byType(ElapsedWorkoutTimer), findsOneWidget);
  });

  testWidgets('Hides the elapsed workout timer when disabled', (tester) async {
    final notifier = container.read(gymStateProvider.notifier);
    notifier.state = GymModeState(showWorkoutDuration: false);

    await pumpFooter(tester);

    expect(find.byType(ElapsedWorkoutTimer), findsNothing);
  });

  testWidgets('continuing from rest skips a completed slot', (tester) async {
    final routine = getTestRoutine();
    routine.dayDataGym.first.slots.add(routine.dayDataGym.first.slots.first);
    final notifier = container.read(gymStateProvider.notifier);
    notifier.initData(routine, routine.days.first.id!, 1);
    final slots = notifier.state.pages.where((p) => p.type == PageType.set).toList();
    for (final log in slots[1].slotPages.where((p) => p.type == SlotPageType.log)) {
      notifier.markSlotPageAsDone(log.key, isDone: true);
    }
    final rest = slots.first.slotPages.last.pageIndex;
    notifier.setCurrentPage(rest);
    final controller = PageController(initialPage: rest);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                ref.listen(gymStateProvider.select((state) => state.currentPage), (_, page) {
                  controller.jumpToPage(page);
                });
                return PageView(
                  controller: controller,
                  onPageChanged: notifier.setCurrentPage,
                  children: [
                    for (var page = 0; page < notifier.state.totalPages; page++)
                      if (page == rest) NavigationFooter(controller) else const SizedBox.shrink(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(notifier.state.currentPage, slots.last.pageIndex);
    expect(controller.page, slots.last.pageIndex);
  });
}
