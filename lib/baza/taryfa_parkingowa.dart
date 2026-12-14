// https://zdmk.krakow.pl/parkowanie/strefa-platnego-parkowania/informacje-ogolne-i-oplaty/

class TaryfaParkingowa {
  const TaryfaParkingowa({required this.strefa, required this.karta});

  final String strefa;
  final bool karta;

  /// Stawki za kolejne godziny (zł): 1., 2., 3. i każda następna.
  List<int> get stawki => switch ((strefa, karta)) {
        ('A', false) => const [9, 10, 11, 9],
        ('B', false) => const [8, 9, 10, 8],
        ('C', false) => const [7, 8, 9, 7],
        ('A', true) => const [6, 7, 8, 6],
        ('B', true) => const [5, 6, 7, 5],
        _ => const [4, 4, 4, 4],
      };

  // Algorytm Meeusa dla kalendarza gregoriańskiego.
  static DateTime _wielkanoc(int rok) {
    final a = rok % 19, b = rok ~/ 100, c = rok % 100;
    final f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - b ~/ 4 - g + 15) % 30;
    final l = (32 + 2 * (b % 4) + 2 * (c ~/ 4) - h - c % 4) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final n = h + l - 7 * m + 114;
    return DateTime(rok, n ~/ 31, n % 31 + 1);
  }

  /// Powód, dla którego tego dnia się nie płaci (null = dzień płatny).
  String? zwolnienie(DateTime data) {
    final rok = data.year, miesiac = data.month, dzien = data.day;
    final poczatek = DateTime(rok, miesiac, dzien);
    // różnica w dniach kalendarzowych (bez wpływu zmiany czasu)
    final odWielkanocy =
        (DateTime.utc(rok, miesiac, dzien).difference(_utc(_wielkanoc(rok))).inHours / 24).round();
    if (const [101, 106, 501, 503, 815, 1101, 1111, 1224, 1225, 1226].contains(miesiac * 100 + dzien) ||
        const [0, 1, 49, 60].contains(odWielkanocy)) {
      return 'Święto';
    }
    if (poczatek.weekday != DateTime.sunday) return null;
    if (strefa != 'A') return 'Niedziela';
    final dniWMiesiacu = DateTime(rok, miesiac + 1, 0).day;
    if (odWielkanocy == -7 ||
        (miesiac == 12 && dzien >= 3 && dzien <= 23) ||
        (const [1, 4, 6, 8].contains(miesiac) && dzien + 7 > dniWMiesiacu)) {
      return 'Niedziela handlowa';
    }
    return karta ? 'Niedziela z Kartą Krakowską' : null;
  }

  static DateTime _utc(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  /// Czy teraz się płaci i krótki opis (do kiedy / od kiedy).
  ({bool platne, String opis}) stan(DateTime teraz) {
    final godzina = teraz.hour;
    final powod = zwolnienie(teraz);
    if (powod == null && godzina >= 9 && godzina < 22) {
      final minuty = (22 - godzina) * 60 - teraz.minute;
      return (platne: true, opis: 'Do 22:00 · pozostało ${minuty ~/ 60} godz. ${minuty % 60} min');
    }
    var termin = 'dziś';
    if (godzina >= 22 || powod != null) {
      var data = DateTime(teraz.year, teraz.month, teraz.day);
      do {
        data = DateTime(data.year, data.month, data.day + 1);
      } while (zwolnienie(data) != null);
      termin = '${data.day}.${data.month.toString().padLeft(2, '0')}';
    }
    return (platne: false, opis: '${powod != null ? '$powod · ' : ''}Opłaty od $termin, 9:00');
  }
}
