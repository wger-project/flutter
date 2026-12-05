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
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:wger/features/routines/notifications/workout_notification_content.dart';
import 'package:wger/features/routines/notifications/workout_notification_service.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  late List<MethodCall> calls;
  late bool exactAllowed;

  const labels = WorkoutNotificationLabels(
    logSet: 'Log set',
    skipRest: 'Skip rest',
    extendRest: '+30 s',
    controlsChannel: 'Workout',
    alarmChannel: 'Rest alarm',
    notLoggedTitle: 'Set not logged',
    notLoggedBody: 'Open gym mode',
  );
  final payload = WorkoutNotificationPayload(
    routineId: 1,
    dayId: 1,
    iteration: 1,
    workoutStart: DateTime.utc(2025, 3, 29, 14, 33),
  );

  setUpAll(tzdata.initializeTimeZones);

  group('actionHandled', () {
    const tasksChannel = MethodChannel('de.wger.flutter/notification_actions');
    late List<String> taskCalls;

    setUp(() {
      taskCalls = [];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(tasksChannel, (call) async {
        taskCalls.add(call.method);
        return null;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(tasksChannel, null),
      );
    });

    test('Ends the background task on iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      await LocalWorkoutNotificationService().actionHandled();

      expect(taskCalls, ['actionHandled']);
    });

    test('Does nothing on Android, which keeps no task', () async {
      await LocalWorkoutNotificationService().actionHandled();

      expect(taskCalls, isEmpty);
    });
  });

  setUp(() {
    // The Android side of the plugin, talking to a fake platform channel
    FlutterLocalNotificationsPlatform.instance = AndroidFlutterLocalNotificationsPlugin();
    calls = [];
    exactAllowed = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'canScheduleExactNotifications' => exactAllowed,
        'initialize' => true,
        _ => null,
      };
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  });

  Map<Object?, Object?> scheduled() =>
      (calls.singleWhere((c) => c.method == 'zonedSchedule').arguments as Map)['platformSpecifics']
          as Map;

  RestAlarm alarm({
    bool canLogSet = true,
    bool canExtendRest = false,
    List<String> quickLogs = const [],
    Uri? image,
  }) => RestAlarm(
    at: DateTime.now().add(const Duration(minutes: 2)),
    title: 'Rest is over',
    body: 'Next: Bench press',
    canLogSet: canLogSet,
    canExtendRest: canExtendRest,
    payload: payload,
    quickLogs: quickLogs,
    image: image,
  );

  Map<Object?, Object?> shown() =>
      (calls.singleWhere((c) => c.method == 'show').arguments as Map)['platformSpecifics'] as Map;

  test('Initializes with the monochrome status bar icon', () async {
    await LocalWorkoutNotificationService().initialize(labels);

    final init = calls.singleWhere((c) => c.method == 'initialize').arguments as Map;
    expect(init['defaultIcon'], 'ic_stat_wger');
  });

  test('The rest alarm is exact when allowed', () async {
    await LocalWorkoutNotificationService().scheduleRestAlarm(alarm(), labels);

    expect(scheduled()['scheduleMode'], AndroidScheduleMode.exactAllowWhileIdle.name);
  });

  test('Without the exact alarm permission it falls back to an inexact alarm', () async {
    exactAllowed = false;

    await LocalWorkoutNotificationService().scheduleRestAlarm(alarm(), labels);

    expect(scheduled()['scheduleMode'], AndroidScheduleMode.inexactAllowWhileIdle.name);
  });

  test('The alarm only offers "Log set" when the set can be logged', () async {
    final service = LocalWorkoutNotificationService();

    await service.scheduleRestAlarm(alarm(), labels);
    expect(
      (scheduled()['actions'] as List).map((a) => (a as Map)['id']),
      [WORKOUT_NOTIFICATION_ACTION_LOG_SET],
    );

    calls.clear();
    await service.scheduleRestAlarm(alarm(canLogSet: false), labels);
    expect(scheduled()['actions'], anyOf(isNull, isEmpty));
  });

  test('Rest actions in Android order: skip, +30 s, log', () async {
    await LocalWorkoutNotificationService().showControls(
      WorkoutControls(
        title: 'Pause',
        body: 'Next: Bench press',
        payload: payload,
        canSkipRest: true,
        canExtendRest: true,
        canLogSet: true,
      ),
      labels,
    );

    expect((shown()['actions'] as List).map((a) => (a as Map)['id']), [
      WORKOUT_NOTIFICATION_ACTION_SKIP_REST,
      WORKOUT_NOTIFICATION_ACTION_EXTEND_REST,
      WORKOUT_NOTIFICATION_ACTION_LOG_SET,
    ]);
  });

  test('A silent alarm stands in for the controls, without sound', () async {
    final service = LocalWorkoutNotificationService();

    await service.scheduleRestAlarm(alarm(), labels);
    expect(scheduled()['channelId'], 'rest_alarm');
    expect(scheduled()['playSound'], isTrue);

    calls.clear();
    await service.scheduleRestAlarm(
      RestAlarm(
        at: DateTime.now().add(const Duration(minutes: 2)),
        title: 'Bench press',
        body: 'Set 2 of 3 · 3x100kg',
        payload: payload,
        silent: true,
      ),
      labels,
    );
    expect(scheduled()['channelId'], 'workout_controls');
    expect(scheduled()['playSound'], isFalse);
    expect(scheduled()['enableVibration'], isFalse);
    expect(scheduled()['ongoing'], isTrue);
    expect(scheduled()['autoCancel'], isFalse);
  });

  test('The alarm says next to the app name that the rest is over', () async {
    await LocalWorkoutNotificationService().scheduleRestAlarm(
      RestAlarm(
        at: DateTime.now().add(const Duration(minutes: 2)),
        title: 'Bench press',
        body: 'Set 2 of 3 · 3x100kg',
        subtitle: 'Rest is over',
        payload: payload,
      ),
      labels,
    );

    expect(scheduled()['subText'], 'Rest is over');
  });

  group('Log set', () {
    List<Object?> inputsOfLogSet(Map<Object?, Object?> details) =>
        ((details['actions'] as List).cast<Map<Object?, Object?>>().singleWhere(
              (a) => a['id'] == WORKOUT_NOTIFICATION_ACTION_LOG_SET,
            )['inputs']
            as List?) ??
        const [];

    test('Offers the quick logs as choices, without free text', () async {
      await LocalWorkoutNotificationService().showControls(
        WorkoutControls(
          title: 'Pause',
          body: 'Next: Bench press',
          payload: payload,
          canLogSet: true,
          quickLogs: const ['9 × 60 kg', '8 × 62.5 kg'],
        ),
        labels,
      );

      final input = inputsOfLogSet(shown()).single! as Map;
      expect(input['choices'], ['9 × 60 kg', '8 × 62.5 kg']);
      expect(input['allowFreeFormInput'], isFalse);
    });

    test('Without quick logs the action takes no input', () async {
      await LocalWorkoutNotificationService().scheduleRestAlarm(alarm(), labels);

      expect(inputsOfLogSet(scheduled()), isEmpty);
    });

    test('The alarm offers the quick logs too', () async {
      await LocalWorkoutNotificationService().scheduleRestAlarm(
        alarm(quickLogs: ['9 × 60 kg']),
        labels,
      );

      expect((inputsOfLogSet(scheduled()).single! as Map)['choices'], ['9 × 60 kg']);
    });
  });

  group('Exercise image', () {
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final image = Uri.parse('https://wger.test/media/bench.png');
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('notification_image');
      addTearDown(() => temp.deleteSync(recursive: true));
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        pathProvider,
        (call) async => temp.path,
      );
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null),
      );
    });

    test('Shows the image the app has cached', () async {
      final file = File(p.join(temp.path, cacheImageFolderName, keyToMd5(image.toString())))
        ..createSync(recursive: true);

      await LocalWorkoutNotificationService().scheduleRestAlarm(alarm(image: image), labels);

      expect(scheduled()['largeIcon'], file.path);
    });

    test('Does not wait for an image that is not cached', () async {
      await LocalWorkoutNotificationService().scheduleRestAlarm(alarm(image: image), labels);

      expect(scheduled()['largeIcon'], isNull);
    });
  });

  group('iOS', () {
    setUp(() {
      FlutterLocalNotificationsPlatform.instance = IOSFlutterLocalNotificationsPlugin();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
    });

    test('The alarm offers "+30 s" next to "Log set", or alone', () async {
      final service = LocalWorkoutNotificationService();
      await service.initialize(labels);
      final categories = {
        for (final c in (calls.single.arguments as Map)['notificationCategories'] as List)
          (c as Map)['identifier']: [
            for (final a in c['actions'] as List) (a as Map)['identifier'],
          ],
      };

      Future<Object?> categoryOf(RestAlarm alarm) async {
        calls.clear();
        await service.scheduleRestAlarm(alarm, labels);
        return scheduled()['categoryIdentifier'];
      }

      expect(categories[await categoryOf(alarm(canExtendRest: true))], [
        WORKOUT_NOTIFICATION_ACTION_LOG_SET,
        WORKOUT_NOTIFICATION_ACTION_EXTEND_REST,
      ]);
      expect(categories[await categoryOf(alarm(canLogSet: false, canExtendRest: true))], [
        WORKOUT_NOTIFICATION_ACTION_EXTEND_REST,
      ]);
      expect(await categoryOf(alarm(canLogSet: false)), isNull);
    });
  });

  group('Background action', () {
    const response = NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotificationAction,
      actionId: WORKOUT_NOTIFICATION_ACTION_LOG_SET,
      payload: 'the payload',
      input: '8 × 100 kg',
    );

    test('Is forwarded to the running app', () async {
      final port = ReceivePort();
      IsolateNameServer.registerPortWithName(port.sendPort, WORKOUT_NOTIFICATION_PORT);
      addTearDown(() {
        IsolateNameServer.removePortNameMapping(WORKOUT_NOTIFICATION_PORT);
        port.close();
      });

      await workoutNotificationBackgroundHandler(response);

      expect(calls.where((c) => c.method == 'show'), isEmpty);
      expect(
        await port.first.timeout(const Duration(seconds: 1)),
        [WORKOUT_NOTIFICATION_ACTION_LOG_SET, 'the payload', '8 × 100 kg'],
      );
    });

    test('Without a running app, tells the user nothing was logged', () async {
      await workoutNotificationBackgroundHandler(response);

      final expected = WorkoutNotificationLabels.of(AppLocalizationsEn());
      final show = calls.singleWhere((c) => c.method == 'show').arguments as Map;
      expect(show['title'], expected.notLoggedTitle);
      expect(show['body'], expected.notLoggedBody);
      // Loud, unlike the silent controls
      expect((show['platformSpecifics'] as Map)['importance'], Importance.high.value);
    });
  });

  test('Removing the notifications waits for the initialization', () async {
    // A cancel before the plugin is initialized is lost on the platform side
    final initialized = Completer<bool>();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'initialize' ? initialized.future : null;
    });
    final service = LocalWorkoutNotificationService();
    unawaited(service.initialize(labels));

    final cancelled = service.cancelAll();
    await pumpEventQueue();
    expect(calls.map((c) => c.method), ['initialize']);

    initialized.complete(true);
    await cancelled;
    expect(calls.map((c) => c.method), ['initialize', 'cancel']);
  });

  test('Asks Android for the notification permission', () async {
    await LocalWorkoutNotificationService().requestPermissions(labels);

    expect(calls.map((c) => c.method), ['initialize', 'requestNotificationsPermission']);
  });

  test('Sends the user to the exact alarm setting', () async {
    await LocalWorkoutNotificationService().requestExactAlarms();

    expect(calls.map((c) => c.method), ['requestExactAlarmsPermission']);
  });

  group('workoutNotificationServiceProvider', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    WorkoutNotificationService serviceOn(TargetPlatform platform) {
      debugDefaultTargetPlatformOverride = platform;
      return ProviderContainer.test().read(workoutNotificationServiceProvider);
    }

    test('Shows real notifications on Android and iOS', () {
      expect(serviceOn(TargetPlatform.android), isA<LocalWorkoutNotificationService>());
      expect(serviceOn(TargetPlatform.iOS), isA<LocalWorkoutNotificationService>());
    });

    test('Does nothing on the desktop', () {
      expect(serviceOn(TargetPlatform.linux), isA<NoopWorkoutNotificationService>());
      expect(serviceOn(TargetPlatform.macOS), isA<NoopWorkoutNotificationService>());
    });
  });

  test('The exact alarm permission is checked again on return to the app', () async {
    // The user may grant it in the system settings and come back
    final container = ProviderContainer.test(
      overrides: [
        workoutNotificationServiceProvider.overrideWithValue(LocalWorkoutNotificationService()),
      ],
    );
    exactAllowed = false;
    container.listen(exactAlarmsAllowedProvider, (_, _) {});
    expect(await container.read(exactAlarmsAllowedProvider.future), isFalse);

    exactAllowed = true;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    // Riverpod runs the refresh in a timer
    await pumpEventQueue();

    expect(await container.read(exactAlarmsAllowedProvider.future), isTrue);
  });
}
