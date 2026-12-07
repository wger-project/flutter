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
import 'package:wger/features/exercises/widgets/add_exercise/steps/step_6_overview.dart';

import '../../../../../../test_data/exercises.dart';
import '../../../../../helpers/pump_app.dart';

void main() {
  late ProviderContainer container;

  Future<void> pumpOverview(
    WidgetTester tester,
    void Function(AddExerciseNotifier notifier) fill,
  ) async {
    container = ProviderContainer.test(
      overrides: [
        addExerciseRepositoryProvider.overrideWithValue(
          AddExerciseRepository(WgerBaseProvider(serverUrl: 'https://wger.example')),
        ),
      ],
    );
    fill(container.read(addExerciseProvider.notifier));
    await pumpApp(
      tester,
      Scaffold(body: SingleChildScrollView(child: Step6Overview())),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 1600),
    );
  }

  testWidgets('an empty form shows placeholders', (tester) async {
    await pumpOverview(tester, (_) {});

    expect(find.text('...'), findsWidgets);
    expect(find.byType(PreviewExerciseImages), findsNothing);
  });

  testWidgets('shows the whole submission including the translation', (tester) async {
    await pumpOverview(tester, (n) {
      n
        ..setAuthor('Alice')
        ..setExerciseNameEn('Squat')
        ..setAlternateNamesEn(['Back squat', 'Deep squat'])
        ..setCategory(testCategoryLegs)
        ..setPrimaryMuscles([tMuscle1])
        ..setSecondaryMuscles([tMuscle2, tMuscle3])
        ..setEquipment([testEquipmentBarbell])
        ..setExerciseNameTrans('Kniebeuge')
        ..setAlternateNamesTrans(['Tiefe Kniebeuge'])
        ..setDescriptionTrans('Mit **geradem** Rücken')
        ..setLanguageTranslation(testGerman);
    });

    for (final text in [
      'Alice',
      'Squat',
      'Back squat\nDeep squat',
      testCategoryLegs.name,
      tMuscle1.name,
      '${tMuscle2.name}\n${tMuscle3.name}',
      testEquipmentBarbell.name,
      'Kniebeuge',
      'Tiefe Kniebeuge',
      testGerman.fullName,
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    // The description is rendered as markdown
    expect(find.textContaining('geradem', findRichText: true), findsOneWidget);
    expect(find.textContaining('**', findRichText: true), findsNothing);
  });

  testWidgets('names the variation group the exercise joins', (tester) async {
    await pumpOverview(tester, (n) => n.setVariationGroup('push'));

    expect(find.text('Using variation group push'), findsOneWidget);
  });

  testWidgets('names the exercise a new variation is connected to', (tester) async {
    await pumpOverview(tester, (n) => n.setVariationConnectToExercise(7));

    expect(find.text('Connecting to exercise 7'), findsOneWidget);
  });

  testWidgets('previews the images read only', (tester) async {
    await pumpOverview(
      tester,
      (n) => n.addExerciseImages([ExerciseSubmissionImage(imageFile: File('squat.jpg'))]),
    );

    final preview = tester.widget<PreviewExerciseImages>(find.byType(PreviewExerciseImages));
    expect(preview.allowEdit, isFalse);
    expect(preview.selectedImages, hasLength(1));
  });
}
