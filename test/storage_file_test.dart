import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wheres_my_money/storage_file.dart';

void main() {
  test('Appearance persists independently of the ledger', () async {
    final directory = await Directory.systemTemp.createTemp('wmm-appearance-');
    addTearDown(() => directory.delete(recursive: true));
    final store = FileLedgerStore(directory);
    expect(await store.readDarkMode(), isFalse);
    expect(await store.write(null, 'saved ledger'), isTrue);

    await store.writeDarkMode(true);
    final reopened = FileLedgerStore(directory);
    expect(await reopened.readDarkMode(), isTrue);
    expect(await reopened.read(), 'saved ledger');
    await reopened.writeDarkMode(false);
    expect(await store.readDarkMode(), isFalse);
  });

  test('Native ledger survives reopening and rejects stale writes', () async {
    final directory = await Directory.systemTemp.createTemp('wmm-ledger-');
    addTearDown(() => directory.delete(recursive: true));
    final first = FileLedgerStore(directory);
    final second = FileLedgerStore(directory);

    expect(await first.read(), isNull);
    expect(await first.write(null, 'original'), isTrue);
    expect(await second.read(), 'original');

    final results = await Future.wait([
      first.write('original', 'first update'),
      second.write('original', 'second update'),
    ]);
    expect(results.where((saved) => saved), hasLength(1));
    final stored = await FileLedgerStore(directory).read();
    expect(stored, results.first ? 'first update' : 'second update');
  });
}
