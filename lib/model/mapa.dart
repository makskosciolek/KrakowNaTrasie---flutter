// Pojazdy na mapie (dane ZTP na żywo, GTFS-RT) i położenie telefonu.
// TrasaGeo – „przyciąganie” pozycji GPS do trasy, żeby pojazdy nie uciekały na boki.

import 'dart:math' as math;

import 'enumy.dart';

class Pojazd {
  Pojazd({
    required this.id,
    required this.linia,
    required this.kierunek,
    required this.jestTramwajem,
    required this.szerokosc,
    required this.dlugosc,
    this.kurs,
    this.kierunekId,
    this.opoznienieSekundy,
    this.numerTaborowy = '',
    this.aktualizacja,
    this.surowaSzerokosc,
    this.surowaDlugosc,
    this.postepMetry,
    this.odTrasyMetry,
    this.szacowany = false,
  });

  final String id;
  final String linia;
  final String kierunek;
  final bool jestTramwajem;
  double szerokosc;
  double dlugosc;

  // --- dane na żywo (GTFS-RT), opcjonalne ---
  /// trip_id kursu – z niego bierzemy kierunek i trasę z rozkładu.
  String? kurs;

  /// "routeId|direction_id" – patrz KierunekLinii.id.
  String? kierunekId;

  /// Opóźnienie w sekundach (ujemne = przed czasem), null = brak danych.
  int? opoznienieSekundy;

  /// Numer taborowy, np. "DA157", "RF322".
  String numerTaborowy;

  /// Kiedy pojazd wysłał pozycję.
  DateTime? aktualizacja;

  /// Położenie przed przyciągnięciem do trasy (surowe GPS).
  double? surowaSzerokosc;
  double? surowaDlugosc;

  /// Ile metrów wzdłuż trasy przejechał (po przyciągnięciu) i jak daleko GPS był od trasy.
  double? postepMetry;
  double? odTrasyMetry;

  /// true = pojazd nie wysyła GPS, pozycja policzona z rozkładu i opóźnienia.
  bool szacowany;

  /// Opóźnienie od 3 min w górę uznajemy za „opóźniony”.
  static const progOpoznienia = 180;

  bool get jestOpozniony => (opoznienieSekundy ?? 0) >= progOpoznienia;
  int get opoznienieMinuty => (opoznienieSekundy ?? 0) ~/ 60;
  bool get jestNaTrasie {
    final m = odTrasyMetry;
    return m != null && m <= TrasaGeo.progPrzyciagania;
  }

  /// Kopia (odpowiednik `var p = pojazd` dla struktury w Swifcie).
  Pojazd kopia() => Pojazd(
        id: id,
        linia: linia,
        kierunek: kierunek,
        jestTramwajem: jestTramwajem,
        szerokosc: szerokosc,
        dlugosc: dlugosc,
        kurs: kurs,
        kierunekId: kierunekId,
        opoznienieSekundy: opoznienieSekundy,
        numerTaborowy: numerTaborowy,
        aktualizacja: aktualizacja,
        surowaSzerokosc: surowaSzerokosc,
        surowaDlugosc: surowaDlugosc,
        postepMetry: postepMetry,
        odTrasyMetry: odTrasyMetry,
        szacowany: szacowany,
      );

  /// Interpolacja liniowa położenia: postep 0.0 = tu, 1.0 = cel.
  Pojazd przesunietyDo(Pojazd cel, double postep) {
    final p = cel.kopia();
    p.szerokosc = szerokosc + (cel.szerokosc - szerokosc) * postep;
    p.dlugosc = dlugosc + (cel.dlugosc - dlugosc) * postep;
    return p;
  }

  /// Odpowiednik Pojazd.z_json – rzuca błąd, gdy brakuje pola.
  static Pojazd zJson(Map<String, dynamic> json) {
    T pole<T>(String klucz) {
      final wartosc = json[klucz];
      if (wartosc is! T) {
        throw NiepoprawneDane('Brak lub zły typ pola "$klucz" w JSON.');
      }
      return wartosc;
    }

    double liczba(String klucz) {
      final w = json[klucz];
      if (w is num) return w.toDouble();
      if (w is String) {
        final d = double.tryParse(w);
        if (d != null) return d;
      }
      throw NiepoprawneDane('Brak lub zły typ pola "$klucz" w JSON.');
    }

    return Pojazd(
      id: pole<String>('id'),
      linia: pole<String>('linia'),
      kierunek: pole<String>('kierunek'),
      jestTramwajem: pole<bool>('jestTramwajem'),
      szerokosc: liczba('szerokosc'),
      dlugosc: liczba('dlugosc'),
    );
  }

  @override
  String toString() {
    final rodzaj = jestTramwajem ? 'Tramwaj' : 'Autobus';
    return '$rodzaj $linia → $kierunek ($szerokosc, $dlugosc)';
  }
}

class Polozenie {
  const Polozenie({required this.szerokosc, required this.dlugosc});

  final double szerokosc;
  final double dlugosc;

