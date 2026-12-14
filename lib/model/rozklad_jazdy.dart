// Rozkład jazdy ZTP Kraków (dane GTFS: gtfs.ztp.krakow.pl, licencja CC BY 4.0).
// Same struktury danych – pobieranie i parsowanie jest w baza/ztp.dart.

/// Tramwaje i autobusy ZTP publikuje w osobnych paczkach GTFS.
enum RodzajPojazdu {
  tramwaj('Tramwaje'),
  autobus('Autobusy');

  const RodzajPojazdu(this.rawValue);
  final String rawValue;

  String get nazwa => rawValue;

  /// Litera w nazwie pliku: GTFS_KRK_T.zip / GTFS_KRK_A.zip.
  String get literaPliku => switch (this) {
        RodzajPojazdu.tramwaj => 'T',
        RodzajPojazdu.autobus => 'A',
      };
}

class Wspolrzedna {
  const Wspolrzedna({required this.szerokosc, required this.dlugosc});

  final double szerokosc;
  final double dlugosc;

  @override
  bool operator ==(Object other) =>
      other is Wspolrzedna && other.szerokosc == szerokosc && other.dlugosc == dlugosc;

  @override
  int get hashCode => Object.hash(szerokosc, dlugosc);
}

/// Jeden słupek przystankowy (każdy kierunek ma swój, np. „Rondo Mogilskie 01”).
class PrzystanekZTP {
  const PrzystanekZTP({
    required this.id,
    required this.nazwa,
    required this.numerSlupka,
    required this.polozenie,
  });

  final String id; // stop_id z GTFS
  final String nazwa;
  final String numerSlupka; // stop_desc, np. "01"
  final Wspolrzedna polozenie;

  @override
  bool operator ==(Object other) => other is PrzystanekZTP && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => '$nazwa $numerSlupka';
}

/// Jeden kierunek linii: kolejne przystanki i kształt trasy do narysowania na mapie.
class KierunekLinii {
  const KierunekLinii({
    required this.id,
    required this.cel,
    required this.przystanki,
    required this.trasa,
  });

  final String id; // "routeId|direction_id"
  final String cel; // najczęstszy trip_headsign, np. "Kurdwanów P+R"
  final List<PrzystanekZTP> przystanki;
  final List<Wspolrzedna> trasa;

  String get poczatek => przystanki.isEmpty ? '' : przystanki.first.nazwa;

  @override
  bool operator ==(Object other) => other is KierunekLinii && other.id == id;

  @override
  int get hashCode => id.hashCode;

  /// Słupek w tym kierunku odpowiadający przystankowi z drugiego kierunku:
  /// ta sama nazwa (najbliższy), a jak nie ma – po prostu najbliższy.
  PrzystanekZTP odpowiednik(PrzystanekZTP p) {
    double odleglosc(PrzystanekZTP a) {
      final ds = a.polozenie.szerokosc - p.polozenie.szerokosc;
      final dd = (a.polozenie.dlugosc - p.polozenie.dlugosc) * 0.64; // cos(50°)
      return ds * ds + dd * dd;
    }

    final kandydaci = przystanki.where((x) => x.nazwa == p.nazwa).toList();
    final zbior = kandydaci.isEmpty ? przystanki : kandydaci;
    if (zbior.isEmpty) return p;
    return zbior.reduce((a, b) => odleglosc(a) <= odleglosc(b) ? a : b);
  }
}

class LiniaZTP {
  const LiniaZTP({
    required this.id,
    required this.numer,
    required this.rodzaj,
    required this.kierunki,
  });

  final String id; // route_id
  final String numer; // "52", "503", "N1"…
  final RodzajPojazdu rodzaj;
  final List<KierunekLinii> kierunki;

  /// Linie nocne (6xx autobusy, 6x tramwaje) – inny kolor kafelka.
  bool get jestNocna =>
      (rodzaj == RodzajPojazdu.autobus && numer.length == 3 && numer.startsWith('6')) ||
      (rodzaj == RodzajPojazdu.tramwaj && numer.length == 2 && numer.startsWith('6'));

  @override
  bool operator ==(Object other) => other is LiniaZTP && other.id == id && other.rodzaj == rodzaj;

  @override
  int get hashCode => Object.hash(id, rodzaj);

