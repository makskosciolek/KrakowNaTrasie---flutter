// Filtrowanie i sortowanie tablicy alertów (TablicaAlertowView).

import 'enumy.dart';
import 'zgloszenie.dart';

/// Kolejność zgłoszeń na tablicy.
enum SortowanieZgloszen {
  najnowsze('Najnowsze'),
  najstarsze('Najstarsze'),
  wkrotceWygasaja('Wkrótce wygasają'),
  najwiecejPotwierdzen('Najwięcej potwierdzeń');

  const SortowanieZgloszen(this.nazwa);
  final String nazwa;
}

/// Kryteria tablicy: status, rodzaj, linia, źródło, weryfikacja + sortowanie.
class FiltrZgloszen {
  FiltrZgloszen({
    this.tylkoAktywne = true,
    this.typ,
    this.linia,
    this.zrodlo,
    this.tylkoZweryfikowane = false,
    this.sortowanie = SortowanieZgloszen.najnowsze,
  });

  bool tylkoAktywne;
  TypUtrudnienia? typ;
  String? linia;
  ZrodloZgloszenia? zrodlo;
  bool tylkoZweryfikowane;
  SortowanieZgloszen sortowanie;

  FiltrZgloszen kopia() => FiltrZgloszen(
        tylkoAktywne: tylkoAktywne,
        typ: typ,
        linia: linia,
        zrodlo: zrodlo,
        tylkoZweryfikowane: tylkoZweryfikowane,
        sortowanie: sortowanie,
      );

  /// Ile kryteriów zawęża listę (poza „aktywne/wszystkie” i sortowaniem) – do plakietki przy przycisku.
  int get liczbaKryteriow => [typ != null, linia != null, zrodlo != null, tylkoZweryfikowane].where((b) => b).length;

  void wyczysc() {
    typ = null;
    linia = null;
    zrodlo = null;
    tylkoZweryfikowane = false;
  }

  bool pasuje(Zgloszenie z) =>
      (!tylkoAktywne || z.jestAktywne) &&
      (typ == null || z.typ == typ) &&
      (linia == null || z.linia == linia) &&
      (zrodlo == null || z.zrodlo == zrodlo) &&
      (!tylkoZweryfikowane || z.jestZweryfikowane);

  List<Zgloszenie> zastosuj(List<Zgloszenie> zgloszenia) {
    final wynik = zgloszenia.where(pasuje).toList();
    switch (sortowanie) {
      case SortowanieZgloszen.najnowsze:
        wynik.sort((a, b) => b.dataDodania.compareTo(a.dataDodania));
      case SortowanieZgloszen.najstarsze:
        wynik.sort((a, b) => a.dataDodania.compareTo(b.dataDodania));
      case SortowanieZgloszen.wkrotceWygasaja:
        wynik.sort((a, b) => a.wygasaO.compareTo(b.wygasaO));
      case SortowanieZgloszen.najwiecejPotwierdzen:
        wynik.sort((a, b) {
          final x = a.liczbaPotwierdzen - a.liczbaPodwazen, y = b.liczbaPotwierdzen - b.liczbaPodwazen;
          if (x != y) return y.compareTo(x);
          return b.dataDodania.compareTo(a.dataDodania);
        });
    }
    return wynik;
  }

  /// Linie występujące w zgłoszeniach – do wyboru w filtrze (liczbowo: 4, 52, 139).
  static List<String> linie(List<Zgloszenie> zgloszenia) {
    final l = zgloszenia.map((z) => z.linia).toSet().toList();
    l.sort((a, b) {
      final x = int.tryParse(a) ?? 1 << 30, y = int.tryParse(b) ?? 1 << 30;
      return x != y ? x.compareTo(y) : a.compareTo(b);
    });
    return l;
  }
}
