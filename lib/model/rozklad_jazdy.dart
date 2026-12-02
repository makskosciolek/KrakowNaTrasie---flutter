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

  /// Sortowanie jak w rozkładzie: 1, 2, … 10, 52, 102 (liczbowo), potem reszta.
  static int porownaj(LiniaZTP a, LiniaZTP b) {
    final x = int.tryParse(a.numer), y = int.tryParse(b.numer);
    if (x != null && y != null) return x.compareTo(y);
    if (x != null) return -1;
    if (y != null) return 1;
    return a.numer.compareTo(b.numer);
  }
}

/// Jeden odjazd z przystanku.
class Odjazd {
  const Odjazd({required this.minuty, required this.czas, required this.cel});

  /// Minuty od północy dnia rozkładowego (GTFS pozwala na > 24:00, np. 24:35).
  final int minuty;
  final DateTime czas;

  /// Cel tego kursu – bywa inny niż kierunek (np. zjazd do zajezdni).
  final String cel;

  String get id => '${czas.millisecondsSinceEpoch}|$cel';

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
