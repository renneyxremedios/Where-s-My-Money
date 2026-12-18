import 'package:http/http.dart' as http;

List<Map<String, dynamic>> savedSession(http.Client client) => [];
void restoreSession(http.Client client, List cookies) {}

http.Client createNativeAccountClient(Uri origin, {http.Client? transport}) =>
    throw UnsupportedError('Native account transport is unavailable on web.');
