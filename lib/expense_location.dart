import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ledger.dart';

Future<ExpenseLocation> currentExpenseLocation() async {
  if (!kIsWeb) {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationServiceDisabledException();
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const PermissionDeniedException('Location access is off.');
    }
  }
  // Browsers request permission as part of the position lookup.
  const limit = Duration(seconds: 20);
  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(timeLimit: limit),
  ).timeout(limit);
  return ExpenseLocation(position.latitude, position.longitude);
}

String locationErrorMessage(Object error) => switch (error) {
  PermissionDeniedException() =>
    'Allow location access in settings to add a pin.',
  LocationServiceDisabledException() =>
    'Turn on location services to add a pin.',
  TimeoutException() => 'Finding your location took too long. Try again.',
  _ => 'Couldn’t find your location. Try again or save without a pin.',
};

Future<void> openExpenseMap(BuildContext context, ExpenseLocation pin) async {
  final uri = Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '${pin.latitude},${pin.longitude}',
  });
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // The coordinates are still available if the map app cannot open.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Couldn’t open the map. Pin at ${pin.coordinates}.'),
      ),
    );
  }
}
