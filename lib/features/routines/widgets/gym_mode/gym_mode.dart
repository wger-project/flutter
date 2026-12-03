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

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/build_safety.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/errors.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/widgets/error.dart';
import 'package:wger/core/widgets/progress_indicator.dart';
import 'package:wger/features/routines/notifications/workout_notification_content.dart';
import 'package:wger/features/routines/notifications/workout_notification_controller.dart';
import 'package:wger/features/routines/notifications/workout_notification_service.dart';
import 'package:wger/features/routines/providers/gym_state.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';
import 'package:wger/features/routines/screens/gym_mode.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

import 'exercise_overview.dart';
import 'log_page.dart';
import 'session_page.dart';
import 'start_page.dart';
import 'summary.dart';
import 'timer.dart';

class GymMode extends ConsumerStatefulWidget {
  final GymModeArguments _args;
  final _logger = Logger('GymMode');

  GymMode(this._args);

  @override
  ConsumerState<GymMode> createState() => _GymModeState();
}

class _GymModeState extends ConsumerState<GymMode> {
  late Future<int> _initData;
  bool _initialPageJumped = false;

  /// Whether the running scroll was started by a finger, the only page change
  /// the PageView reports back to the gym state
  bool _isUserDrag = false;

  /// The page the running finger scroll started on
  int? _dragStartPage;
  late final PageController _controller;
  late final GymModeVisibleNotifier _visibility;

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: 0);
    _visibility = ref.read(gymModeVisibleProvider.notifier);
    _initData = _loadGymState();
  }

  @override
  void dispose() {
    _controller.dispose();
    // Providers can't change while the tree is being finalized
    final visibility = _visibility;
    scheduleMicrotask(() => visibility.set(false));
    super.dispose();
  }

  Future<int> _loadGymState() async {
    widget._logger.fine('Loading gym state');
    // This runs from initState. Yield once so the body never executes
    // synchronously inside the widget life-cycle: the offline branch reaches
    // gym-state mutations with no await in between, and modifying a provider
    // during a life-cycle is not allowed.
    await yieldPastBuild();
    _visibility.set(true);

    if (widget._args.alreadyOpened) {
      final state = ref.read(gymStateProvider);
      if (state.isInitialized &&
          state.routine.id == widget._args.routineId &&
          state.dayId == widget._args.dayId &&
          state.iteration == widget._args.iteration) {
        _requestNotificationPermissions();
        return state.currentPage;
      }
    }

    final notifier = ref.read(routinesRiverpodProvider.notifier);
    final routineId = widget._args.routineId;

    final routine = await serverWithLocalFallback(
      isOnline: ref.read(networkStatusProvider),
      server: () => notifier.fetchAndSetRoutineFull(routineId),
      local: () {
        // Reaching the gym mode requires an already-downloaded routine, so
        // the local data is normally present.
        final cached = ref
            .read(routinesRiverpodProvider)
            .value
            ?.routines
            .firstWhereOrNull((r) => r.id == routineId);
        if (cached == null || !cached.isHydrated) {
          throw StateError('Routine $routineId is not available offline');
        }
        return cached;
      },
      logger: widget._logger,
      fallbackLog: 'Server unreachable, starting from the local routine',
    );

    final initialPage = await ref
        .read(gymStateProvider.notifier)
        .open(routine, widget._args.dayId, widget._args.iteration);
    _requestNotificationPermissions();

    return initialPage;
  }

  /// Asked here rather than at app start, and only if a notification is wanted
  void _requestNotificationPermissions() {
    final gymState = ref.read(gymStateProvider);
    final service = ref.read(workoutNotificationServiceProvider);
    final wanted =
        gymState.alertOnCountdownEnd ||
        (service.supportsControls && gymState.showWorkoutNotification);
    if (wanted && mounted) {
      unawaited(
        service.requestPermissions(WorkoutNotificationLabels.of(AppLocalizations.of(context))),
      );
    }
  }

  List<Widget> _getContent(GymModeState state) {
    final gymState = ref.watch(gymStateProvider);
    final List<Widget> out = [];

    // Workout overview
    out.add(StartPage(_controller));

    // Sets
    for (final page in state.pages) {
      for (final slotPage in page.slotPages) {
        if (slotPage.type == SlotPageType.exerciseOverview) {
          out.add(ExerciseOverview(_controller, slotPage.key));
        }

        if (slotPage.type == SlotPageType.log) {
          out.add(LogPage(_controller, slotPage.key));
        }

        if (slotPage.type == SlotPageType.timer) {
          final rest = gymState.restDurationFor(slotPage);
          out.add(
            rest != null
                ? TimerCountdownWidget(_controller, rest.inSeconds, slotPage.key)
                : TimerWidget(_controller, slotPage.key),
          );
        }
      }
    }

    // End
    out.add(SessionPage(_controller));
    out.add(WorkoutSummary(_controller));

    return out;
  }

  /// Shows [page] of the gym state. The state owns the current page, the
  /// PageView never writes it back except for a settled swipe, see build().
  /// Compares the exact position, so a page change during a running
  /// animation retargets it instead of being taken as already shown.
  void _followCurrentPage(int page) {
    final shown = _controller.hasClients ? _controller.page : null;
    if (shown == null || shown == page) {
      return;
    }

    final resumed = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (resumed && (page - shown).abs() <= 1) {
      _controller.animateToPage(
        page,
        duration: DEFAULT_ANIMATION_DURATION,
        curve: DEFAULT_ANIMATION_CURVE,
      );
    } else {
      _controller.jumpToPage(page);
    }
  }

  /// Reports a swipe that moved to another page. Any other scroll that came
  /// to rest leaves the gym state alone and the PageView goes back to its
  /// page: a swipe pulled back, or a touch that caught a running page
  /// animation, e.g. a second quick tap on the footer's next button.
  void _onScrollEnd() {
    final wasDrag = _isUserDrag;
    _isUserDrag = false;
    final landed = _controller.page?.round();
    if (wasDrag && landed != null && landed != _dragStartPage) {
      ref.read(gymStateProvider.notifier).swipedTo(landed);
      return;
    }

    // After the frame, the scroll that ended may still be replaced by
    // another one, e.g. a jump that interrupted an animation
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Gym mode may have been closed in the meantime
      if (!mounted || _isUserDrag) {
        return;
      }
      final gymState = ref.read(gymStateProvider);
      if (gymState.isInitialized) {
        _followCurrentPage(gymState.currentPage);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(gymStateProvider.select((s) => s.currentPage), (_, page) {
      // clear() also resets the page, but the summary has to stay visible
      if (ref.read(gymStateProvider).isInitialized) {
        _followCurrentPage(page);
      }
    });

    return FutureBuilder<int>(
      future: _initData,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const BoxedProgressIndicator();
        } else if (snapshot.hasError) {
          return Center(
            child: StreamErrorIndicator(snapshot.error!, stacktrace: snapshot.stackTrace),
          );
        } else if (snapshot.connectionState == ConnectionState.done) {
          final initialPage = snapshot.data!;

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!_initialPageJumped && _controller.hasClients) {
              _controller.jumpToPage(initialPage);
              // The PageView doesn't report page changes, so seed the page's
              // log draft and rest timer here
              ref.read(gymStateProvider.notifier).setCurrentPage(initialPage);
              setState(() => _initialPageJumped = true);
            }
          });

          final state = ref.watch(gymStateProvider);
          final children = [
            ..._getContent(state),
          ];

          // No onPageChanged: it fires halfway through a swipe and for every
          // page an animation passes. A swipe is reported once it came to
          // rest, everything else moves the gym state and the PageView follows.
          return NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.depth != 0) {
                return false;
              }
              if (notification is ScrollStartNotification) {
                _isUserDrag = notification.dragDetails != null;
                if (_isUserDrag) {
                  _dragStartPage = _controller.page?.round();
                }
              } else if (notification is ScrollEndNotification) {
                _onScrollEnd();
              }
              return false;
            },
            child: PageView(
              controller: _controller,
              children: children,
            ),
          );
        }

        return const Center(child: Text('Unexpected state'));
      },
    );
  }
}
