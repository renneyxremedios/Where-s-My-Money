import 'dart:convert';

import 'package:http/http.dart' as http;

typedef AccountUser = ({String id, String email});

class AccountException implements Exception {
  const AccountException(this.status, this.code, this.message);

  final int status;
  final String? code;
  final String message;
}

class AccountApi {
  AccountApi({http.Client? client, Uri? origin})
    : _client = client ?? http.Client(),
      _origin = origin ?? Uri.base;

  final http.Client _client;
  final Uri _origin;

  void close() => _client.close();

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    AccountUser? account,
  }) async {
    final request = http.Request(method, _origin.resolve('/api/$path'));
    if (account != null) request.headers['X-WMM-Account'] = account.id;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await (() async {
      return http.Response.fromStream(await _client.send(request));
    })().timeout(const Duration(seconds: 15));
    final Object? result;
    try {
      result = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const AccountException(
        503,
        null,
        'Account service is unavailable.',
      );
    }
    if (result is! Map<String, dynamic>) {
      throw const AccountException(
        503,
        null,
        'Account service is unavailable.',
      );
    }
    if (response.statusCode >= 400) {
      throw AccountException(
        response.statusCode,
        result['code'] as String?,
        result['message'] as String? ??
            'The account request could not be completed.',
      );
    }
    return result;
  }

  Future<AccountUser?> session() async {
    final result = await request('GET', 'account');
    if (result['user'] case {
      'id': final String id,
      'email': final String email,
    }) {
      return (id: id, email: email);
    }
    return null;
  }

  Future<void> auth(String path, Map<String, Object?> body) async {
    await request('POST', 'auth/$path', body: body);
  }
}

/// Adapts the cloud revision to the same compare-and-replace contract as local storage.
class AccountLedger {
  AccountLedger(this.api, this.user);

  final AccountApi api;
  final AccountUser user;
  String? _snapshot;
  int? _revision;

  bool get isEmpty => _revision == 0;

  Future<String?> read() async {
    final result = await api.request('GET', 'ledger', account: user);
    final revision = result['revision'] as int;
    final snapshot = result['snapshot'] as String?;
    if (_revision == null || revision >= _revision!) {
      _revision = revision;
      _snapshot = snapshot;
    }
    return _snapshot;
  }

  Future<bool> write(String? expected, String next) async {
    if (_revision == null || _snapshot != expected) return false;
    final result = await _save('PUT', 'ledger', {
      'revision': _revision,
      'snapshot': next,
    });
    if (result == null) return false;
    final revision = result['revision'] as int;
    if (_revision == null || revision >= _revision!) {
      _revision = revision;
      _snapshot = next;
    }
    return true;
  }

  Future<bool> import(String snapshot) async =>
      await _save('POST', 'ledger/import', {'snapshot': snapshot}) != null;

  Future<Map<String, dynamic>?> _save(
    String method,
    String path,
    Map<String, Object?> body,
  ) async {
    try {
      return await api.request(method, path, body: body, account: user);
    } on AccountException catch (error) {
      if (error.status == 409) return null;
      rethrow;
    }
  }
}
