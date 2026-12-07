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
    this.kursZgloszony,
    this.naPetli = false,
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

  /// trip_id zgłoszony przez pojazd, gdy po położeniu GPS dopasowaliśmy mu inny kurs (null = bez zmian).
  String? kursZgloszony;

  /// true = pojazd stoi na pętli (czeka na odjazd) – opóźnienie pokażemy dopiero po odjeździe.
  bool naPetli;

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
        kursZgloszony: kursZgloszony,
        naPetli: naPetli,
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

/// Jeden odczyt GPS pojazdu: kiedy go wysłał i ile metrów wzdłuż trasy przejechał.
class OdczytGPS {
  const OdczytGPS({required this.czas, required this.postep});

  final DateTime czas;
  final double postep;
}

/// Ruch pojazdu między odczytami GPS. ZTP wysyła pozycję pojazdu mniej więcej co 10 s i dociera ona do nas
/// z opóźnieniem 6–16 s, a mapa przesuwa znacznik co sekundę: od ostatniego odczytu, z prędkością średnią
/// z ostatnich 45 s. Parametry dobrane na nagraniu danych ZTP na żywo: średnio 47 m od autobusu
/// zamiast 79 m przy dawnym odświeżaniu co 10 s. Wszystko w metrach wzdłuż trasy (TrasaGeo.postep).
class RuchPojazdu {
  /// Z ilu ostatnich sekund odczytów liczymy prędkość (średnia uwzględnia postoje na światłach i przystankach).
  static const oknoPredkosci = 45.0;

  /// Przesuwamy ostrożniej niż średnia prędkość – autobus często hamuje (lepiej zostać trochę z tyłu niż się cofać).
  static const wspolczynnik = 0.7;

  /// Najdalej tyle sekund po wysłaniu ostatniego odczytu GPS przesuwamy pojazd – potem czeka na nowy odczyt.
  static const maksPrzewidywanie = 25.0;

  /// Prędkość powyżej tej (m/s, ~90 km/h) to skok GPS, a nie jazda.
  static const maksPredkosc = 25.0;

  static double _sekundy(DateTime a, DateTime b) => a.difference(b).inMilliseconds / 1000;

  /// Średnia prędkość (m/s) z odczytów z ostatnich 45 s (gdy jest tylko jeden – z dwóch ostatnich).
  /// Cofanie (szum GPS) i skoki GPS = 0.
  static double predkosc(List<OdczytGPS> odczyty) {
    if (odczyty.length < 2) return 0;
    final ostatni = odczyty.last;
    final wOknie = odczyty.where((o) => _sekundy(ostatni.czas, o.czas) <= oknoPredkosci).toList();
    final pierwszy = wOknie.length >= 2 ? wOknie.first : odczyty[odczyty.length - 2];
    final dt = _sekundy(ostatni.czas, pierwszy.czas);
    if (dt <= 0) return 0;
    final v = (ostatni.postep - pierwszy.postep) / dt;
    return v > 0 && v <= maksPredkosc ? v : 0;
  }

  /// Odczyty, które warto trzymać: z okna prędkości, ale zawsze co najmniej dwa ostatnie.
  static List<OdczytGPS> przytnij(List<OdczytGPS> odczyty) {
    if (odczyty.isEmpty) return const [];
    final ostatni = odczyty.last;
    final wOknie = odczyty.where((o) => _sekundy(ostatni.czas, o.czas) <= oknoPredkosci).toList();
    return wOknie.length >= 2 ? wOknie : odczyty.sublist(math.max(0, odczyty.length - 2));
  }

  /// Gdzie na trasie powinien być pojazd teraz: ostatni odczyt + 0,7 × prędkość × czas od wysłania (najwyżej 25 s).
  /// Nie dalej niż do następnego przystanku (tam pojazd i tak się zatrzyma).
  static double przewidywanyPostep({
    required double postep,
    required double predkosc,
    required double sekundOdOdczytu,
    required double dlugoscTrasy,
    List<double> przystanki = const [],
  }) {
    var nastepny = dlugoscTrasy;
    for (final s in przystanki) {
      if (s > postep + 15) {
        nastepny = s;
        break;
      }
    }
    final dt = math.min(math.max(sekundOdOdczytu, 0.0), maksPrzewidywanie);
    return math.min(math.min(postep + wspolczynnik * predkosc * dt, nastepny), dlugoscTrasy);
  }
}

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
