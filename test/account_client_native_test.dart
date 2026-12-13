import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/foundation.dart';
import 'package:wheres_my_money/account_api.dart';
import 'package:wheres_my_money/account_client_native.dart';

void main() {
  test('Only Android enables native accounts by default', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final api = AccountApi.forApp();
    addTearDown(() => api?.close());
    expect(api, isNotNull);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(AccountApi.forApp(), isNull);
  }, skip: const bool.hasEnvironment('MONEY_ACCOUNT_ORIGIN'));

  test(
    'Native account cookies stay on the configured API and clear on sign-out',
    () async {
      final origin = Uri.parse('https://app.example.test');
      final requests = <http.Request>[];
      final client = createNativeAccountClient(
        origin,
        transport: MockClient((request) async {
          requests.add(request);
          return switch (request.url.path) {
            '/api/auth/sign-in/email' => http.Response(
              '{}',
              200,
              headers: {
                'set-cookie':
                    'session=active; Path=/; Secure; HttpOnly, '
                    'narrow=1; Path=/api/auth, '
                    'foreign=1; Domain=other.example.test; Path=/',
              },
            ),
            '/api/auth/sign-out' => http.Response(
              '{}',
              200,
              headers: {'set-cookie': 'session=; Path=/; Max-Age=0'},
            ),
            _ => http.Response('{}', 200),
          };
        }),
      );
      addTearDown(client.close);

      await client.post(origin.resolve('/api/auth/sign-in/email'));
      expect(requests.last.headers['origin'], origin.origin);
      expect(requests.last.followRedirects, isFalse);
      await client.get(origin.resolve('/api/account'));
      expect(requests.last.headers['cookie'], 'session=active');
      await expectLater(
        client.get(Uri.parse('https://other.example.test/api/account')),
        throwsA(isA<http.ClientException>()),
      );
      expect(requests, hasLength(2));
      await client.post(origin.resolve('/api/auth/sign-out'));
      await client.get(origin.resolve('/api/account'));
      expect(requests.last.headers['cookie'], isNull);
    },
  );
}
