import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'account_api.dart';
import 'ledger.dart';
import 'ledger_merge.dart';
import 'vault_native.dart' if (dart.library.js_interop) 'vault_web.dart';

const offlineLimit = Duration(days: 7);
int get _now => DateTime.now().millisecondsSinceEpoch;

class AccountVault {
  AccountVault(String scope) : storage = VaultStorage(scope);
  AccountVault.testing(this.storage);
  final VaultStorage storage;
  Future<Json> read() async {
    final (_, data) = await storage.read();
    return data == null ? {} : jsonDecode(data) as Json;
  }

  // Writes race with other tabs and Android workers. Retry only the local
  // transaction, never an external request, when a competing write wins.
  Future<T> update<T>(T Function(Json) change) async {
    for (var i = 0; i < 8; i++) {
      final (token, data) = await storage.read();
      final state = data == null
          ? <String, dynamic>{}
          : jsonDecode(data) as Json;
      final result = change(state);
      final next = jsonEncode(state);
      if (next == data || await storage.write(token, next)) return result;
    }
    throw StateError('Account storage busy');
  }

  static List<Json> profiles(Json state) =>
      ((state['profiles'] ?? []) as List).cast<Json>();
  static Json? profile(Json state, String id) =>
      profiles(state).where((p) => p['id'] == id).firstOrNull;
  static bool pending(Json p) =>
      p['local'] != p['base'] || p.containsKey('uploads');
  static bool unlocked(Json p) {
    final age = _now - (p['verified'] as int? ?? 0);
    return p['session'] != null &&
        age >= 0 &&
        age < offlineLimit.inMilliseconds;
  }

  Future<OfflineLedger> login(AccountApi source, AccountUser user) async {
    final session = newId();
    final data = await update((state) {
      final p = profile(state, user.id) ?? <String, dynamic>{'id': user.id};
      if (profile(state, user.id) == null) (state['profiles'] ??= []).add(p);
      p.addAll({
        'email': user.email,
        'delete': user.canDeleteAccount,
        'cookies': source.cookies,
        'session': session,
        'verified': _now,
      });
      state['active'] = user.id;
      return p;
    });
    return OfflineLedger(this, source, data);
  }

  Future<void> forget(String id, {bool delete = false}) => update((state) {
    final p = profile(state, id);
    if (p == null) return;
    if (state['active'] == id) state['active'] = null;
    if (delete || !pending(p)) {
      (state['profiles'] as List).remove(p);
    } else {
      p.remove('session');
      p.remove('cookies');
      p.remove('verified');
    }
  });
}

enum SyncStatus { synced, pending, syncing, offline, failed, conflict, login }

class OfflineLedger extends AccountLedger {
  OfflineLedger(this.vault, AccountApi source, this.data)
    : session = data['session'],
      super(source.forSession(data['cookies'] ?? []), (
        id: data['id'],
        email: data['email'],
        canDeleteAccount: data['delete'] == true,
      ));
  final AccountVault vault;
  final String session;
  Json data;
  final status = ValueNotifier(SyncStatus.synced);
  bool get pending => AccountVault.pending(data);
  bool _invalidated = false;
  bool get valid => !_invalidated && AccountVault.unlocked(data);
  bool get initialized => data['revision'] != null;
  DateTime? get lastSync => data['synced'] == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(data['synced']);
  DateTime get deadline =>
      DateTime.fromMillisecondsSinceEpoch(data['verified']).add(offlineLimit);
  @override
  bool get isEmpty => data['revision'] == 0 && !pending;
  LedgerMerge get diff =>
      LedgerMerge(data['base'], data['local'], data['remote'] ?? data['base']);
  Json _check(Json state) {
    final p = AccountVault.profile(state, user.id);
    if (p == null || p['session'] != session) {
      _invalidated = true;
      throw const AccountException(401, null, 'Sign in again.');
    }
    return p;
  }

  Future<void> refresh() async {
    data = _check(await vault.read());
  }

  @override
  Future<String?> read() async {
    await refresh();
    if (!initialized) await sync();
    if (!initialized || !valid) {
      throw StateError('Connect to open this account.');
    }
    return data['local'];
  }

