import 'package:http/http.dart' as http;

http.Client createNativeAccountClient(Uri origin, {http.Client? transport}) =>
    throw UnsupportedError('Native account transport is unavailable on web.');
