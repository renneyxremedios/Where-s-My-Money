import 'dart:convert';
import 'dart:io';

/// Package the web release with its fonts and renderer in the offline cache.
/// The cache identifier changes when any file in the built app changes.
Future<void> main() async {
  final result = await Process.start(
    Platform.isWindows ? 'flutter.bat' : 'flutter',
    [
      'build',
      'web',
      '--release',
      '--no-web-resources-cdn',
      '--web-content-hash',
    ],
    runInShell: Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  final status = await result.exitCode;
  if (status != 0) {
    exitCode = status;
    return;
  }
  final dir = Directory('build/web');
  // Incremental Flutter builds can retain a loader from the previous release.
  final bootstrap = File('${dir.path}/flutter_bootstrap.js');
  final entrypoint = RegExp(r'\bmain\.dart\.[a-f0-9]+\.js\b');
  final manifest = await File('${dir.path}/precache_manifest.json')
      .readAsString();
  final compiled = entrypoint.allMatches(manifest).map((m) => m[0]!).toSet();
  final loader = await bootstrap.readAsString();
  if (compiled.length != 1 || !entrypoint.hasMatch(loader)) {
    stderr.writeln('Could not identify the hashed Flutter web entrypoint.');
    exitCode = 1;
    return;
  }
  final updatedLoader = loader.replaceAll(entrypoint, compiled.single);
  if (loader != updatedLoader) await bootstrap.writeAsString(updatedLoader);

  final files = <String>[];
  await for (final item in dir.list(recursive: true)) {
    if (item is! File) continue;
    final name = item.path.substring(dir.path.length + 1).replaceAll('\\', '/');
    if (name == 'offline-worker.js' ||
        name == 'flutter_service_worker.js' ||
        name.endsWith('.map') ||
        name.startsWith('.') ||
        name.endsWith('.symbols')) {
      continue;
    }
    files.add(name);
  }
  files.sort();
  final version = DateTime.now().toUtc().microsecondsSinceEpoch;
  final worker =
      '''
const prefix = 'wmm:' + self.registration.scope + ':';
const version = prefix + '$version';
const files = ${jsonEncode(files)};
self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(version);
    try {
      await cache.addAll(files.map(name => new Request(new URL(name, self.registration.scope), {cache: 'reload'})));
    } catch (error) { await caches.delete(version); throw error; }
    await self.skipWaiting();
  })());
});
self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    // One previous cache supplies hashed assets to tabs still running the old build.
    const older = (await caches.keys()).filter(key => key.startsWith(prefix) && key < version).sort();
    for (const key of older.slice(0, -1)) await caches.delete(key);
    await self.clients.claim();
  })());
});
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET' || !event.request.url.startsWith(self.registration.scope)) return;
  event.respondWith((async () => {
    const cache = await caches.open(version);
    const key = event.request.mode === 'navigate' ? new URL('index.html', self.registration.scope) : event.request;
    const current = await cache.match(key, {ignoreSearch:true});
    if (current) return current;
    if (event.request.mode !== 'navigate') {
      const older = (await caches.keys()).filter(name => name.startsWith(prefix) && name < version).sort().pop();
      if (older) {
        const previous = await (await caches.open(older)).match(key, {ignoreSearch:true});
        if (previous) return previous;
      }
    }
    return fetch(event.request);
  })());
});
''';
  await File('${dir.path}/offline-worker.js').writeAsString(worker);
  // Older cached Flutter bootstraps used this URL for the same scope.
  // Serve our worker there too so they cannot replace it with Flutter's stub.
  await File('${dir.path}/flutter_service_worker.js').writeAsString(worker);
  stdout.writeln('Offline release ready in build/web (${files.length} files).');
}
