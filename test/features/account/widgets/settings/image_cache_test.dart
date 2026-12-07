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

import 'dart:io';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/features/account/widgets/settings/image_cache.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  final i18n = AppLocalizationsEn();
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory temp;
  late Directory cache;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('image_cache_test');
    cache = Directory('${temp.path}/$cacheImageFolderName');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'getTemporaryDirectory' ? temp.path : null,
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      temp.deleteSync(recursive: true);
    });
  });

  void cacheFiles(List<int> sizes) {
    cache.createSync();
    for (final (i, size) in sizes.indexed) {
      File('${cache.path}/image$i').writeAsBytesSync(List.filled(size, 0));
    }
    // Counts as neither an image nor its bytes
    Directory('${cache.path}/sub').createSync();
  }

  /// Lets the real file system answer, which the fake async zone holds back
  Future<void> waitForDisk(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  Future<void> pumpTile(WidgetTester tester) async {
    await pumpApp(
      tester,
      const Scaffold(body: SettingsImageCache()),
      locale: const Locale('en'),
      settle: false,
    );
    await waitForDisk(tester);
  }

  for (final (sizes, shown) in [
    (<int>[500], '1 · 500 B'),
    (<int>[512, 1024], '2 · 1.5 KB'),
    (<int>[1536 * 1024], '1 · 1.5 MB'),
  ]) {
    testWidgets('a cache of $sizes bytes reads $shown', (tester) async {
      cacheFiles(sizes);
      await pumpTile(tester);

      expect(find.text(shown), findsOneWidget);
    });
  }

  testWidgets('without a cache there is nothing to count', (tester) async {
    await pumpTile(tester);

    expect(find.text('-/-'), findsOneWidget);
    // The same text shows while loading: the delete button only turns on
    // once the empty cache has been read
    final button = tester.widget<IconButton>(find.byKey(const ValueKey('cacheIconImages')));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('clearing deletes the files and says so', (tester) async {
    cacheFiles([512, 1024]);
    await pumpTile(tester);

    await tester.tap(find.byKey(const ValueKey('cacheIconImages')));
    await waitForDisk(tester);

    expect(cache.existsSync(), isFalse);
    expect(find.text('-/-'), findsOneWidget);
    expect(find.text(i18n.settingsCacheDeletedSnackbar), findsOneWidget);
  });
}
