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

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:wger/core/error_dialogs.dart';
import 'package:wger/core/network/wger_base.dart';
import 'package:wger/features/exercises/models/video.dart';
import 'package:wger/features/exercises/widgets/videos.dart';

import '../../../helpers/pump_app.dart';

/// Plays nothing, records what the player was asked to do.
class _FakeVideoPlayer extends VideoPlayerPlatform {
  _FakeVideoPlayer({this.failWith});

  final PlatformException? failWith;
  final sources = <String?>[];
  final calls = <String>[];
  final speeds = <double>[];
  // The player is ready as soon as the controller listens
  late final StreamController<VideoEvent> _events = StreamController.broadcast(
    onListen: () => _events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        size: const Size(640, 360),
        duration: const Duration(seconds: 10),
      ),
    ),
  );

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    if (failWith != null) {
      throw failWith!;
    }
    sources.add(options.dataSource.uri);
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events.stream;

  @override
  Future<void> play(int playerId) async {
    calls.add('play');
    _events.add(VideoEvent(eventType: VideoEventType.isPlayingStateUpdate, isPlaying: true));
  }

  @override
  Future<void> pause(int playerId) async {
    calls.add('pause');
    _events.add(VideoEvent(eventType: VideoEventType.isPlayingStateUpdate, isPlaying: false));
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async => speeds.add(speed);

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox.expand();
}

void main() {
  final video = Video(
    id: 1,
    uuid: 'abc',
    exerciseId: 1,
    isMain: true,
    video: '/exercise-video/1/squat.mp4',
    size: 1000,
    duration: 10,
    width: 640,
    height: 360,
    codec: 'h264',
    codecLong: 'H.264',
    created: DateTime.utc(2024),
    lastUpdate: DateTime.utc(2024),
    licenseId: 1,
    licenseTitle: '',
    licenseObjectUrl: '',
    licenseAuthor: null,
    licenseAuthorUrl: '',
    licenseDerivativeSourceUrl: '',
  );

  late _FakeVideoPlayer player;

  void usePlayer(_FakeVideoPlayer fake) {
    final original = VideoPlayerPlatform.instance;
    player = fake;
    VideoPlayerPlatform.instance = fake;
    addTearDown(() => VideoPlayerPlatform.instance = original);
  }

  Future<void> pumpVideo(WidgetTester tester, {bool hasServer = true}) async {
    await pumpApp(
      tester,
      Scaffold(body: ExerciseVideoWidget(video: video)),
      overrides: [
        mediaUrlBuilderProvider.overrideWithValue(
          (path) => hasServer ? Uri.parse('https://wger.example/media$path') : null,
        ),
      ],
      locale: const Locale('en'),
      size: const Size(800, 600),
    );
  }

  testWidgets('loads the video from the media URL and shows it', (tester) async {
    usePlayer(_FakeVideoPlayer());
    await pumpVideo(tester);

    expect(player.sources, ['https://wger.example/media/exercise-video/1/squat.mp4']);
    expect(find.byType(VideoPlayer), findsOneWidget);
    expect(tester.widget<AspectRatio>(find.byType(AspectRatio)).aspectRatio, 640 / 360);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
  });

  testWidgets('tapping plays and pauses the video', (tester) async {
    usePlayer(_FakeVideoPlayer());
    await pumpVideo(tester);

    await tester.tap(find.byType(VideoPlayer), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(player.calls.last, 'play');
    expect(find.byIcon(Icons.play_arrow), findsNothing);

    await tester.tap(find.byType(VideoPlayer), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(player.calls.last, 'pause');
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
  });

  testWidgets('the playback speed is picked from the menu', (tester) async {
    usePlayer(_FakeVideoPlayer());
    await pumpVideo(tester);

    // The player only hands the speed on while playing
    await tester.tap(find.byType(VideoPlayer), warnIfMissed: false);
    await tester.pumpAndSettle();

    await tester.tap(find.text('1.0x'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0.5x').last);
    await tester.pumpAndSettle();

    expect(player.speeds.last, 0.5);
    expect(find.text('0.5x'), findsOneWidget);
  });

  testWidgets('without a server to load from it shows an error', (tester) async {
    usePlayer(_FakeVideoPlayer());
    await pumpVideo(tester, hasServer: false);

    expect(find.byType(FormHttpErrorsWidget), findsOneWidget);
    expect(player.sources, isEmpty);
  });

  testWidgets('a video the player cannot open shows an error', (tester) async {
    usePlayer(_FakeVideoPlayer(failWith: PlatformException(code: 'VideoError')));
    await pumpVideo(tester);

    expect(find.byType(FormHttpErrorsWidget), findsOneWidget);
    expect(find.byType(VideoPlayer), findsNothing);
  });
}