  @override
  String toString() => '${rodzaj == RodzajPojazdu.tramwaj ? 'Tramwaj' : 'Autobus'} $numer';

  /// Przystanek, z którego pokazujemy odjazdy ulubionej linii (lista „Moje linie”):
  /// pierwszy przystanek linii, którego nazwa jest w `preferowane` (np. „skąd” z ulubionych połączeń),
  /// a gdy takiego nie ma – pierwszy przystanek pierwszego kierunku.
  ({KierunekLinii kierunek, PrzystanekZTP przystanek})? przystanekStartowy([Set<String> preferowane = const {}]) {
    for (final k in kierunki) {
      // na ostatnim przystanku kierunku się nie odjeżdża
      for (var i = 0; i < k.przystanki.length - 1; i++) {
        if (preferowane.contains(k.przystanki[i].nazwa)) return (kierunek: k, przystanek: k.przystanki[i]);
      }
    }
    if (kierunki.isEmpty || kierunki.first.przystanki.isEmpty) return null;
    return (kierunek: kierunki.first, przystanek: kierunki.first.przystanki.first);
  }

  /// Sortowanie jak w rozkładzie: 1, 2, … 10, 52, 102 (liczbowo), potem reszta.
  static int porownaj(LiniaZTP a, LiniaZTP b) {
    final x = int.tryParse(a.numer), y = int.tryParse(b.numer);
    if (x != null && y != null) return x.compareTo(y);
    if (x != null) return -1;
    if (y != null) return 1;
    return a.numer.compareTo(b.numer);
  }
}

/// Jeden przystanek w przebiegu kursu (karta pojazdu): kiedy według rozkładu i kiedy przewidujemy przyjazd.
class PostojKursu {
  const PostojKursu({required this.nazwa, required this.planowo, required this.przewidywany});

  final String nazwa;
  final DateTime planowo;
  final DateTime przewidywany;

  /// Opóźnienie na tym przystanku w pełnych minutach (ujemne = przed czasem).
  int get opoznienieMinuty => przewidywany.difference(planowo).inSeconds ~/ 60;

  /// Pojazd już tu był (z zapasem 30 s na postój).
  bool minal(DateTime teraz) => przewidywany.isBefore(teraz.subtract(const Duration(seconds: 30)));

  /// Przystanki jeszcze przed pojazdem.
  static List<PostojKursu> nastepne(List<PostojKursu> przebieg, DateTime teraz) =>
      przebieg.where((p) => !p.minal(teraz)).toList();
}

/// Jeden odjazd z przystanku.
class Odjazd {
  const Odjazd({this.kurs, required this.minuty, required this.czas, required this.cel});

  final String? kurs;

  /// Minuty od północy dnia rozkładowego (GTFS pozwala na > 24:00, np. 24:35).
  final int minuty;
  final DateTime czas;

  /// Cel tego kursu – bywa inny niż kierunek (np. zjazd do zajezdni).
  final String cel;

  String get id => '${czas.millisecondsSinceEpoch}|${kurs ?? cel}';

  /// Godzina na tablicy (0–23, także dla kursów po północy).
  int get godzina => (minuty ~/ 60) % 24;
  int get minuta => minuty % 60;
  String get tekst => '${godzina.toString().padLeft(2, '0')}:${minuta.toString().padLeft(2, '0')}';

  /// Ile minut zostało do odjazdu (0 = odjeżdża teraz).
  int zaIleMinut(DateTime teraz) {
    final m = czas.difference(teraz).inSeconds / 60;
    return m <= 0 ? 0 : m.floor();
  }
}

/// Odjazdy pogrupowane po godzinie rozkładowej (24, 25… = kursy po północy, na końcu).
List<({int godzina, List<Odjazd> odjazdy})> wedlugGodzin(List<Odjazd> lista) {
  final wynik = <({int godzina, List<Odjazd> odjazdy})>[];
  for (final o in lista) {
    final g = o.minuty ~/ 60;
    if (wynik.isNotEmpty && wynik.last.godzina == g) {
      wynik.last.odjazdy.add(o);
    } else {
      wynik.add((godzina: g, odjazdy: [o]));
    }
  }
  return wynik;
}

int _minutyMiedzy(DateTime od, DateTime d) => (d.difference(od).inSeconds / 60).round();

