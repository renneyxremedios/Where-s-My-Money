import 'dart:io';

Future<void> main() async {
  final output = Directory('backend/generated');
  await output.create(recursive: true);
  final temp = await output.createTemp('build-');
  try {
    final compiled = File('${temp.path}/validate-ledger.js');
    final process = await Process.start(Platform.resolvedExecutable, [
      'compile',
      'js',
      '-O2',
      '--no-source-maps',
      '-o',
      compiled.path,
      'tool/validate_cloud_ledger.dart',
    ], mode: ProcessStartMode.inheritStdio);
    final status = await process.exitCode;
    if (status != 0) {
      exitCode = status;
      return;
    }
    await compiled.writeAsString('''

export const validSnapshot = globalThis.wmmValidateCloudLedger;
delete globalThis.wmmValidateCloudLedger;
''', mode: FileMode.append);
    await compiled.rename('${output.path}/validate-ledger.mjs');
  } finally {
    await temp.delete(recursive: true);
  }
}
