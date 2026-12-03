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
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/features/exercises/models/exercise_submission_images.dart';
import 'package:wger/features/exercises/providers/add_exercise_notifier.dart';
import 'package:wger/features/exercises/providers/add_exercise_repository.dart';
import 'package:wger/features/exercises/widgets/add_exercise/preview_images.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  final first = ExerciseSubmissionImage(imageFile: File('first.jpg'));
  final second = ExerciseSubmissionImage(imageFile: File('second.jpg'));

  late ProviderContainer container;
  late int addMoreTaps;

  Future<void> pumpPreview(
    WidgetTester tester, {
    bool allowEdit = true,
    bool withAddMore = true,
  }) async {
    addMoreTaps = 0;
    container = ProviderContainer.test(
      overrides: [
        addExerciseRepositoryProvider.overrideWithValue(
          AddExerciseRepository(WgerBaseProvider(serverUrl: 'https://wger.example')),
        ),
      ],
    );
    container.read(addExerciseProvider.notifier).addExerciseImages([first, second]);
    await pumpApp(
      tester,
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) => PreviewExerciseImages(
            selectedImages: ref.watch(addExerciseProvider).exerciseImages,
            allowEdit: allowEdit,
            onAddMore: withAddMore ? () => addMoreTaps++ : null,
          ),
        ),
      ),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 600),
    );
  }

  List<String> shownFiles(WidgetTester tester) => tester
      .widgetList<Image>(find.byType(Image))
      .map((i) => (i.image as FileImage).file.path)
      .toList();

  testWidgets('the delete button removes just that image', (tester) async {
    await pumpPreview(tester);
    expect(shownFiles(tester), ['first.jpg', 'second.jpg']);

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    expect(container.read(addExerciseProvider).exerciseImages, [second]);
    expect(shownFiles(tester), ['second.jpg']);
  });

  testWidgets('the last tile asks for more images', (tester) async {
    await pumpPreview(tester);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(addMoreTaps, 1);
  });

  testWidgets('without a callback there is no tile for more images', (tester) async {
    await pumpPreview(tester, withAddMore: false);

    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.byIcon(Icons.close), findsNWidgets(2));
  });

  testWidgets('read only, images can neither be removed nor added', (tester) async {
    await pumpPreview(tester, allowEdit: false);

    expect(shownFiles(tester), ['first.jpg', 'second.jpg']);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
  });
}
