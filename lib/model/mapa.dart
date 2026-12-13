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

/// Ruch znacznika pojazdu między odczytami GPS – „non stop według bieżącej pozycji”.
///
/// Co pokazały nagrania przejazdów (11 przejazdów, ~2 h, telefon w pojeździe jako wzorzec):
///  • ZTP podaje nową pozycję pojazdu średnio co ~19 s (nie co 10 s) – co drugi odczyt to ta sama
///    pozycja z nowym czasem, choć pojazd w tym czasie jechał (w 220 z 395 powtórzeń przejechał > 25 m).
///    Powtórzonej pozycji nie traktujemy więc jak postoju – liczy się tylko czas, gdy pozycja się zmieniła.
///  • Pozycja dociera do nas 5–10 s (tramwaje / autobusy) po wysłaniu, więc najnowsza ma często 20–30 s.
///  • Dawny sposób (odtwarzanie sprzed 10 s + zatrzymanie na najbliższym przystanku) stał w 42% sekund jazdy
///    (5 zatrzymań na km), przeskakiwał w 6% sekund i był średnio ~100 m za pojazdem.
///
/// Teraz znacznik jedzie bez przerwy tempem pojazdu (średnia prędkość z ostatnich 2,5 min) i tylko
/// przyspiesza albo zwalnia (0,2–2× tego tempa), żeby dogonić szacowane położenie „teraz”
/// (ostatnia pozycja + 0,7 × średnia prędkość × czas od niej, najwyżej 30 s naprzód).
/// Zatrzymuje się, gdy ZTP przez minutę podaje to samo miejsce (pojazd naprawdę stoi), i nigdy się nie cofa.
/// Wynik w symulacji tych samych nagrań: zatrzymania 42% → 5% sekund jazdy (0,5 na km), przeskoki 6% → 1%,
/// szarpanie ~2,5× mniejsze, błąd położenia 110 m → 98 m (i nie jest już stale z tyłu).
/// Wszystko w metrach wzdłuż trasy (TrasaGeo.postep).
class RuchPojazdu {
  /// Z ilu ostatnich sekund nowych pozycji liczymy średnią prędkość (z postojami na światłach i przystankach).
  static const oknoPredkosci = 150.0;

  /// Średnia prędkość wyższa niż ~72 km/h to skok GPS, a nie jazda.
  static const maksPredkosc = 20.0;

  /// Szacowane położenie „teraz”: ostatnia pozycja + wspolczynnik × prędkość × czas od niej…
  static const wspolczynnik = 0.7;

  /// …ale najwyżej tyle sekund naprzód.
  static const maksPrzewidywanie = 30.0;

  /// W ile sekund znacznik nadrabia (albo oddaje) różnicę do szacowanego położenia.
  static const czasKorekty = 12.0;

  /// Tempo znacznika względem średniej prędkości pojazdu – nigdy nie staje, gdy pojazd jedzie.
  static const minTempo = 0.2;
  static const maksTempo = 2.0;

  /// Łagodne przyspieszanie i hamowanie znacznika (m/s²).
  static const maksPrzyspieszenie = 2.5;
  static const maksHamowanie = 2.0;

  /// Znacznik nie jedzie szybciej niż ~80 km/h.
  static const maksPredkoscZnacznika = 22.0;

  /// Dalej niż tyle metrów przed ostatnią zgłoszoną pozycją znacznik tylko się toczy (minTempo).
  static const maksPrzedOdczytem = 120.0;

  /// Ta sama pozycja zgłaszana przez tyle sekund = pojazd stoi (krócej – to tylko powtórzony odczyt).
  static const postojPo = 60.0;

  /// Gdy znacznik jest dalej od szacowanego położenia niż tyle metrów – przestawiamy od razu
  /// (pierwszy odczyt, objazd, powrót po przerwie).
  static const progPrzestawienia = 300.0;

  /// Pojazd, który na chwilę zniknął z danych ZTP, zachowuje historię ruchu przez tyle sekund.
  static const pamiecPoZniknieciu = 30.0;

  static double _sekundy(DateTime a, DateTime b) => a.difference(b).inMilliseconds / 1000;

