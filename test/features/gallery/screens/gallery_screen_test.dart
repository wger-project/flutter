/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (C) 2020, 2021 wger Team
 *
 * wger Workout Manager is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * wger Workout Manager is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:wger/core/form_screen.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/gallery/providers/gallery_repository.dart';
import 'package:wger/features/gallery/screens/gallery_screen.dart';
import 'package:wger/features/gallery/widgets/forms.dart';

import '../../../../test_data/gallery.dart';
import '../../../helpers/pump_app.dart';
import 'gallery_screen_test.mocks.dart';

@GenerateMocks([GalleryRepository])
void main() {
  late MockGalleryRepository mockGalleryRepository;

  setUp(() {
    mockGalleryRepository = MockGalleryRepository();
    when(
      mockGalleryRepository.watchAllDrift(),
    ).thenAnswer((_) => Stream.value(getTestImages()));
  });

  Widget renderGalleryScreen({locale = 'en', bool isOnline = true}) {
    return testApp(
      const GalleryScreen(),
      overrides: [
        networkStatusProvider.overrideWithValue(isOnline),
        galleryRepositoryProvider.overrideWithValue(mockGalleryRepository),
      ],
      locale: Locale(locale),
      routes: {FormScreen.routeName: (_) => const FormScreen()},
    );
  }

  testWidgets('Add button opens the image form when online', (WidgetTester tester) async {
    await mockNetworkImagesFor(() => tester.pumpWidget(renderGalleryScreen()));
    await tester.pumpAndSettle();

    final fab = tester.widget<FloatingActionButton>(find.byType(FloatingActionButton));
    expect(fab.onPressed, isNotNull);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(ImageForm), findsOneWidget);
  });

  testWidgets('Add button is disabled when offline', (WidgetTester tester) async {
    // Adding an image is a binary REST upload, so it needs connectivity.
    await mockNetworkImagesFor(
      () => tester.pumpWidget(renderGalleryScreen(isOnline: false)),
    );
    await tester.pumpAndSettle();

    final fab = tester.widget<FloatingActionButton>(find.byType(FloatingActionButton));
    expect(fab.onPressed, isNull);
  });
}