int _zaIleMinut(DateTime czas, DateTime teraz) {
  final m = czas.difference(teraz).inSeconds / 60;
  return m <= 0 ? 0 : m.floor();
}

/// Jeden odjazd na trasie połączenia „skąd → dokąd” (ulubione połączenia).
/// Tramwaje i autobusy mieszają się na jednej liście – stąd `rodzaj` przy każdym odjeździe.
class OdjazdPolaczenia {
  const OdjazdPolaczenia({
    required this.id,
    required this.numerLinii,
    required this.rodzaj,
    required this.kierunekId,
    required this.cel,
    required this.slupek,
    required this.odjazd,
    this.przyjazd,
  });

  final String id; // paczka | kurs | dzień rozkładowy | słupek
  final String numerLinii;
  final RodzajPojazdu rodzaj;
  final String kierunekId;
  final String cel; // cel tego kursu (trip_headsign)
  final PrzystanekZTP slupek; // z którego słupka przystanku „skąd” odjeżdża
  final DateTime odjazd; // planowo z przystanku „skąd”
  final DateTime? przyjazd; // planowo na przystanek „dokąd”

  bool get tramwaj => rodzaj == RodzajPojazdu.tramwaj;

  /// Czas jazdy w minutach (z rozkładu tego kursu).
  int? get minutyJazdy {
    final p = przyjazd;
    if (p == null) return null;
    final m = _minutyMiedzy(odjazd, p);
    return m < 0 ? 0 : m;
  }

  /// Ile minut zostało do odjazdu (0 = odjeżdża teraz).
  int zaIleMinut(DateTime teraz) => _zaIleMinut(odjazd, teraz);

  @override
  bool operator ==(Object other) => other is OdjazdPolaczenia && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

// MARK: - Podróże z przesiadkami (planer jak w Jakdojade)
//
// Wynik planera (baza/planer_podrozy.dart): podróż to kolejne odcinki – przejazdy tramwajem/autobusem
// i ewentualne przejścia piesze między słupkami przy przesiadce. Godziny z rozkładu planowego ZTP.

/// Przystanek pośredni przejazdu (lista „przez” w szczegółach podróży).
class PostojPosredni {
  const PostojPosredni({this.polozenie, required this.nazwa, required this.numerSlupka, required this.czas});

  final Wspolrzedna? polozenie;
  final String nazwa;
  final String numerSlupka;
  final DateTime czas;
}

/// Jeden przejazd jednym kursem: wsiadamy na słupku `skad`, wysiadamy na `dokad`.
class PrzejazdOdcinek {
  const PrzejazdOdcinek({
    this.kurs,
    required this.numerLinii,
    required this.rodzaj,
    required this.cel,
    required this.kierunekId,
    required this.skad,
    required this.dokad,
    required this.odjazd,
    required this.przyjazd,
    required this.posrednie,
  });

  final String? kurs;
  final String numerLinii;
  final RodzajPojazdu rodzaj;
  final String cel; // cel tego kursu (trip_headsign)
  final String kierunekId;
  final PrzystanekZTP skad;
  final PrzystanekZTP dokad;
  final DateTime odjazd;
  final DateTime przyjazd;

  /// Przystanki między `skad` a `dokad` (bez nich samych).
  final List<PostojPosredni> posrednie;

  bool get tramwaj => rodzaj == RodzajPojazdu.tramwaj;
  int get minuty {
    final m = _minutyMiedzy(odjazd, przyjazd);
    return m < 0 ? 0 : m;
  }

  /// Ile przystanków dalej wysiadamy (1 = następny).
  int get liczbaPrzystankow => posrednie.length + 1;
}

/// Przejście piesze między słupkami przy przesiadce.
class PrzejscieOdcinek {
  const PrzejscieOdcinek({required this.skad, required this.dokad, required this.metry, required this.minuty});

  final PrzystanekZTP skad;
  final PrzystanekZTP dokad;
  final int metry; // w linii prostej
  final int minuty; // czas przejścia liczony przez planer (z zapasem na przesiadkę)
}

/// Odcinek podróży: przejazd albo przejście piesze.
sealed class OdcinekPodrozy {
  const OdcinekPodrozy();
}

class OdcinekPrzejazd extends OdcinekPodrozy {
  const OdcinekPrzejazd(this.przejazd);
  final PrzejazdOdcinek przejazd;
}

class OdcinekPrzejscie extends OdcinekPodrozy {
  const OdcinekPrzejscie(this.przejscie);
  final PrzejscieOdcinek przejscie;
}

/// Podróż „skąd → dokąd”: 1–3 przejazdy, między nimi najwyżej jedno przejście piesze.
class PodrozZTP {
  PodrozZTP(this.odcinki);

