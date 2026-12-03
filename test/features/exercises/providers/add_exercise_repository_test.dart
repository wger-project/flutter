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

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/features/exercises/models/exercise_submission.dart';
import 'package:wger/features/exercises/models/exercise_submission_images.dart';
import 'package:wger/features/exercises/providers/add_exercise_repository.dart';

import 'add_exercise_repository_test.mocks.dart';

@GenerateMocks([WgerBaseProvider])
void main() {
  late MockWgerBaseProvider mockBase;
  late AddExerciseRepository repo;

  setUp(() {
    mockBase = MockWgerBaseProvider();
    repo = AddExerciseRepository(mockBase);
  });

  group('submit', () {
    test('POSTs the payload as JSON and returns the new exercise id', () async {
      final uri = Uri.https('localhost', 'api/v2/exercise-submission/');
      when(mockBase.makeUrl('exercise-submission')).thenReturn(uri);
      when(mockBase.post(any, uri)).thenAnswer((_) async => {'id': 42});

      const payload = ExerciseSubmissionApi(
        author: 'Alice',
        category: 1,
        muscles: [1],
        musclesSecondary: [2, 3],
        equipment: [4],
        variationGroup: 'chest',
        variationConnectTo: 99,
        translations: [
          ExerciseTranslationSubmissionApi(
            name: 'Bench Press',
            descriptionSource: 'Lie down and press.',
            language: 2,
            author: 'Alice',
            aliases: [ExerciseAliasSubmissionApi(alias: 'Chest Press')],
          ),
        ],
      );

      final id = await repo.submit(payload);

      expect(id, 42);
      final captured = verify(mockBase.post(captureAny, uri)).captured.single;
      // Round-trip through JSON like WgerBaseProvider.post does, so the nested
      // translations show their wire names too
      final body = jsonDecode(jsonEncode(captured)) as Map<String, dynamic>;
      expect(body, {
        'category': 1,
        'muscles': [1],
        'muscles_secondary': [2, 3],
        'equipment': [4],
        'license_author': 'Alice',
        'variation_group': 'chest',
        'variations_connect_to': 99,
        'translations': [
          {
            'name': 'Bench Press',
            'description_source': 'Lie down and press.',
            'language': 2,
            'license_author': 'Alice',
            'aliases': [
              {'alias': 'Chest Press'},
            ],
            'comments': [],
          },
        ],
      });
    });
  });

  group('uploadImage', () {
    final imagesUri = Uri.https('localhost', 'api/v2/exerciseimage/');

    late Directory dir;
    late File imageFile;
    late List<http.Request> sent;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('upload');
      addTearDown(() => dir.deleteSync(recursive: true));
      imageFile = File('${dir.path}/squat.jpg')..writeAsStringSync('jpeg bytes');
      sent = [];
      when(mockBase.makeUrl('exerciseimage')).thenReturn(imagesUri);
      when(mockBase.getDefaultHeaders()).thenReturn({'authorization': 'Token abc'});
    });

    /// Answers every request with [status] and keeps it for inspection.
    void respondWith(int status) {
      when(mockBase.client).thenReturn(
        MockClient((request) async {
          sent.add(request);
          return http.Response('', status);
        }),
      );
    }

    /// The parts of the multipart body, by name: the value, or the file name.
    Map<String, String> partsOf(http.Request request) {
      final boundary = request.headers['content-type']!.split('boundary=').last;
      final parts = <String, String>{};
      for (final part in request.body.split('--$boundary')) {
        final name = RegExp(r'name="([^"]+)"').firstMatch(part)?.group(1);
        if (name == null) {
          continue;
        }
        final filename = RegExp(r'filename="([^"]+)"').firstMatch(part)?.group(1);
        final value = part.substring(part.indexOf('\r\n\r\n') + 4).trimRight();
        parts[name] = filename ?? value;
      }
      return parts;
    }

    test('posts the image with its license details as multipart', () async {
      respondWith(201);
      final image = ExerciseSubmissionImage(
        imageFile: imageFile,
        title: 'Deep squat',
        author: 'Bob',
        authorUrl: 'https://bob.example',
        sourceUrl: 'https://example.com/squat',
        derivativeSourceUrl: 'https://example.com/original',
        type: ImageType.line,
      );

      await repo.uploadImage(exerciseId: 42, image: image, author: 'Alice');

      final request = sent.single;
      expect((request.method, request.url), ('POST', imagesUri));
      expect(request.headers['authorization'], 'Token abc');
      expect(partsOf(request), {
        'exercise': '42',
        'is_main': 'false',
        'license': '$CC_BY_SA_4_ID',
        // The author of the image, not the one of the exercise
        'license_author': 'Bob',
        'license_title': 'Deep squat',
        'license_author_url': 'https://bob.example',
        'license_object_url': 'https://example.com/squat',
        'license_derivative_source_url': 'https://example.com/original',
        'style': '3',
        'image': 'squat.jpg',
      });
    });

    test('a rejected upload throws', () async {
      respondWith(400);

      await expectLater(
        repo.uploadImage(
          exerciseId: 42,
          image: ExerciseSubmissionImage(imageFile: imageFile),
          author: 'Alice',
        ),
        throwsException,
      );
    });
  });

  group('validateLanguage', () {
    final checkLanguageUri = Uri.parse('https://localhost/api/v2/check-language/');

    setUp(() {
      when(mockBase.makeUrl('check-language')).thenReturn(checkLanguageUri);
    });

    test('returns null when the server accepts the language', () async {
      when(
        mockBase.post(any, checkLanguageUri),
      ).thenAnswer((_) async => {'result': true});

      final result = await repo.validateLanguage('a long enough description', 'en');

      expect(result, isNull);
      verify(
        mockBase.post({
          'input': 'a long enough description',
          'language_code': 'en',
        }, checkLanguageUri),
      ).called(1);
    });

    test('returns the server-supplied message when the language does not match', () async {
      const serverMessage =
          'The detected language is "Spanish" (es), which does not match your selected language "English" (en).';
      when(mockBase.post(any, checkLanguageUri)).thenThrow(
        WgerHttpException.fromMap({
          'check': {
            'result': false,
            'detected_language': 'es',
            'message': serverMessage,
          },
        }),
      );

      final result = await repo.validateLanguage('Hola, esto es una prueba.', 'en');

      expect(result, equals(serverMessage));
    });

    test('falls back to the raw error map when the response shape is unexpected', () async {
      when(mockBase.post(any, checkLanguageUri)).thenThrow(
        WgerHttpException.fromMap({
          'input': ['Ensure this field has at least 10 characters.'],
        }),
      );

      final result = await repo.validateLanguage('short', 'en');

      expect(result, isNotNull);
      expect(result, contains('input'));
    });

    test('falls back to the raw error map when `check` is present without a message', () async {
      when(mockBase.post(any, checkLanguageUri)).thenThrow(
        WgerHttpException.fromMap({
          'check': {'result': false},
        }),
      );

      final result = await repo.validateLanguage('a long enough description', 'en');

      expect(result, isNotNull);
      expect(result, contains('check'));
    });
  });
}