  /// Średnia prędkość (m/s) z nowych pozycji z ostatnich 150 s (gdy w oknie jest jedna – z dwóch ostatnich).
  /// Cofanie (szum GPS) = 0, skoki GPS obcięte do maksPredkosc.
  static double predkosc(List<OdczytGPS> odczyty) {
    if (odczyty.length < 2) return 0;
    final ostatni = odczyty.last;
    final w = odczyty.where((o) => _sekundy(ostatni.czas, o.czas) <= oknoPredkosci).toList();
    final pierwszy = w.length >= 2 ? w.first : odczyty[odczyty.length - 2];
    final dt = _sekundy(ostatni.czas, pierwszy.czas);
    if (dt <= 0) return 0;
    return math.min(math.max((ostatni.postep - pierwszy.postep) / dt, 0.0), maksPredkosc);
  }

  /// Odczyty, które warto trzymać: z okna prędkości, ale zawsze co najmniej trzy ostatnie (CechyRuchu).
  static List<OdczytGPS> przytnij(List<OdczytGPS> odczyty) {
    if (odczyty.isEmpty) return const [];
    final ostatni = odczyty.last;
    final wOknie = odczyty.where((o) => _sekundy(ostatni.czas, o.czas) <= oknoPredkosci).toList();
    return wOknie.length >= 3 ? wOknie : odczyty.sublist(math.max(0, odczyty.length - 3));
  }

  /// Szacowane położenie pojazdu teraz (m wzdłuż trasy). `stoi` – ZTP od minuty podaje to samo miejsce.
  static double szacowanyPostep({
    required OdczytGPS ostatni,
    required double predkosc,
    required bool stoi,
    required DateTime teraz,
    required double dlugoscTrasy,
  }) {
    final dt = math.min(math.max(_sekundy(teraz, ostatni.czas), 0.0), maksPrzewidywanie);
    return math.min(ostatni.postep + (stoi ? 0 : wspolczynnik * predkosc * dt), dlugoscTrasy);
  }

  /// Następne położenie i prędkość znacznika po `dt` s. Znacznik jedzie tempem pojazdu skorygowanym tak,
  /// żeby w ~12 s dogonić szacowane położenie; gdy pojazd jedzie – nie staje, nigdy się nie cofa.
  /// `pokazany` null albo przerwa > 3 s (widok z daleka) → od razu szacowane położenie.
  static ({double postep, double predkosc}) krok({
    required double? pokazany,
    required double predkoscZnacznika,
    required OdczytGPS ostatni,
    required double predkosc,
    required bool stoi,
    required DateTime teraz,
    required double sekund,
    required double dlugoscTrasy,
  }) {
    final v0 = predkoscZnacznika, va = predkosc, dt = sekund;
    final cel = szacowanyPostep(
        ostatni: ostatni, predkosc: va, stoi: stoi, teraz: teraz, dlugoscTrasy: dlugoscTrasy);
    final s = pokazany;
    if (s == null || (cel - s).abs() > progPrzestawienia || dt > 3) return (postep: cel, predkosc: 0);
    if (dt <= 0) return (postep: s, predkosc: v0);
    final roznica = cel - s;
    double chciana;
    if (stoi) {
      chciana = roznica > 5 ? roznica / czasKorekty : 0; // dojeżdża do miejsca postoju i staje
    } else if (va < 0.5) {
      chciana = math.max(0.0, roznica) / czasKorekty;
    } else {
      chciana = math.min(math.max(va * (1 + roznica / (va * czasKorekty)), minTempo * va), maksTempo * va);
      if (s - ostatni.postep > maksPrzedOdczytem) chciana = math.min(chciana, minTempo * va);
    }
    chciana = math.min(chciana, maksPredkoscZnacznika);
    final v = math.max(0.0, math.min(math.max(chciana, v0 - maksHamowanie * dt), v0 + maksPrzyspieszenie * dt));
    return (postep: math.min(s + v * dt, dlugoscTrasy), predkosc: v);
  }

  // MARK: Ruch za celem z wyuczonego modelu (ModelRuchu)

