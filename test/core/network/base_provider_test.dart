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

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/http.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/network/base_provider.dart';

import '../../fixtures/fixture_reader.dart';
import 'base_provider_test.mocks.dart';

@GenerateMocks([http.Client])
void main() {
  group('test base provider', () {
    test('Test the makeUrl helper', () {
      final WgerBaseProvider provider = WgerBaseProvider(serverUrl: 'https://localhost');

      expect(
        Uri.https('localhost', '/api/v2/endpoint/'),
        provider.makeUrl('endpoint'),
      );
      expect(
        Uri.https('localhost', '/api/v2/endpoint/5/'),
        provider.makeUrl('endpoint', id: 5),
      );
      expect(
        Uri.https('localhost', '/api/v2/endpoint/5/log_data/'),
        provider.makeUrl('endpoint', id: 5, objectMethod: 'log_data'),
      );
      expect(
        Uri.https('localhost', '/api/v2/endpoint/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', query: {'a': '2', 'b': 'c'}),
      );
      expect(
        Uri.https('localhost', '/api/v2/endpoint/log_data/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', objectMethod: 'log_data', query: {'a': '2', 'b': 'c'}),
      );
      expect(
        Uri.https('localhost', '/api/v2/endpoint/42/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', id: 42, query: {'a': '2', 'b': 'c'}),
      );
      expect(
        Uri.https('localhost', '/api/v2/endpoint/42/log_data/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', id: 42, objectMethod: 'log_data', query: {'a': '2', 'b': 'c'}),
      );
    });

    test('Test the makeUrl helper with sub url', () {
      // Trailing slash is removed when saving the server URL
      final WgerBaseProvider provider = WgerBaseProvider(serverUrl: 'https://example.com/wger-url');

      expect(
        Uri.https('example.com', '/wger-url/api/v2/endpoint/'),
        provider.makeUrl('endpoint'),
      );
      expect(
        Uri.https('example.com', '/wger-url/api/v2/endpoint/5/'),
        provider.makeUrl('endpoint', id: 5),
      );
      expect(
        Uri.https('example.com', '/wger-url/api/v2/endpoint/5/log_data/'),
        provider.makeUrl('endpoint', id: 5, objectMethod: 'log_data'),
      );
      expect(
        Uri.https('example.com', '/wger-url/api/v2/endpoint/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', query: {'a': '2', 'b': 'c'}),
      );
      expect(
        Uri.https('example.com', '/wger-url/api/v2/endpoint/log_data/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', objectMethod: 'log_data', query: {'a': '2', 'b': 'c'}),
      );
      expect(
        Uri.https('example.com', '/wger-url/api/v2/endpoint/42/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', id: 42, query: {'a': '2', 'b': 'c'}),
      );
      expect(
        Uri.https('example.com', '/wger-url/api/v2/endpoint/42/log_data/', {'a': '2', 'b': 'c'}),
        provider.makeUrl('endpoint', id: 42, objectMethod: 'log_data', query: {'a': '2', 'b': 'c'}),
      );
    });
  });

  group('Retrieving and fetching data', () {
    test('Test loading paginated data', () async {
      // Arrange
      final mockHttpClient = MockClient();
      final response1 = Response(fixture('pagination/pagination1.json'), 200);
      final response2 = Response(fixture('pagination/pagination2.json'), 200);
      final response3 = Response(fixture('pagination/pagination3.json'), 200);
      final Uri paginationUri1 = Uri(
        scheme: 'https',
        host: 'localhost',
        path: 'api/v2/itcrowd/',
      );
      final Uri paginationUri2 = Uri(
        scheme: 'https',
        host: 'localhost',
        path: 'api/v2/itcrowd/',
        query: 'limit=20&offset=20',
      );
      final Uri paginationUri3 = Uri(
        scheme: 'https',
        host: 'localhost',
        path: 'api/v2/itcrowd/',
        query: 'limit=20&offset=40',
      );

      when(
        mockHttpClient.get(paginationUri1, headers: anyNamed('headers')),
      ).thenAnswer((_) => Future.value(response1));
      when(
        mockHttpClient.get(paginationUri2, headers: anyNamed('headers')),
      ).thenAnswer((_) => Future.value(response2));
      when(
        mockHttpClient.get(paginationUri3, headers: anyNamed('headers')),
      ).thenAnswer((_) => Future.value(response3));

      // Act
      final WgerBaseProvider provider = WgerBaseProvider(
        serverUrl: 'https://localhost',
        client: mockHttpClient,
      );
      final data = await provider.fetchPaginated(paginationUri1);

      // Assert
      expect(data.length, 5);
      expect(data[0], {'id': 1, 'value': "You wouldn't steal a handbag."});
      expect(data[1], {'id': 2, 'value': "You wouldn't steal a car."});
      expect(data[2], {'id': 3, 'value': "You wouldn't steal a baby."});
      expect(data[3], {'id': 4, 'value': "You wouldn't shoot a policeman."});
      expect(data[4], {'id': 5, 'value': 'And then steal his helmet.'});
    });
  });

  group('http methods', () {
    late MockClient mockClient;
    late WgerBaseProvider repo;

    setUp(() {
      mockClient = MockClient();
      repo = WgerBaseProvider(serverUrl: 'https://localhost', client: mockClient);
    });

    final uri = Uri.https('localhost', '/api/v2/endpoint/');

    /// What a write sends: a string, a decimal, a list and a null, so a
    /// dropped or altered field shows up in the decoded body.
    const writePayload = {
      'name': 'Bankdrücken',
      'weight': 80.5,
      'muscles': [1, 4],
      'notes': null,
    };

    /// Asserts that a write carried [writePayload] as JSON, declared as such.
    void expectJsonWrite(dynamic headers, dynamic body) {
      expect(jsonDecode(body as String), writePayload);
      expect(
        (headers as Map<String, String>)[HttpHeaders.contentTypeHeader],
        'application/json; charset=UTF-8',
      );
    }

    group('getDefaultHeaders', () {
      test('returns Content-Type + User-Agent and never sets Authorization', () {
        final headers = repo.getDefaultHeaders();

        expect(headers[HttpHeaders.contentTypeHeader], contains('application/json'));
        expect(headers[HttpHeaders.userAgentHeader], isNotNull);
        // The Authorization header is injected by the AuthHttpClient layer,
        // not built here.
        expect(headers.containsKey(HttpHeaders.authorizationHeader), isFalse);
        expect(headers.containsKey(HttpHeaders.acceptLanguageHeader), isFalse);
      });

      test('language sets Accept-Language', () {
        final headers = repo.getDefaultHeaders(language: 'de');

        expect(headers[HttpHeaders.acceptLanguageHeader], 'de');
      });
    });

    group('fetch', () {
      test('returns the parsed body on 200', () async {
        when(mockClient.get(uri, headers: anyNamed('headers'))).thenAnswer(
          (_) async => Response(jsonEncode({'value': 42}), 200),
        );

        final result = await repo.fetch(uri);

        expect(result, {'value': 42});
      });

      test('throws WgerHttpException on a non-retried 4xx', () async {
        when(
          mockClient.get(uri, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('not found', 404));

        expect(repo.fetch(uri), throwsA(isA<WgerHttpException>()));
      });

      test('retries on a 5xx and eventually succeeds', () async {
        var calls = 0;
        when(mockClient.get(uri, headers: anyNamed('headers'))).thenAnswer((_) async {
          calls++;
          if (calls < 3) {
            return Response('boom', 502);
          }
          return Response(jsonEncode({'ok': true}), 200);
        });

        final result = await repo.fetch(
          uri,
          initialDelay: const Duration(milliseconds: 1),
        );

        expect(result, {'ok': true});
        expect(calls, 3);
      });

      test('gives up and throws after maxRetries on persistent 5xx', () async {
        when(
          mockClient.get(uri, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('boom', 502));

        expect(
          repo.fetch(
            uri,
            maxRetries: 2,
            initialDelay: const Duration(milliseconds: 1),
          ),
          throwsA(isA<WgerHttpException>()),
        );
      });

      test('retries on TimeoutException and eventually succeeds', () async {
        var calls = 0;
        when(mockClient.get(uri, headers: anyNamed('headers'))).thenAnswer((_) async {
          calls++;
          if (calls < 2) {
            throw TimeoutException('slow');
          }
          return Response(jsonEncode({'ok': true}), 200);
        });

        final result = await repo.fetch(
          uri,
          initialDelay: const Duration(milliseconds: 1),
        );

        expect(result, {'ok': true});
        expect(calls, 2);
      });

      test('rethrows after maxRetries SocketExceptions', () async {
        when(
          mockClient.get(uri, headers: anyNamed('headers')),
        ).thenThrow(const SocketException('no network'));

        expect(
          repo.fetch(uri, maxRetries: 1, initialDelay: const Duration(milliseconds: 1)),
          throwsA(isA<SocketException>()),
        );
      });

      test('retries on a SocketException and eventually succeeds', () async {
        var calls = 0;
        when(mockClient.get(uri, headers: anyNamed('headers'))).thenAnswer((_) async {
          calls++;
          if (calls < 2) {
            throw const SocketException('no network');
          }
          return Response(jsonEncode({'ok': true}), 200);
        });

        final result = await repo.fetch(uri, initialDelay: const Duration(milliseconds: 1));

        expect(result, {'ok': true});
        expect(calls, 2);
      });

      test('without maxRetries it tries four times in total', () async {
        var calls = 0;
        when(mockClient.get(uri, headers: anyNamed('headers'))).thenAnswer((_) async {
          calls++;
          throw ClientException('conn fail');
        });

        await expectLater(
          repo.fetch(uri, initialDelay: const Duration(milliseconds: 1)),
          throwsA(isA<ClientException>()),
        );
        expect(calls, 4, reason: 'the initial attempt plus the three default retries');
      });
    });

    group('post', () {
      test('returns the parsed body on success', () async {
        when(
          mockClient.post(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response(jsonEncode({'id': 7}), 201));

        final result = await repo.post({'name': 'foo'}, uri);

        expect(result['id'], 7);
      });

      test('sends the data as a JSON body', () async {
        when(
          mockClient.post(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response(jsonEncode({'id': 7}), 201));

        await repo.post(writePayload, uri);

        final captured = verify(
          mockClient.post(uri, headers: captureAnyNamed('headers'), body: captureAnyNamed('body')),
        ).captured;
        expectJsonWrite(captured[0], captured[1]);
      });

      test('throws WgerHttpException on >=400', () async {
        when(
          mockClient.post(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response('bad', 400));

        expect(repo.post({}, uri), throwsA(isA<WgerHttpException>()));
      });
    });

    group('patch', () {
      test('returns the parsed body on success', () async {
        when(
          mockClient.patch(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response(jsonEncode({'id': 7}), 200));

        final result = await repo.patch({'name': 'foo'}, uri);

        expect(result['id'], 7);
      });

      test('sends the data as a JSON body', () async {
        when(
          mockClient.patch(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response(jsonEncode({'id': 7}), 200));

        await repo.patch(writePayload, uri);

        final captured = verify(
          mockClient.patch(uri, headers: captureAnyNamed('headers'), body: captureAnyNamed('body')),
        ).captured;
        expectJsonWrite(captured[0], captured[1]);
      });

      test('throws WgerHttpException on >=400', () async {
        when(
          mockClient.patch(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response('bad', 422));

        expect(repo.patch({}, uri), throwsA(isA<WgerHttpException>()));
      });
    });

    group('put', () {
      test('sends the data as a JSON body and returns the parsed response', () async {
        when(
          mockClient.put(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response(jsonEncode({'id': 7}), 200));

        final result = await repo.put(writePayload, uri);

        expect(result['id'], 7);
        final captured = verify(
          mockClient.put(uri, headers: captureAnyNamed('headers'), body: captureAnyNamed('body')),
        ).captured;
        expectJsonWrite(captured[0], captured[1]);
      });

      test('an empty response body becomes an empty map', () async {
        when(
          mockClient.put(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response('', 204));

        expect(await repo.put(writePayload, uri), isEmpty);
      });

      test('throws WgerHttpException on >=400', () async {
        when(
          mockClient.put(uri, headers: anyNamed('headers'), body: anyNamed('body')),
        ).thenAnswer((_) async => Response('bad', 400));

        await expectLater(repo.put({}, uri), throwsA(isA<WgerHttpException>()));
      });
    });

    group('deleteRequest', () {
      test('builds the URL via makeUrl and returns the response on success', () async {
        final deleteUri = Uri.https('localhost', '/api/v2/endpoint/5/');
        when(
          mockClient.delete(deleteUri, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('', 204));

        final response = await repo.deleteRequest('endpoint', 5);

        expect(response.statusCode, 204);
      });

      test('throws WgerHttpException on >=400', () async {
        final deleteUri = Uri.https('localhost', '/api/v2/endpoint/5/');
        when(
          mockClient.delete(deleteUri, headers: anyNamed('headers')),
        ).thenAnswer((_) async => Response('forbidden', 403));

        expect(repo.deleteRequest('endpoint', 5), throwsA(isA<WgerHttpException>()));
      });
    });
  });
}
