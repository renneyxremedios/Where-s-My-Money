import 'dart:io';

import 'package:http/http.dart' as http;

http.Client createNativeAccountClient(Uri origin, {http.Client? transport}) =>
    _AccountClient(origin, transport ?? http.Client());

List<Map<String, dynamic>> savedSession(http.Client client) =>
    client is _AccountClient
    ? [
        for (final e in client._cookies.entries)
          {
            'name': e.key.$1,
            'path': e.key.$2,
            'value': e.value.cookie.value,
            'expires': e.value.expires?.millisecondsSinceEpoch,
          },
      ]
    : [];

void restoreSession(http.Client client, List cookies) {
  if (client is! _AccountClient) return;
  client._cookies.clear();
  for (final c in cookies) {
    final cookie = Cookie(c['name'], c['value']);
    client._cookies[(cookie.name, c['path'] as String)] = (
      cookie: cookie,
      expires: c['expires'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(c['expires']),
    );
  }
}

class _AccountClient extends http.BaseClient {
  _AccountClient(this.origin, this._client);

  final Uri origin;
  final http.Client _client;
  final _cookies = <(String, String), ({Cookie cookie, DateTime? expires})>{};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    if (url.origin != origin.origin || !url.path.startsWith('/api/')) {
      throw http.ClientException('Unexpected account request URL.', url);
    }
    request.followRedirects = false;
    if (request.method != 'GET') request.headers['Origin'] = origin.origin;

    final now = DateTime.now();
    _cookies.removeWhere((_, stored) => stored.expires?.isAfter(now) == false);
    final matching = [
      for (final MapEntry(key: (_, path), value: stored) in _cookies.entries)
        if (url.path == path ||
            url.path.startsWith(path.endsWith('/') ? path : '$path/'))
          stored.cookie,
    ];
    if (matching.isNotEmpty) {
      request.headers['Cookie'] = matching
          .map((cookie) => '${cookie.name}=${cookie.value}')
          .join('; ');
    }

    final response = await _client.send(request);
    final received = DateTime.now();
    for (final header
        in response.headersSplitValues['set-cookie'] ?? const <String>[]) {
      final Cookie cookie;
      try {
        cookie = Cookie.fromSetCookieValue(header);
      } on FormatException {
        continue;
      }
      final domain = cookie.domain?.toLowerCase().replaceFirst(
        RegExp(r'^\.'),
        '',
      );
      if (domain != null && domain != url.host) continue;
      final cookiePath = cookie.path;
      final path = cookiePath != null && cookiePath.startsWith('/')
          ? cookiePath
          : url.path.substring(0, url.path.lastIndexOf('/'));
      final key = (cookie.name, path);
      final maxAge = cookie.maxAge;
      final expires = maxAge == null
          ? cookie.expires
          : received.add(Duration(seconds: maxAge));
      if (expires?.isAfter(received) == false) {
        _cookies.remove(key);
      } else {
        _cookies[key] = (cookie: cookie, expires: expires);
      }
    }
    return response;
  }

  @override
  void close() {
    _cookies.clear();
    _client.close();
  }
}