  /// Znacznik podąża za położeniem przewidzianym przez ModelRuchu: tempem celu (wygładzonym)
  /// plus korekta różnicy w `czasKorekty` s; łagodnie przyspiesza i hamuje, nigdy się nie cofa.
  /// Zwraca nowe położenie, prędkość znacznika i wygładzoną prędkość celu (= ruch_za_celem w ucz.py).
  static ({double postep, double predkosc, double predkoscCelu}) krokZaCelem({
    required double? pokazany,
    required double predkoscZnacznika,
    required double cel,
    required double? poprzedniCel,
    required double predkoscCelu,
    required double sekund,
    required double dlugoscTrasy,
    required Podazanie parametry,
  }) {
    final p = parametry, v0 = predkoscZnacznika, dt = sekund;
    final c = math.min(cel, dlugoscTrasy);
    var vt = predkoscCelu;
    if (poprzedniCel != null && dt > 0 && dt <= 3) {
      vt += (math.max(0.0, c - poprzedniCel) / dt - vt) *
          (1 - math.pow(1 - p.wygladzanie, dt).toDouble());
    }
    final s = pokazany;
    if (s == null || (c - s).abs() > p.progPrzestawienia || dt > 3) {
      return (postep: c, predkosc: vt, predkoscCelu: vt);
    }
    if (dt <= 0) return (postep: s, predkosc: v0, predkoscCelu: vt);
    var chciana = math.min(math.max(0.0, vt + (c - s) / p.czasKorekty), maksPredkoscZnacznika);
    if (c < s) chciana = math.min(chciana, math.max(0.0, vt * p.minTempo));
    final v = math.max(0.0, math.min(math.max(chciana, v0 - p.maksHamowanie * dt), v0 + p.maksPrzyspieszenie * dt));
    return (postep: math.min(s + v * dt, dlugoscTrasy), predkosc: v, predkoscCelu: vt);
  }
}

// MARK: - Wyuczony model położenia (ModelRuchu)
//
// Uczony na nagraniach przejazdów (telefon w pojeździe = prawdziwe położenie) skryptem
// Narzedzia/UczenieRuchu/ucz.py z repozytorium Swift. Przewiduje, ile metrów wzdłuż trasy pojazd przejechał
// od ostatniej pozycji z ZTP – z tego, co aplikacja wie w tej chwili (CechyRuchu). Na mapie zastępuje
// RuchPojazdu dopiero, gdy skrypt uzna go za wyraźnie lepszy ("aktywny": true) – plik assets/model_ruchu.json.

/// Jedno drzewo decyzyjne (węzły w tablicach; liść – wartość dodawana do wyniku).
class Drzewo {
  Drzewo.zJson(Map<String, dynamic> j)
      : cecha = [for (final x in j['cecha'] as List) (x as num).toInt()],
        prog = [for (final x in j['prog'] as List) (x as num).toDouble()],
        lewy = [for (final x in j['lewy'] as List) (x as num).toInt()],
        prawy = [for (final x in j['prawy'] as List) (x as num).toInt()],
        wartosc = [for (final x in j['wartosc'] as List) (x as num).toDouble()],
        lisc = [for (final x in j['lisc'] as List) x as bool];

  final List<int> cecha;
  final List<double> prog;
  final List<int> lewy;
  final List<int> prawy;
  final List<double> wartosc;
  final List<bool> lisc;
}

/// Jak znacznik podąża za przewidywanym położeniem (RuchPojazdu.krokZaCelem) – dobrane przez skrypt.
class Podazanie {
  Podazanie.zJson(Map<String, dynamic> j)
      : wygladzanie = (j['wygladzanie'] as num).toDouble(),
        czasKorekty = (j['czasKorekty'] as num).toDouble(),
        minTempo = (j['minTempo'] as num).toDouble(),
        maksPrzyspieszenie = (j['maksPrzyspieszenie'] as num).toDouble(),
        maksHamowanie = (j['maksHamowanie'] as num).toDouble(),
        progPrzestawienia = (j['progPrzestawienia'] as num).toDouble();

