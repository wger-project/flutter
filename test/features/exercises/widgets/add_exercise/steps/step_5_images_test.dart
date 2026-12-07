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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/features/account/models/account.dart';
import 'package:wger/features/account/providers/account_notifier.dart';
import 'package:wger/features/exercises/providers/add_exercise_notifier.dart';
import 'package:wger/features/exercises/providers/add_exercise_repository.dart';
import 'package:wger/features/exercises/widgets/add_exercise/image_details_form.dart';
import 'package:wger/features/exercises/widgets/add_exercise/preview_images.dart';
import 'package:wger/features/exercises/widgets/add_exercise/steps/step_5_images.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../../helpers/pump_app.dart';

/// Hands out [next] and records where it was asked to pick from.
class _FakeImagePicker extends ImagePickerPlatform {
  String? next;
  final sources = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    return next == null ? null : XFile(next!);
  }
}

class _StubAccount extends AccountNotifier {
  @override
  Future<Account?> build() async => const Account(
    username: 'alice',
    email: 'alice@example.com',
    emailVerified: true,
    isTrustworthy: true,
  );
}

void main() {
  final i18n = AppLocalizationsEn();

  late Directory dir;
  late _FakeImagePicker picker;
  late ProviderContainer container;

  setUpAll(() => dir = Directory.systemTemp.createTempSync('step5'));
  tearDownAll(() => dir.deleteSync(recursive: true));

  setUp(() {
    final original = ImagePickerPlatform.instance;
    picker = _FakeImagePicker();
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = original);
  });

  /// A file of [bytes] bytes, sparse so a large one costs no disk space.
  String file(String name, {int bytes = 1024}) {
    final f = File('${dir.path}/$name');
    f.openSync(mode: FileMode.write)
      ..truncateSync(bytes)
      ..closeSync();
    return f.path;
  }

  Future<void> pumpStep(WidgetTester tester) async {
    container = ProviderContainer.test(
      overrides: [
        accountProvider.overrideWith(_StubAccount.new),
        addExerciseRepositoryProvider.overrideWithValue(
          AddExerciseRepository(WgerBaseProvider(serverUrl: 'https://wger.example')),
        ),
      ],
    );
    // The step reads the account without waiting for it
    await container.read(accountProvider.future);
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(child: Step5Images(formkey: GlobalKey<FormState>())),
      ),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 1600),
    );
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('a picked image asks for its license details first', (tester) async {
    picker.next = file('squat.jpg');
    await pumpStep(tester);

    await tapText(tester, i18n.gallery);

    expect(picker.sources, [ImageSource.gallery]);
    expect(find.byType(ImageDetailsForm), findsOneWidget);
    // Prefilled with the user, who is usually the author
    expect(find.widgetWithText(TextFormField, 'alice'), findsOneWidget);
    expect(container.read(addExerciseProvider).exerciseImages, isEmpty);
  });

  testWidgets('adding the details stores the image and previews it', (tester) async {
    picker.next = file('squat.JPG');
    await pumpStep(tester);

    await tapText(tester, i18n.takePicture);
    await tapText(tester, i18n.add);

    expect(picker.sources, [ImageSource.camera]);
    final images = container.read(addExerciseProvider).exerciseImages;
    expect(images.map((i) => (i.imageFile.path, i.author)), [(picker.next, 'alice')]);
    expect(find.byType(ImageDetailsForm), findsNothing);
    expect(find.byType(PreviewExerciseImages), findsOneWidget);
  });

  testWidgets('cancelling the details drops the image', (tester) async {
    picker.next = file('squat.png');
    await pumpStep(tester);

    await tapText(tester, i18n.gallery);
    await tapText(tester, 'Cancel');

    expect(find.byType(ImageDetailsForm), findsNothing);
    expect(container.read(addExerciseProvider).exerciseImages, isEmpty);
    expect(find.text(i18n.gallery), findsOneWidget);
  });

  testWidgets('closing the picker without an image changes nothing', (tester) async {
    await pumpStep(tester);

    await tapText(tester, i18n.gallery);

    expect(picker.sources, [ImageSource.gallery]);
    expect(find.byType(ImageDetailsForm), findsNothing);
  });

  testWidgets('other file types are rejected', (tester) async {
    picker.next = file('squat.gif');
    await pumpStep(tester);

    await tapText(tester, i18n.gallery);

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(ImageDetailsForm), findsNothing);
  });

  testWidgets('images over 20 MB are rejected', (tester) async {
    picker.next = file('huge.webp', bytes: 20 * 1024 * 1024 + 1);
    await pumpStep(tester);

    await tapText(tester, i18n.gallery);

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(ImageDetailsForm), findsNothing);
  });

  testWidgets('an image of exactly 20 MB is fine', (tester) async {
    picker.next = file('large.webp', bytes: 20 * 1024 * 1024);
    await pumpStep(tester);

    await tapText(tester, i18n.gallery);

    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(ImageDetailsForm), findsOneWidget);
  });

  testWidgets('more images are added through the source dialog', (tester) async {
    picker.next = file('first.jpg');
    await pumpStep(tester);
    await tapText(tester, i18n.gallery);
    await tapText(tester, i18n.add);

    picker.next = file('second.jpg');
    await tapText(tester, i18n.addImage);
    expect(find.text(i18n.selectImage), findsOneWidget);
    await tapText(tester, i18n.takePicture);
    await tapText(tester, i18n.add);

    expect(picker.sources, [ImageSource.gallery, ImageSource.camera]);
    expect(
      container
          .read(addExerciseProvider)
          .exerciseImages
          .map((i) => i.imageFile.path.split('/').last),
      ['first.jpg', 'second.jpg'],
    );
  });
}
