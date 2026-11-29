// Pojazdy na mapie (dane ZTP) i położenie telefonu.
// Nie łączą się z resztą modelu.

import 'enumy.dart';

class Pojazd {
  const Pojazd({
    required this.id,
    required this.linia,
    required this.kierunek,
    required this.jestTramwajem,
    required this.szerokosc,
    required this.dlugosc,
  });

  final String id;
  final String linia;
  final String kierunek;
  final bool jestTramwajem;
  final double szerokosc;
  final double dlugosc;

  /// Interpolacja liniowa położenia: postep 0.0 = tu, 1.0 = cel.
  Pojazd przesunietyDo(Pojazd cel, double postep) => Pojazd(
        id: id,
        linia: linia,
        kierunek: kierunek,
        jestTramwajem: jestTramwajem,
        szerokosc: szerokosc + (cel.szerokosc - szerokosc) * postep,
        dlugosc: dlugosc + (cel.dlugosc - dlugosc) * postep,
      );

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
