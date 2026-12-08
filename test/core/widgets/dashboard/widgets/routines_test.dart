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

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/form_screen.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/widgets/dashboard/widgets/routines.dart';
import 'package:wger/core/widgets/error.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';
import 'package:wger/features/routines/screens/gym_mode.dart';
import 'package:wger/features/routines/screens/routine_screen.dart';
import 'package:wger/l10n/generated/app_localizations.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';
import 'package:wger/l10n/localizations_delegates.dart';

import '../../../../../test_data/routines.dart';
import '../../../../features/routines/helpers/routine_form_test_overrides.dart';
import '../../../../helpers/pump_app.dart';

/// Feeds a fixed [RoutinesState] into the widget without touching the repo or
/// the reference-data streams the real notifier builds on.
class _StubRoutinesRiverpod extends RoutinesRiverpod {
  _StubRoutinesRiverpod(this._routines);

  final List<Routine> _routines;

  @override
  Stream<RoutinesState> build() => Stream.value(RoutinesState(routines: _routines));
}

class _FailingRoutinesRiverpod extends RoutinesRiverpod {
  @override
  Stream<RoutinesState> build() => Stream.error(StateError('database is gone'));
}

void main() {
  Widget renderWidget({
    required Routine routine,
    bool isOnline = true,
    Override? hydrationOverride,
  }) {
    final container = ProviderContainer.test(
      overrides: [
        networkStatusProvider.overrideWithValue(isOnline),
        routinesRiverpodProvider.overrideWith(() => _StubRoutinesRiverpod([routine])),
        ?hydrationOverride,
      ],
    );

    return testApp(
      const Scaffold(
        body: SingleChildScrollView(child: DashboardRoutineWidget()),
      ),
      container: container,
      locale: const Locale('en'),
    );
  }

  testWidgets('shows a spinner while the structure is hydrating', (tester) async {
    final routine = getTestRoutine().copyWith(isHydrated: false);

    await tester.pumpWidget(
      renderWidget(
        routine: routine,
        // Never completes, so the hydration stays in the loading state.
        hydrationOverride: routineHydrationProvider(
          routine.id!,
        ).overrideWith((ref) => Completer<void>().future),
      ),
    );
    // Let the stubbed routines stream emit and the widget settle into its data
    // state. No pumpAndSettle: the spinner animates forever.
    await tester.pump();
    await tester.pump();

    expect(find.text('3 day workout'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    // The detail toggle is replaced by the spinner while loading.
    expect(find.byIcon(Icons.info_outline), findsNothing);
  });

  testWidgets('shows the routine detail (no spinner) once hydrated', (tester) async {
    // getTestRoutine() is already hydrated, so the widget never watches the
    // hydration provider.
    await tester.pumpWidget(renderWidget(routine: getTestRoutine()));
    await tester.pumpAndSettle();

    expect(find.text('3 day workout'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);
  });

  testWidgets('locks the detail offline when the routine was never hydrated', (tester) async {
    final routine = getTestRoutine().copyWith(isHydrated: false);

    await tester.pumpWidget(renderWidget(routine: routine, isOnline: false));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // The "go to detail page" button is disabled while locked.
    final goToDetail = tester.widget<TextButton>(find.byType(TextButton));
    expect(goToDetail.onPressed, isNull);
  });

  group('navigation and states', () {
    final i18n = AppLocalizationsEn();

    /// The arguments the last pushed route was opened with.
    Object? pushedArguments;

    Future<void> pumpCard(WidgetTester tester, RoutinesRiverpod Function() notifier) async {
      pushedArguments = null;
      Widget capture(BuildContext context, String label) {
        pushedArguments = ModalRoute.of(context)!.settings.arguments;
        return Text(label);
      }

      await pumpApp(
        tester,
        const Scaffold(body: SingleChildScrollView(child: DashboardRoutineWidget())),
        overrides: [
          networkStatusProvider.overrideWithValue(true),
          routinesRiverpodProvider.overrideWith(notifier),
        ],
        routes: {
          RoutineScreen.routeName: (context) => capture(context, 'routine screen'),
          GymModeScreen.routeName: (context) => capture(context, 'gym mode screen'),
        },
        locale: const Locale('en'),
        size: const Size(800, 1200),
      );
    }

    testWidgets('the details show the exercises only after toggling', (tester) async {
      await pumpCard(tester, () => _StubRoutinesRiverpod([getTestRoutine()]));
      expect(find.text('4 sets 12x10kg'), findsNothing);

      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();

      expect(find.text('4 sets 12x10kg'), findsOneWidget);
      expect(find.byIcon(Icons.info), findsOneWidget);
    });

    testWidgets('marks the day that is today', (tester) async {
      // The second day of the test routine is on 2024-11-02
      await withClock(Clock.fixed(DateTime(2024, 11, 2, 9)), () async {
        await pumpCard(tester, () => _StubRoutinesRiverpod([getTestRoutine()]));

        final secondDay = find.ancestor(of: find.text('second day'), matching: find.byType(Row));
        expect(find.byIcon(Icons.today), findsOneWidget);
        expect(
          find.descendant(of: secondDay.first, matching: find.byIcon(Icons.today)),
          findsOneWidget,
        );
      });
    });

    testWidgets('the detail page opens for the shown routine', (tester) async {
      await pumpCard(tester, () => _StubRoutinesRiverpod([getTestRoutine()]));

      await tester.tap(find.text(i18n.goToDetailPage));
      await tester.pumpAndSettle();

      expect(find.text('routine screen'), findsOneWidget);
      expect(pushedArguments, 1);
    });

    testWidgets('gym mode starts on the day it was tapped on', (tester) async {
      await pumpCard(tester, () => _StubRoutinesRiverpod([getTestRoutine()]));

      // Second day row
      await tester.tap(find.byTooltip(i18n.gymMode).at(1));
      await tester.pumpAndSettle();

      expect(find.text('gym mode screen'), findsOneWidget);
      final args = pushedArguments! as GymModeArguments;
      expect((args.routineId, args.dayId, args.iteration), (1, 2, 1));
    });

    testWidgets('without a routine it offers to create one', (tester) async {
      await pumpCard(tester, () => _StubRoutinesRiverpod([]));

      expect(find.text(i18n.noRoutines), findsOneWidget);
      expect(find.text(i18n.goToDetailPage), findsNothing);
    });

    testWidgets('a failing stream keeps the card and says so', (tester) async {
      await pumpCard(tester, _FailingRoutinesRiverpod.new);

      expect(find.text(i18n.labelWorkoutPlan), findsOneWidget);
      expect(find.byType(StreamErrorIndicator), findsOneWidget);
    });
  });

  testWidgets('new routine form from the empty dashboard keeps Save reachable at a large font', (
    tester,
  ) async {
    // A small phone screen and a very large font setting.
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer.test(
      overrides: [
        networkStatusProvider.overrideWithValue(true),
        routinesRiverpodProvider.overrideWith(() => _StubRoutinesRiverpod([])),
        ...routineFormAmbientOverrides(),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2.5)),
            child: child!,
          ),
          routes: {FormScreen.routeName: (_) => const FormScreen()},
          home: const Scaffold(
            body: SingleChildScrollView(child: DashboardRoutineWidget()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Open the new routine form from the empty state.
    await tester.tap(find.byIcon(Icons.add_box));
    await tester.pumpAndSettle();

    // No layout overflow, and the Save button is on screen after scrolling down.
    expect(tester.takeException(), isNull);
    // Drag the form up to the end so the last widget (the Save button) is built.
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    final save = find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME));
    expect(save, findsOneWidget);
    final rect = tester.getRect(save);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(700));
  });
}
