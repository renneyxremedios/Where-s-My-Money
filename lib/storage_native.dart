import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'storage_file.dart';

const _channel = MethodChannel('app.wheresmymoney/ledger');

Future<FileLedgerStore> _localStore() async =>
    FileLedgerStore(await getApplicationSupportDirectory());

Future<bool> readDarkMode() async => (await _localStore()).readDarkMode();
Future<void> writeDarkMode(bool dark) async =>
    (await _localStore()).writeDarkMode(dark);

Future<String?> readLedger() async {
  if (Platform.isIOS) return _channel.invokeMethod<String>('read');
  return (await _localStore()).read();
}

Future<bool> writeLedger(String? previous, String data) async {
  if (!Platform.isIOS) return (await _localStore()).write(previous, data);
  return await _channel.invokeMethod<bool>('write', {
        'previous': previous,
        'data': data,
      }) ??
      false;
}
