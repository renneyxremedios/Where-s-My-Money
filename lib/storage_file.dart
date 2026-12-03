import 'dart:io';

/// A local ledger shared by all running instances of the native app.
class FileLedgerStore {
  FileLedgerStore(this.directory);

  final Directory directory;

  File _file(String name) => File.fromUri(directory.uri.resolve(name));
  File get _ledger => _file('ledger-v1.json');
  File get _appearance => _file('appearance');

  Future<String?> read() => _locked(() => _read(_ledger));

  Future<bool> write(String? previous, String data) => _locked(() {
    if (_read(_ledger) != previous) return false;
    _replace(_ledger, _file('ledger-v1.pending'), data);
    return true;
  });

  Future<bool> readDarkMode() => _locked(() => _read(_appearance) == 'dark');
  Future<void> writeDarkMode(bool dark) => _locked(() {
    _replace(_appearance, _file('appearance.pending'), dark ? 'dark' : 'light');
  });

  void _replace(File file, File pending, String data) {
    pending.writeAsStringSync(data, flush: true);
    pending.renameSync(file.path);
  }

  String? _read(File file) {
    try {
      return file.readAsStringSync();
    } on PathNotFoundException {
      return null;
    }
  }

  Future<T> _locked<T>(T Function() operation) async {
    await directory.create(recursive: true);
    final lock = await _file('ledger-v1.lock').open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.blockingExclusive);
      // Keep the compare and replace together after acquiring the lock.
      return operation();
    } finally {
      lock.closeSync();
    }
  }
}