  final List<OdcinekPodrozy> odcinki;

  /// Najszybsza z wyznaczonych (najkrótszy czas od odjazdu do przyjazdu).
  bool najszybsza = false;

  /// Najmniej przesiadek spośród wyznaczonych (oznaczamy tylko, gdy są podróże z większą liczbą).
  bool najmniejPrzesiadek = false;

  List<PrzejazdOdcinek> get przejazdy => [
        for (final o in odcinki)
          if (o is OdcinekPrzejazd) o.przejazd
      ];
  List<PrzejscieOdcinek> get przejscia => [
        for (final o in odcinki)
          if (o is OdcinekPrzejscie) o.przejscie
      ];

  static final _dawno = DateTime.fromMillisecondsSinceEpoch(0);

  /// Odjazd z przystanku początkowego i przyjazd na docelowy (planowo).
  DateTime get odjazd {
    final p = przejazdy;
    return p.isEmpty ? _dawno : p.first.odjazd;
  }

  DateTime get przyjazd {
    final p = przejazdy;
    return p.isEmpty ? _dawno : p.last.przyjazd;
  }

  int get liczbaPrzesiadek => przejazdy.length <= 1 ? 0 : przejazdy.length - 1;

  /// Cała podróż w minutach (od odjazdu do przyjazdu, z przesiadkami).
  int get minutyCalkowite {
    final m = _minutyMiedzy(odjazd, przyjazd);
    return m < 0 ? 0 : m;
  }

  /// Suma minut w pojazdach.
  int get minutyJazdy => przejazdy.fold(0, (s, p) => s + p.minuty);
  int get minutyPieszo => przejscia.fold(0, (s, p) => s + p.minuty);
  List<String> get numeryLinii => przejazdy.map((p) => p.numerLinii).toList();

  /// "18 › 124" – do wiersza ulubionych.
  String get opisLinii => numeryLinii.join(' › ');

  /// Rodzaj pojazdu, jeśli cała podróż jest jednym rodzajem (null – tramwaj i autobus).
  RodzajPojazdu? get jedenRodzaj {
    final r = przejazdy.map((p) => p.rodzaj).toSet();
    return r.length == 1 ? r.first : null;
  }

  /// Czas oczekiwania przed przejazdem nr `i` (od przyjazdu poprzedniego + przejścia), w minutach.
  int oczekiwanie(int i) {
    final p = przejazdy;
    if (i <= 0 || i >= p.length) return 0;
    var gotowy = p[i - 1].przyjazd;
    // przejście (jeśli jest) leży w `odcinki` między tymi przejazdami
    var nrPrzejazdu = -1;
    for (final o in odcinki) {
      switch (o) {
        case OdcinekPrzejazd():
          nrPrzejazdu += 1;
        case OdcinekPrzejscie(:final przejscie) when nrPrzejazdu == i - 1:
          gotowy = gotowy.add(Duration(minutes: przejscie.minuty));
        default:
          break;
      }
    }
    final m = _minutyMiedzy(gotowy, p[i].odjazd);
    return m < 0 ? 0 : m;
  }

  String get id => przejazdy
      .map((p) =>
          '${p.rodzaj.literaPliku}${p.numerLinii}@${p.skad.id}>${p.dokad.id}@${p.odjazd.millisecondsSinceEpoch ~/ 1000}')
      .join('|');

  /// Ile minut zostało do odjazdu (0 = odjeżdża teraz).
  int zaIleMinut(DateTime teraz) => _zaIleMinut(odjazd, teraz);

  /// Ile minut dodatkowa przesiadka musi dać, żeby ją pokazać (jak w planerach podróży).
  static const zyskZaPrzesiadke = Duration(minutes: 5);

  /// Ile minut wcześniejszy odjazd nie jest osobną opcją, gdy daje to samo albo gorzej.
  static const tolerancjaOdjazdu = Duration(minutes: 3);