  final double wygladzanie;
  final double czasKorekty;
  final double minTempo;
  final double maksPrzyspieszenie;
  final double maksHamowanie;
  final double progPrzestawienia;
}

class ModelRuchu {
  ModelRuchu.zJson(Map<String, dynamic> j)
      : wersja = j['wersja'] as String,
        aktywny = j['aktywny'] as bool,
        cechy = [for (final x in j['cechy'] as List) x as String],
        bazowa = (j['bazowa'] as num).toDouble(),
        drzewa = [for (final d in j['drzewa'] as List) Drzewo.zJson(d as Map<String, dynamic>)],
        podazanie = Podazanie.zJson(j['podazanie'] as Map<String, dynamic>);

  final String wersja;

  /// true = pokazywany na mapie zamiast RuchPojazdu (ustawia ucz.py --wlacz, gdy spełnia kryteria).
  final bool aktywny;

  /// Nazwy cech w kolejności, w jakiej używają ich drzewa (CechyRuchu).
  final List<String> cechy;
  final double bazowa;
  final List<Drzewo> drzewa;
  final Podazanie podazanie;

  /// Metry od ostatniej pozycji ZTP (≥ 0). null – brak którejś cechy.
  double? przewiduj(Map<String, double> wartosci) {
    final x = <double>[];
    for (final nazwa in cechy) {
      final v = wartosci[nazwa];
      if (v == null) return null;
      x.add(v);
    }
    var wynik = bazowa;
    for (final d in drzewa) {
      var i = 0;
      while (!d.lisc[i]) {
        i = x[d.cecha[i]] <= d.prog[i] ? d.lewy[i] : d.prawy[i];
      }
      wynik += d.wartosc[i];
    }
    return math.max(0.0, wynik);
  }
}

/// Cechy, z których model przewiduje położenie – dokładnie tak jak `cechy()` w Narzedzia/UczenieRuchu/ucz.py.
class CechyRuchu {
  /// - odczyty: nowe pozycje pojazdu (bez powtórzeń), rosnąco; potrzeba co najmniej trzech.
  /// - miejsceOd/miejsceDo: od kiedy do kiedy ZTP podaje ostatnią pozycję.
  /// - przystanki: postęp (m) przystanków kierunku wzdłuż trasy, rosnąco.
  static Map<String, double>? policz({
    required List<OdczytGPS> odczyty,
    required DateTime miejsceOd,
    required DateTime miejsceDo,
    required DateTime teraz,
    required List<double> przystanki,
  }) {
    if (odczyty.length < 3) return null;
    double sek(DateTime a, DateTime b) => a.difference(b).inMilliseconds / 1000;
    final n = odczyty.length;
    final ostatni = odczyty[n - 1], drugi = odczyty[n - 2], trzeci = odczyty[n - 3];
    double odcinek(OdczytGPS a, OdczytGPS b) =>
        math.min(math.max((b.postep - a.postep) / math.max(sek(b.czas, a.czas), 1.0), -5.0), 25.0);
    final wOknie = odczyty.where((o) => sek(ostatni.czas, o.czas) <= 150).toList();
    final pierwszy = wOknie.length >= 2 ? wOknie.first : drugi;
    final v150 = math.min(
        math.max((ostatni.postep - pierwszy.postep) / math.max(sek(ostatni.czas, pierwszy.czas), 1.0), 0.0), 20.0);
    final s0 = ostatni.postep;
    double? nastepny;
    for (final p in przystanki) {
      if (p > s0 + 10) {
        nastepny = p;
        break;
      }
    }
    double? poprzedni;
    for (final p in przystanki) {
      if (p <= s0 + 10) poprzedni = p;
    }
    return {
      'h': sek(teraz, ostatni.czas),
      'v1': odcinek(drugi, ostatni),
      'v2': odcinek(trzeci, drugi),
      'v150': v150,
      'dt1': sek(ostatni.czas, drugi.czas),
      'stoi_od': sek(miejsceDo, miejsceOd),
      'd_nast': nastepny == null ? 600 : math.min(nastepny - s0, 600.0),
      'd_pop': poprzedni == null ? 600 : math.min(s0 - poprzedni, 600.0),
    };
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
