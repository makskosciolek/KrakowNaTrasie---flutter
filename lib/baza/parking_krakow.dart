// Strefa Płatnego Parkowania w Krakowie: sektory (granice A/B/C) i parkomaty.
// Dane z otwartych zbiorów Krakowa (ArcGIS) – kopia w aplikacji (assets) i odświeżanie raz na dobę.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class SektorOPP {
  const SektorOPP({required this.id, required this.strefa, required this.obszary});

  final String id; // np. "A3"
  final String strefa; // A, B albo C

  /// Wielokąty sektora: każdy to lista pierścieni (pierwszy – obrys, kolejne – dziury).
  final List<List<List<LatLng>>> obszary;

  Color get kolor => strefa == 'A'
      ? Colors.red
      : strefa == 'B'
          ? Colors.orange
          : Colors.green;

  /// Czy punkt leży w sektorze (reguła parzystości, jak `.evenOdd` w Swifcie).
  bool zawiera(LatLng c) {
    for (final obszar in obszary) {
      var wewnatrz = false;
      for (final pierscien in obszar) {
        if (_wPierscieniu(pierscien, c)) wewnatrz = !wewnatrz;
      }
      if (wewnatrz) return true;
    }
    return false;
  }

  static bool _wPierscieniu(List<LatLng> p, LatLng c) {
    var wynik = false;
    var j = p.length - 1;
    for (var i = 0; i < p.length; i++) {
      final a = p[i], b = p[j];
      if ((a.latitude > c.latitude) != (b.latitude > c.latitude) &&
          c.longitude <
              (b.longitude - a.longitude) * (c.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude) {
        wynik = !wynik;
      }
      j = i;
    }
    return wynik;
  }
}

class ParkomatOPP {
  const ParkomatOPP({required this.id, required this.sektor, required this.adres, required this.karta, required this.punkt});

  final int id;
  final String sektor;
  final String adres;
  final String karta;
  final LatLng punkt;
}

class ParkingKrakow {
  ParkingKrakow({this.sektory = const [], this.parkomaty = const [], this.data = '13.12.2026'});

  final List<SektorOPP> sektory;
  final List<ParkomatOPP> parkomaty;
  String data;

  static const _pliki = ['Granice_Stref_2026', 'Parkomaty_Ewidencja'];
  static ParkingKrakow? _pamiec;
  static DateTime? _odswiezono;

  static List<LatLng> _pierscien(List<dynamic> punkty) => [
        for (final p in punkty) LatLng((p[1] as num).toDouble(), (p[0] as num).toDouble()),
      ];

  static ParkingKrakow _odczytaj(List<String> dane) {
    if (dane.length != 2) throw const FormatException('Złe dane parkowania');
    final sektory = <SektorOPP>[];
    for (final f in (jsonDecode(dane[0])['features'] as List)) {
      final p = f['properties'] as Map<String, dynamic>?;
      final s = p?['Podstrefa_'];
      final n = p?['Nr_sektora'];
      if (s is! String || !const ['A', 'B', 'C'].contains(s) || n is! num) {
        throw const FormatException('Złe dane sektora');
      }
      final g = f['geometry'] as Map<String, dynamic>;
      final obszary = <List<List<LatLng>>>[];
      if (g['type'] == 'Polygon') {
        obszary.add([for (final r in g['coordinates'] as List) _pierscien(r as List)]);
      } else if (g['type'] == 'MultiPolygon') {
        for (final poly in g['coordinates'] as List) {
          obszary.add([for (final r in poly as List) _pierscien(r as List)]);
        }
      }
      if (obszary.isEmpty) throw const FormatException('Sektor bez obszaru');
      sektory.add(SektorOPP(id: '$s${n.toInt()}', strefa: s, obszary: obszary));
    }
    final parkomaty = <ParkomatOPP>[];
    for (final f in (jsonDecode(dane[1])['features'] as List)) {
      final p = f['properties'] as Map<String, dynamic>?;
      final s = p?['name'], id = p?['parkingmet'], adres = p?['Adres'];
      final g = f['geometry'] as Map<String, dynamic>?;
      if (s is! String || id is! num || adres is! String || g == null || g['type'] != 'Point') continue;
      final c = g['coordinates'] as List;
      parkomaty.add(ParkomatOPP(
        id: id.toInt(),
        sektor: s.replaceAll('Sektor ', ''),
        adres: adres,
        karta: p?['card'] as String? ?? '',
        punkt: LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
      ));
    }
    if (sektory.length < 23 || parkomaty.length < 800) throw const FormatException('Niepełne dane parkowania');
    return ParkingKrakow(sektory: sektory, parkomaty: parkomaty);
  }

  /// Dane z aplikacji (albo odświeżone wcześniej w tej sesji).
  static Future<ParkingKrakow> lokalne() async {
    final p = _pamiec;
    if (p != null) return p;
    try {
      final dane = [for (final n in _pliki) await rootBundle.loadString('assets/$n.json')];
      return _pamiec = _odczytaj(dane);
    } catch (_) {
      return ParkingKrakow();
    }
  }

  /// Świeże dane z serwera miasta – najwyżej raz na dobę; null = nie trzeba było odświeżać.
  static Future<ParkingKrakow?> odswiez() async {
    final o = _odswiezono;
    if (o != null && DateTime.now().difference(o).inHours < 24) return null;
    final dane = <String>[];
    for (final nazwa in _pliki) {
      final url = Uri.parse('https://services-eu1.arcgis.com/svTzSt3AvH7sK6q9/arcgis/rest/services/$nazwa'
          '/FeatureServer/1/query?where=1%3D1&outFields=*&outSR=4326&f=geojson');
      final odp = await http.get(url).timeout(const Duration(seconds: 20));
      if (odp.statusCode != 200) throw Exception('Serwer miasta nie odpowiada (${odp.statusCode})');
      dane.add(utf8.decode(odp.bodyBytes));
    }
    final wynik = _odczytaj(dane);
    final t = DateTime.now();
    wynik.data = '${t.day}.${t.month.toString().padLeft(2, '0')}.${t.year}';
    _odswiezono = t;
    return _pamiec = wynik;
  }
}
