import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

class VaultStorage {
  VaultStorage(this.scope);
  final String scope;
  final cipher = AesGcm.with256bits();
  late final _ready = _open();

  Future<(Database, SecretKey)> _open() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final db = sqlite3.open(
      File.fromUri(directory.uri.resolve('accounts.db')).path,
    );
    db.execute('PRAGMA busy_timeout = 5000');
    db.execute(
      'CREATE TABLE IF NOT EXISTS accounts (scope TEXT PRIMARY KEY, keyId TEXT NOT NULL, data TEXT)',
    );
    const secure = FlutterSecureStorage();
    String? keyId() =>
        db.select('SELECT keyId FROM accounts WHERE scope=?', [
              scope,
            ]).firstOrNull?['keyId']
            as String?;
    if (keyId() == null) {
      final key = await cipher.newSecretKey();
      final id = 'money.${base64UrlEncode(cipher.newNonce())}';
      await secure.write(
        key: id,
        value: base64Encode(await key.extractBytes()),
      );
      db.execute('INSERT OR IGNORE INTO accounts(scope,keyId) VALUES (?,?)', [
        scope,
        id,
      ]);
      if (keyId() != id) await secure.delete(key: id);
    }
    final encoded = await secure.read(key: keyId()!);
    if (encoded == null) throw StateError('Account key unavailable');
    return (db, SecretKey(base64Decode(encoded)));
  }

  Future<(String?, String?)> read() async {
    final (db, key) = await _ready;
    final raw =
        db.select('SELECT data FROM accounts WHERE scope=?', [
              scope,
            ]).single['data']
            as String?;
    if (raw == null) return (null, null);
    final box = SecretBox.fromConcatenation(
      base64Decode(raw),
      nonceLength: cipher.nonceLength,
      macLength: 16,
    );
    return (
      raw,
      utf8.decode(
        await cipher.decrypt(box, secretKey: key, aad: utf8.encode(scope)),
      ),
    );
  }

  Future<bool> write(String? expected, String value) async {
    final (db, key) = await _ready;
    final box = await cipher.encrypt(
      utf8.encode(value),
      secretKey: key,
      aad: utf8.encode(scope),
    );
    db.execute('UPDATE accounts SET data=? WHERE scope=? AND data IS ?', [
      base64Encode(box.concatenation()),
      scope,
      expected,
    ]);
    return db.updatedRows == 1;
  }
}