  @override
  Future<bool> write(String? expected, String next) async {
    // The Worker caps the entire JSON request, including escaped quotes.
    final body = jsonEncode({'revision': 2147483647, 'snapshot': next});
    if (utf8.encode(body).length > 8 * 1024 * 1024) {
      throw const AccountException(
        413,
        null,
        'This ledger exceeds the account size limit.',
      );
    }
    Ledger.decode(next, cloudLimits: true);
    final saved = await vault.update((state) {
      final p = _check(state);
      if (!AccountVault.unlocked(p) ||
          p['local'] != expected ||
          p['revision'] == null) {
        return null;
      }
      p['local'] = next;
      return p;
    });
    if (saved == null) return false;
    data = saved;
    status.value = SyncStatus.pending;
    return true;
  }

  @override
  Future<bool> import(String snapshot) async {
    if (!isEmpty) return false;
    final ok = await super.import(snapshot);
    await sync();
    return ok;
  }

  Future<void> resolve(Json reviewed, Map<String, bool> choices) async {
    data = await vault.update((state) {
      final p = _check(state);
      if (!AccountVault.unlocked(p) ||
          p['local'] != reviewed['local'] ||
          p['remote'] != reviewed['remote'] ||
          p['base'] != reviewed['base']) {
        throw StateError('Records changed');
      }
      final result = LedgerMerge(
        p['base'],
        p['local'],
        p['remote'],
        choices: choices,
      );
      if (result.conflicts.isNotEmpty) throw StateError('Incompatible choices');
      p['base'] = p.remove('remote');
      p['local'] = result.snapshot;
      return p;
    });
    status.value = pending ? SyncStatus.pending : SyncStatus.synced;
  }

  Future<void>? _running;
  int failures = 0;
  Duration get retry => Duration(
    seconds: failures == 0
        ? (pending ? 2 : 60)
        : min(300, 5 * (1 << min(6, failures - 1))),
  );
  Future<void> sync() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<void> _sync() async {
    status.value = SyncStatus.syncing;
    try {
      await refresh();
      final result = await api.request('GET', 'ledger', account: user);
      final remote = normalizeLedger(result['snapshot'] as String?);
      final revision = result['revision'] as int;
      String digest(String snapshot) =>
          sha256.convert(utf8.encode(snapshot)).toString();
      data = await vault.update((state) {
        final p = _check(state);
        if ((p['revision'] ?? 0) > revision) return p;
        // A lost PUT reply may hide an accepted upload. Rebase newer edits
        // (including undo) on that snapshot, even after a process restart.
        if (revision > (p['revision'] ?? 0)) {
          final attempts = p.remove('uploads') as List?;
          if (remote != null &&
              attempts != null &&
              attempts.contains(digest(remote))) {
            p['base'] = remote;
          }
        }
        p.addAll({
          'verified': _now,
          'cookies': api.cookies,
          'revision': revision,
        });
        if (p['local'] == p['base'] || p['local'] == remote) {
          p['local'] = remote;
        } else if (remote != p['base']) {
          final merged = LedgerMerge(p['base'], p['local'], remote);
          if (merged.conflicts.isNotEmpty) {
            p['remote'] = remote;
            return p;
          }
          p['local'] = merged.snapshot;
        }
        p.remove('remote');
        p['base'] = remote;
        if (AccountVault.pending(p)) {
          final attempts = p['uploads'] ??= [];
          final hash = digest(p['local'] as String);
          if (!attempts.contains(hash)) attempts.add(hash);
        } else {
          p['synced'] = _now;
        }
        return p;
      });
      if (data.containsKey('remote')) {
        status.value = SyncStatus.conflict;
        return;
      }
      if (pending && data['revision'] == revision) {
        final sent = data['local'] as String;
        final reply = await api.request(
          'PUT',
          'ledger',
          body: {'revision': revision, 'snapshot': sent},
          account: user,
        );
        data = await vault.update((state) {
          final p = _check(state);
          // An edit made during upload is still pending against the sent copy.
          if (p['revision'] == revision) {
            p.remove('uploads');
            p.addAll({
              'revision': reply['revision'],
              'base': sent,
              'synced': _now,
              'cookies': api.cookies,
              'verified': _now,
            });
          }
          return p;
        });
      }
      failures = 0;
      status.value = pending ? SyncStatus.pending : SyncStatus.synced;
    } on AccountException catch (error) {
      failures++;
      status.value = switch (error.status) {
        401 || 403 => SyncStatus.login,
        409 => SyncStatus.pending,
        _ => SyncStatus.failed,
      };
    } on Object catch (error) {
      failures++;
      status.value = error is http.ClientException || error is TimeoutException
          ? SyncStatus.offline
          : SyncStatus.failed;
    }
  }
}
