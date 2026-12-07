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
import 'package:image_picker/image_picker.dart';
import 'package:mockito/annotations.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/database/powersync/database.dart';
import 'package:wger/features/gallery/models/image.dart';
import 'package:wger/features/gallery/providers/gallery_repository.dart';

import '../../../../test_data/gallery.dart';
import '../../../helpers/in_memory_drift.dart';
import 'gallery_repository_test.mocks.dart';

@GenerateMocks([WgerBaseProvider])
void main() {
  late DriftPowersyncDatabase db;
  late MockWgerBaseProvider mockBase;
  late GalleryRepository repo;

  setUp(() async {
    db = await openTestDatabase();
    mockBase = MockWgerBaseProvider();
    repo = GalleryRepository(mockBase, db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seed(List<GalleryImage> images) async {
    // GalleryImage.toCompanion() omits the `image` path on purpose
    // (REST handles file changes), but the column is non-nullable. Seed via
    // the table companion directly so we get a valid row in the DB.
    for (final image in images) {
      await db
          .into(db.galleryImageTable)
          .insert(
            GalleryImageTableCompanion.insert(
              id: image.id!,
              date: DateTime.utc(image.date.year, image.date.month, image.date.day),
              imagePath: image.imagePath ?? '',
              description: image.description,
            ),
          );
    }
  }

  Future<List<GalleryImage>> readAll() => db.select(db.galleryImageTable).get();

  group('watchAllDrift', () {
    test('emits seeded rows ordered by date desc', () async {
      await seed(getTestImages());

      final emitted = await repo.watchAllDrift().first;

      expect(emitted, hasLength(4));
      expect(emitted.first.date.month, 5);
      expect(emitted.last.date, DateTime.utc(2021, 2, 22));
    });
  });

  group('editLocalDrift', () {
    test('overwrites date and description for the row with matching id', () async {
      await seed([getTestImages().first]);

      final updated = GalleryImage(
        id: 1,
        date: DateTime.utc(2026, 1, 1),
        description: 'updated description',
        imagePath: 'this-is-ignored-by-toCompanion',
      );
      await repo.editLocalDrift(updated);

      final rows = await readAll();
      expect(rows.single.date, DateTime.utc(2026, 1, 1));
      expect(rows.single.description, 'updated description');
    });

    test('throws StateError when the image has no id', () async {
      final image = GalleryImage(date: DateTime.utc(2026, 1, 1), description: 'no id');

      expect(() => repo.editLocalDrift(image), throwsStateError);
    });
  });

  group('deleteLocalDrift', () {
    test('removes the row with matching id', () async {
      await seed(getTestImages());

      await repo.deleteLocalDrift(2);

      final rows = await readAll();
      expect(rows.map((r) => r.id).toSet(), {1, 3, 4});
    });
  });

  group('uploads', () {
    late Directory dir;
    late XFile file;
    late List<http.Request> requests;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('gallery_test');
      final path = '${dir.path}/photo.jpg';
      File(path).writeAsBytesSync([1, 2, 3]);
      file = XFile(path);
      requests = [];
    });

    tearDown(() => dir.deleteSync(recursive: true));

    /// A repository whose client answers every request with [status] and [body]
    GalleryRepository repoAnswering(int status, Map<String, dynamic> body) {
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode(body), status);
      });
      return GalleryRepository(
        WgerBaseProvider(serverUrl: 'https://wger.example', client: client),
        db,
      );
    }

    /// The value of the multipart form field [name]
    String? field(http.Request request, String name) =>
        RegExp('name="$name"\r\n\r\n([^\r]*)\r\n').firstMatch(request.body)?.group(1);

    test('a new image is posted with its file, date and description', () async {
      final repo = repoAnswering(201, {
        'id': 60,
        'date': '2022-01-09',
        'image': 'gallery/1/new.jpg',
        'description': 'leg day',
      });

      final saved = await repo.addImageServer(
        GalleryImage(date: DateTime(2022, 1, 9), description: 'leg day'),
        file,
      );

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), 'https://wger.example/api/v2/gallery/');
      expect(request.headers['content-type'], startsWith('multipart/form-data'));
      expect(field(request, 'date'), '2022-01-09');
      expect(field(request, 'description'), 'leg day');
      expect(request.body, contains('name="image"; filename="photo.jpg"'));
      expect(saved.id, 60);
      expect(saved.imagePath, 'gallery/1/new.jpg');
    });

    test('a new file for an image is patched on that image', () async {
      final repo = repoAnswering(200, {'id': 58, 'image': 'gallery/1/replaced.jpg'});

      final path = await repo.editImageServer(
        GalleryImage(id: 58, date: DateTime(2022, 1, 9), description: 'leg day'),
        file,
      );

      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.toString(), 'https://wger.example/api/v2/gallery/58/');
      expect(field(request, 'date'), '2022-01-09');
      expect(field(request, 'description'), 'leg day');
      expect(request.body, contains('name="image"; filename="photo.jpg"'));
      expect(path, 'gallery/1/replaced.jpg');
    });

    test('a rejected upload throws', () async {
      final repo = repoAnswering(400, {
        'image': ['Upload a valid image.'],
      });

      await expectLater(
        repo.addImageServer(GalleryImage(date: DateTime(2022, 1, 9)), file),
        throwsA(isA<WgerHttpException>()),
      );
      await expectLater(
        repo.editImageServer(GalleryImage(id: 58, date: DateTime(2022, 1, 9)), file),
        throwsA(isA<WgerHttpException>()),
      );
    });
  });
}
