import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:http/http.dart' as http;

import 'account_client_web.dart'
    if (dart.library.io) 'account_client_native.dart';

typedef AccountUser = ({String id, String email, bool canDeleteAccount});

class AccountException implements Exception {
  const AccountException(this.status, this.code, this.message);

  final int status;
  final String? code;
  final String message;
}

class AccountApi {
  AccountApi({http.Client? client, Uri? origin, this.persistent = false})
    : _client = client ?? http.Client(),
      _origin = origin ?? Uri.base;

  static AccountApi? forApp() {
    if (kIsWeb) return AccountApi(persistent: true);
    const configured = String.fromEnvironment('MONEY_ACCOUNT_ORIGIN');
    const hasOverride = bool.hasEnvironment('MONEY_ACCOUNT_ORIGIN');
    final origin = Uri.tryParse(
      !hasOverride && defaultTargetPlatform == TargetPlatform.android
          ? 'https://wheres-my-money.financemgr.workers.dev'
          : configured,
    );
    if (origin == null ||
        origin.scheme != 'https' ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty ||
        (origin.path.isNotEmpty && origin.path != '/') ||
        origin.hasQuery ||
        origin.hasFragment) {
      return null;
    }
    return AccountApi(
      persistent: true,
      origin: origin,
      client: createNativeAccountClient(origin),
    );
  }

  final http.Client _client;
  final Uri _origin;
  final bool persistent;
  String get scope => 'accounts:${_origin.origin}';
  List get cookies => savedSession(_client);
  void setCookies(List value) => restoreSession(_client, value);
  AccountApi forSession(List value) =>
      persistent ? (AccountApi.forApp()!..setCookies(value)) : this;

  void close() => _client.close();

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    AccountUser? account,
  }) async {
    final request = http.Request(method, _origin.resolve('/api/$path'))
      ..followRedirects = false;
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
    if (response.statusCode >= 300) {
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
      return (
        id: id,
        email: email,
        canDeleteAccount: result['canDeleteAccount'] == true,
      );
    }
    return null;
  }

  Future<void> auth(String path, Map<String, Object?> body) async {
    await request('POST', 'auth/$path', body: body);
  }

  Future<void> deleteAccount(AccountUser user, String password) async {
    await request(
      'DELETE',
      'account',
      account: user,
      body: {'password': password},
    );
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
