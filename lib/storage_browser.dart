import 'dart:js_interop';

@JS('moneyStorage.read')
external JSPromise<JSAny?> _read();
@JS('moneyStorage.write')
external JSPromise<JSBoolean> _write(JSString? previous, JSString next);

@JS('localStorage.getItem')
external JSString? _readPreference(JSString key);
@JS('localStorage.setItem')
external void _writePreference(JSString key, JSString value);

const _appearanceKey = 'wheres-my-money.appearance';

Future<bool> readDarkMode() async =>
    _readPreference(_appearanceKey.toJS)?.toDart == 'dark';
Future<void> writeDarkMode(bool dark) async =>
    _writePreference(_appearanceKey.toJS, (dark ? 'dark' : 'light').toJS);

Future<String?> readLedger() async =>
    (await _read().toDart as JSString?)?.toDart;
Future<bool> writeLedger(String? previous, String data) async =>
    (await _write(previous?.toJS, data.toJS).toDart).toDart;
