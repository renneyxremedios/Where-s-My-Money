import 'dart:io';

/// Local release preview. A private HTTPS reverse proxy can forward to this port.
Future<void> main(List<String> arguments) async {
  final root = Directory('build/web').absolute;
  if (!File.fromUri(root.uri.resolve('offline-worker.js')).existsSync()) {
    stderr.writeln(
      'Create the offline release with dart run tool/build_web.dart first.',
    );
    exitCode = 1;
    return;
  }
  final port = arguments.isEmpty ? 8771 : int.parse(arguments.single);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln(
    'Where’s My Money? is running at http://127.0.0.1:${server.port}',
  );
  const types = {
    'html': 'text/html; charset=utf-8',
    'js': 'application/javascript',
    'mjs': 'application/javascript',
    'css': 'text/css',
    'json': 'application/json',
    'wasm': 'application/wasm',
    'png': 'image/png',
    'ttf': 'font/ttf',
    'otf': 'font/otf',
    'woff2': 'font/woff2',
  };
  final headers = await File('web/_headers').readAsLines();
  await for (final request in server) {
    final response = request.response;
    try {
      final parts = request.uri.pathSegments;
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = 405;
      } else if (parts.any(
        (part) =>
            part == '.' ||
            part == '..' ||
            part.contains('/') ||
            part.contains('\\') ||
            part.contains(':'),
      )) {
        response.statusCode = 400;
      } else {
        final name = parts.isEmpty || parts.last.isEmpty
            ? [...parts.where((p) => p.isNotEmpty), 'index.html'].join('/')
            : parts.join('/');
        final file = File.fromUri(
          root.uri.resolveUri(Uri(pathSegments: name.split('/'))),
        );
        if (await file.exists()) {
          for (final line in headers) {
            final colon = line.indexOf(':');
            if (colon > 0 && line.startsWith(' ')) {
              response.headers.set(
                line.substring(0, colon).trim(),
                line.substring(colon + 1).trim(),
              );
            }
          }
          response.headers.set(
            'Content-Type',
            types[name.split('.').last] ?? 'application/octet-stream',
          );
          response.headers.set('Cache-Control', 'no-cache');
          response.contentLength = await file.length();
          if (request.method == 'GET') {
            await response.addStream(file.openRead());
          }
        } else {
          response.statusCode = 404;
        }
      }
    } on IOException {
      /* A preview client may disconnect during a download. */
    } finally {
      try {
        await response.close();
      } on IOException {
        /* Disconnected. */
      }
    }
  }
}
