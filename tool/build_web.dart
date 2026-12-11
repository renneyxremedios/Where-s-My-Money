import 'dart:convert';
import 'dart:io';

import 'package:wheres_my_money/privacy_policy.dart';

import 'build_ledger_validator.dart' as validator;

/// Package the web release with its fonts and renderer in the offline cache.
/// The cache identifier changes when any file in the built app changes.
Future<void> main(List<String> arguments) async {
  final devicePreview =
      arguments.length == 1 && arguments.single == '--device-preview';
  if (arguments.isNotEmpty && !devicePreview) {
    stderr.writeln('Usage: dart run tool/build_web.dart [--device-preview]');
    exitCode = 64;
    return;
  }
  final output = devicePreview ? 'build/web-device-preview' : 'build/web';
  await validator.main();
  if (exitCode != 0) return;
  final result = await Process.start(
    Platform.isWindows ? 'flutter.bat' : 'flutter',
    [
      'build',
      'web',
      '--no-web-resources-cdn',
      '--web-content-hash',
      if (devicePreview) ...[
        '--profile',
        '--dart-define=MONEY_DEVICE_PREVIEW=true',
        '--output=$output',
      ] else
        '--release',
    ],
    runInShell: Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  final status = await result.exitCode;
  if (status != 0) {
    exitCode = status;
    return;
  }
  final dir = Directory(output);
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
  await writePrivacyPages(dir);

  final files = <String>[];
  await for (final item in dir.list(recursive: true)) {
    if (item is! File) continue;
    final name = item.path.substring(dir.path.length + 1).replaceAll('\\', '/');
    if (name == 'offline-worker.js' ||
        name == 'flutter_service_worker.js' ||
        name == '_headers' ||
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
const scope = new URL(self.registration.scope);
const documents = files.filter(name => name.endsWith('.html') && name !== 'index.html');
self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(version);
    try {
      // Cloudflare redirects index.html to the root. Cache the root directly so
      // the stored homepage can be returned to browser navigation requests.
      await cache.addAll(files.map(name => new Request(name === 'index.html'
        ? scope : new URL(name, scope), {cache: 'reload'})));
      for (const name of documents) {
        const url = new URL(name, scope);
        const response = await cache.match(url);
        if (response?.redirected && response.url.startsWith(scope.href)) {
          // Fetch the canonical document directly so the cached response has
          // no redirect history. Both addresses can then work offline.
          const canonical = await fetch(response.url, {cache: 'reload', redirect: 'error'});
          if (canonical.ok) {
            await cache.put(response.url, canonical.clone());
            await cache.put(url, canonical);
          }
        }
      }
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
  const path = new URL(event.request.url).pathname.slice(scope.pathname.length);
  if (path.startsWith('api/')) return;
  event.respondWith((async () => {
    const cache = await caches.open(version);
    const appNavigation = event.request.mode === 'navigate' &&
      (path === 'index.html' || (!files.includes(path) && !documents.includes(path + '.html')));
    const key = appNavigation ? scope : event.request;
    const current = await cache.match(key, {ignoreSearch:true});
    if (current && !current.redirected) return current;
    if (event.request.mode !== 'navigate') {
      const older = (await caches.keys()).filter(name => name.startsWith(prefix) && name < version).sort().pop();
      if (older) {
        const previous = await (await caches.open(older)).match(key, {ignoreSearch:true});
        if (previous && !previous.redirected) return previous;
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
  stdout.writeln('Offline web build ready in $output (${files.length} files).');
}

Future<void> writePrivacyPages(Directory dir) async {
  const escape = HtmlEscape();
  final sections = privacySections
      .map(
        (section) =>
            '<h2>${escape.convert(section.title)}</h2>'
            '<p>${escape.convert(section.text)}</p>',
      )
      .join('\n');
  await File('${dir.path}/privacy.html')
      .writeAsString(privacyHtml('Privacy policy', sections));
  await File('${dir.path}/delete-account.html').writeAsString(
    privacyHtml('Delete your account', '''
<p>Sign in to Where’s My Money? with the account you want to delete.</p>
<ol>
  <li>Open <strong>Me</strong> and choose <strong>Delete account</strong>.</li>
  <li>Review what will be removed and enter your current password.</li>
  <li>Choose <strong>Delete account</strong> to permanently remove your account and its cloud ledger.</li>
</ol>
<p>To keep a copy of your ledger, use <strong>Settings → Export backup</strong> before deleting the account.</p>
<p><a href="privacy.html">Read the privacy policy</a></p>
'''),
  );
}

String privacyHtml(String title, String content) =>
    '''
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$title · Where’s My Money?</title>
<style>
  :root { color-scheme: light dark; font: 1rem/1.6 system-ui, sans-serif; }
  main { max-width: 40rem; margin: 2rem auto; padding: 0 1.25rem; }
  h1, h2 { line-height: 1.2; }
  h2 { margin-top: 1.5rem; }
  li + li { margin-top: 0.5rem; }
</style>
<main>
  <a href="./">Where’s My Money?</a>
  <h1>$title</h1>
  $content
</main>
</html>
''';
