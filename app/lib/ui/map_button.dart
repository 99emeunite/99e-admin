import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'icons.dart';

/// Searches [place], an address or the name of a place, in Google Maps.
Widget googleMapsButton(String place) => mapButton(
  'Google Maps',
  Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': place}),
);

Widget mapButton(String app, Uri url) => IconButton(
  tooltip: 'Ouvrir dans $app',
  icon: const AppIcon(AppIcons.mapPin),
  onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
);
