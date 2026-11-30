// Lokalizacja urządzenia i odwrotne geokodowanie
// (odpowiedniki CLLocationManager / CLLocationUpdate / CLGeocoder z iOS).

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class Lokalizacja {
  /// `requestWhenInUseAuthorization()` – zapytaj o zgodę (bez czekania na wynik).
  static Future<void> zapytajOZgode() async {
    try {
      final zgoda = await Geolocator.checkPermission();
      if (zgoda == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
    } catch (_) {}
  }

  /// Czy wolno odczytać położenie (bez pytania).
  static Future<bool> mamyZgode() async {
    try {
      final zgoda = await Geolocator.checkPermission();
      return zgoda == LocationPermission.always || zgoda == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  /// Bieżące położenie albo `null`, gdy brak zgody lub odczytu.
  /// Rzuca [BrakDostepuDoLokalizacji], gdy użytkownik odmówił.
  static Future<LatLng?> biezace({bool pytaj = true}) async {
    var zgoda = await Geolocator.checkPermission();
    if (zgoda == LocationPermission.denied && pytaj) {
      zgoda = await Geolocator.requestPermission();
    }
    if (zgoda == LocationPermission.denied || zgoda == LocationPermission.deniedForever) {
      throw const BrakDostepuDoLokalizacji();
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const BrakDostepuDoLokalizacji();
    }
    final p = await Geolocator.getCurrentPosition();
    return LatLng(p.latitude, p.longitude);
  }

  /// Bieżące położenie do kropki „tu jesteś” – bez pytania i bez błędów.
  static Future<LatLng?> ciche() async {
    try {
      if (!await mamyZgode()) return null;
      return await biezace(pytaj: false);
    } catch (_) {
      return null;
    }
  }

  /// Odwrotne geokodowanie: współrzędne -> nazwa ulicy (OpenStreetMap Nominatim).
  static Future<String?> adres(LatLng wsp) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': '${wsp.latitude}',
        'lon': '${wsp.longitude}',
        'accept-language': 'pl',
        'zoom': '18',
      });
      // w przeglądarce nagłówka User-Agent nie wolno ustawiać (przeglądarka wysyła własny)
      final odp = await http.get(uri, headers: {
        if (!kIsWeb) 'User-Agent': 'KrakowNaTrasie/1.0 (projekt studencki)',
        'Accept-Language': 'pl-PL',
      });
      if (odp.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(odp.bodyBytes));
      if (json is! Map<String, dynamic>) return null;
      final a = json['address'];
      String? ulica;
      String? numer;
      if (a is Map<String, dynamic>) {
        ulica = (a['road'] ?? a['pedestrian'] ?? a['square'] ?? a['footway']) as String?;
        numer = a['house_number'] as String?;
      }
      final nazwa = [ulica, numer].whereType<String>().join(' ');
      if (nazwa.isNotEmpty) return nazwa;
      final n = json['name'];
      return n is String && n.isNotEmpty ? n : null;
    } catch (_) {
      return null;
    }
  }
}

class BrakDostepuDoLokalizacji implements Exception {
  const BrakDostepuDoLokalizacji();
}