  /// Praktycznie zbędna: jest podróż z mniejszą liczbą przesiadek, która odjeżdża najwyżej 3 min wcześniej
  /// (albo później) i przyjeżdża najwyżej 5 min później. Ścisły Pareto zostawiałby np. „minutę wcześniej,
  /// ale z dodatkową przesiadką” – na ruchliwych trasach to dziesiątki kart.
  bool zbedna(PodrozZTP inna) =>
      inna.liczbaPrzesiadek < liczbaPrzesiadek &&
      !inna.odjazd.isBefore(odjazd.subtract(tolerancjaOdjazdu)) &&
      !inna.przyjazd.isAfter(przyjazd.add(zyskZaPrzesiadke));

  /// Usuwa podróże zbędne (patrz `zbedna`), zostawiając zawsze najszybszą.
  static List<PodrozZTP> odsiej(List<PodrozZTP> podroze) {
    PodrozZTP? najszybsza;
    for (final p in podroze) {
      if (najszybsza == null ||
          p.minutyCalkowite < najszybsza.minutyCalkowite ||
          (p.minutyCalkowite == najszybsza.minutyCalkowite && p.liczbaPrzesiadek < najszybsza.liczbaPrzesiadek)) {
        najszybsza = p;
      }
    }
    return podroze
        .where((p) => p.id == najszybsza?.id || !podroze.any((q) => q.id != p.id && p.zbedna(q)))
        .toList();
  }

  bool zdominowana(PodrozZTP inna) =>
      !inna.odjazd.isBefore(odjazd) && !inna.przyjazd.isAfter(przyjazd) && inna.liczbaPrzesiadek <= liczbaPrzesiadek;

  /// Zostawia tylko podróże niezdominowane (bez powtórzeń), sortuje po odjeździe i oznacza
  /// najszybszą i tę z najmniejszą liczbą przesiadek.
  static List<PodrozZTP> wybierzNajlepsze(List<PodrozZTP> podroze) {
    // kolejność: lepsze najpierw, żeby z dwóch równych została pierwsza
    final posortowane = List.of(podroze)
      ..sort((a, b) {
        var c = a.przyjazd.compareTo(b.przyjazd);
        if (c != 0) return c;
        c = a.liczbaPrzesiadek.compareTo(b.liczbaPrzesiadek);
        if (c != 0) return c;
        c = b.odjazd.compareTo(a.odjazd);
        if (c != 0) return c;
        return a.minutyPieszo.compareTo(b.minutyPieszo);
      });
    var wynik = <PodrozZTP>[];
    for (final p in posortowane) {
      if (!wynik.any((w) => p.zdominowana(w))) wynik.add(p);
    }
    wynik = odsiej(wynik);
    wynik.sort((a, b) {
      var c = a.odjazd.compareTo(b.odjazd);
      if (c != 0) return c;
      c = a.przyjazd.compareTo(b.przyjazd);
      if (c != 0) return c;
      return a.liczbaPrzesiadek.compareTo(b.liczbaPrzesiadek);
    });
    if (wynik.length <= 1) return wynik;
    var iNaj = 0;
    for (var i = 1; i < wynik.length; i++) {
      final a = wynik[i], b = wynik[iNaj];
      final lepsza = a.minutyCalkowite != b.minutyCalkowite
          ? a.minutyCalkowite < b.minutyCalkowite
          : a.liczbaPrzesiadek != b.liczbaPrzesiadek
              ? a.liczbaPrzesiadek < b.liczbaPrzesiadek
              : a.odjazd.isBefore(b.odjazd);
      if (lepsza) iNaj = i;
    }
    wynik[iNaj].najszybsza = true;
    final najmniej = wynik.map((p) => p.liczbaPrzesiadek).reduce((a, b) => a < b ? a : b);
    if (wynik.any((p) => p.liczbaPrzesiadek > najmniej)) {
      int? iMin;
      for (var i = 0; i < wynik.length; i++) {
        if (wynik[i].liczbaPrzesiadek != najmniej) continue;
        if (iMin == null || wynik[i].przyjazd.isBefore(wynik[iMin].przyjazd)) iMin = i;
      }
      if (iMin != null) wynik[iMin].najmniejPrzesiadek = true;
    }
    return wynik;
  }
}