  @override
  String toString() => '($szerokosc, $dlugosc)';
}

typedef PunktGeo = ({double szerokosc, double dlugosc});
typedef RzutNaTrase = ({double szerokosc, double dlugosc, double postep, double odleglosc});

/// Trasa jako łamana w metrach – do rzutowania pozycji GPS na trasę.
/// Liczymy na płaszczyźnie (w skali miasta krzywizna Ziemi nie ma znaczenia).
class TrasaGeo {
  /// Pojazd dalej niż tyle metrów od trasy NIE jest przyciągany (np. objazd, zjazd do zajezdni).
  static const progPrzyciagania = 75.0;

  TrasaGeo(this.punkty) {
    final srednia = punkty.isEmpty
        ? 50.0
        : punkty.map((p) => p.szerokosc).reduce((a, b) => a + b) / punkty.length;
    _kx = 111320 * math.cos(srednia * math.pi / 180);
    var suma = 0.0;
    for (var i = 0; i < punkty.length; i++) {
      if (i > 0) suma += _odleglosc(punkty[i - 1], punkty[i]);
      dystanse.add(suma);
    }
  }

  final List<PunktGeo> punkty;

  /// Narastająca długość trasy w metrach do każdego punktu.
  final List<double> dystanse = [];
  late final double _kx;
  static const _ky = 110540.0; // metry na stopień

  double get dlugoscMetry => dystanse.isEmpty ? 0 : dystanse.last;

  double _hypot(double a, double b) => math.sqrt(a * a + b * b);

  double _odleglosc(PunktGeo a, PunktGeo b) =>
      _hypot((b.dlugosc - a.dlugosc) * _kx, (b.szerokosc - a.szerokosc) * _ky);

  /// Najbliższy punkt trasy. `okolo` = poprzedni postęp pojazdu: najpierw szukamy w jego okolicy
  /// (od 150 m wstecz do 3 km w przód), żeby na trasach wracających tą samą ulicą nie przeskakiwał.
  RzutNaTrase? rzut(double szerokosc, double dlugosc, {double? okolo}) {
    if (punkty.length < 2) return null;
    if (okolo != null) {
      final wynik = _rzut(szerokosc, dlugosc, okolo - 150, okolo + 3000);
      if (wynik != null && wynik.odleglosc <= progPrzyciagania) return wynik;
    }
    return _rzut(szerokosc, dlugosc, double.negativeInfinity, double.infinity);
  }

  RzutNaTrase? _rzut(double szer, double dl, double od, double koniec) {
    RzutNaTrase? najlepszy;
    for (var i = 0; i < punkty.length - 1; i++) {
      if (!(dystanse[i + 1] >= od && dystanse[i] <= koniec)) continue;
      final a = punkty[i], b = punkty[i + 1];
      final ax = (a.dlugosc - dl) * _kx, ay = (a.szerokosc - szer) * _ky;
      final dx = (b.dlugosc - a.dlugosc) * _kx, dy = (b.szerokosc - a.szerokosc) * _ky;
      final t = math.max(0.0, math.min(1.0, -(ax * dx + ay * dy) / math.max(dx * dx + dy * dy, 1e-9)));
      final d = _hypot(ax + t * dx, ay + t * dy);
      if (d < (najlepszy?.odleglosc ?? double.infinity)) {
        najlepszy = (
          szerokosc: a.szerokosc + t * (b.szerokosc - a.szerokosc),
          dlugosc: a.dlugosc + t * (b.dlugosc - a.dlugosc),
          postep: dystanse[i] + t * (dystanse[i + 1] - dystanse[i]),
          odleglosc: d,
        );
      }
    }
    return najlepszy;
  }

  /// Trasa podzielona w miejscu pojazdu: część przejechana i pozostała (obie zawierają punkt podziału).
  ({List<PunktGeo> przejechana, List<PunktGeo> pozostala}) podziel(double metry) {
    final punktPodzialu = punkt(metry);
    final przed = <PunktGeo>[];
    final po = <PunktGeo>[punktPodzialu];
    for (var i = 0; i < punkty.length; i++) {
      if (dystanse[i] < metry) {
        przed.add(punkty[i]);
      } else {
        po.add(punkty[i]);
      }
    }
    przed.add(punktPodzialu);
    return (przejechana: przed, pozostala: po);
  }

  /// Punkt na trasie po przejechaniu `metry` od początku.
  PunktGeo punkt(double metry) {
    if (punkty.isEmpty) return (szerokosc: 0.0, dlugosc: 0.0);
    if (metry <= 0) return punkty.first;
    final i = dystanse.indexWhere((d) => d >= metry);
    if (i <= 0) return punkty.last;
    final a = punkty[i - 1], b = punkty[i];
    final t = (metry - dystanse[i - 1]) / math.max(dystanse[i] - dystanse[i - 1], 1e-9);
    return (
      szerokosc: a.szerokosc + t * (b.szerokosc - a.szerokosc),
      dlugosc: a.dlugosc + t * (b.dlugosc - a.dlugosc),
    );
  }
}
