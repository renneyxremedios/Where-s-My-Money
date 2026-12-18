import 'dart:js_interop';

@JS('moneyStorage.readAccounts')
external JSPromise<JSArray<JSString?>> _readAccounts(JSString scope);
@JS('moneyStorage.writeAccounts')
external JSPromise<JSBoolean> _writeAccounts(
  JSString scope,
  JSString? expected,
  JSString value,
);

class VaultStorage {
  VaultStorage(this.scope);
  final String scope;
  Future<(String?, String?)> read() async {
    final pair = (await _readAccounts(scope.toJS).toDart).toDart;
    return (pair[0]?.toDart, pair[1]?.toDart);
  }

  Future<bool> write(String? expected, String value) async =>
      (await _writeAccounts(
        scope.toJS,
        expected?.toJS,
        value.toJS,
      ).toDart).toDart;
}
