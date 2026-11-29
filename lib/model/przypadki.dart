//
//  przypadki.dart
//  Kraków na Trasie (Flutter)
//
//  Przepisane z Przypadki.swift (Krystian Długosz, 15/11/2026).
//  Wypisuje przypadki użycia modelu w konsoli przy wejściu na ekran startowy.
//

// ignore_for_file: avoid_print

import 'enumy.dart';
import 'formatowanie_daty.dart';
import 'osiagniecia.dart';
import 'powiadomienie.dart';
import 'uzytkownicy.dart';
import 'zgloszenie.dart';

void naglowek(String tytul) {
  print('\n $tytul');
}

void przypadkiEnumy() {
  naglowek('Enumy');

  // --- Przypadek 1 ---
  // Wypisz wszystkie TypUtrudnienia z nazwą
  for (final utrudnienie in TypUtrudnienia.values) {
    print(utrudnienie.nazwa);
  }

  // --- Przypadek 2 ---
  // switch po TypUtrudnienia → inny komunikat dla każdego typu
  for (final utrudnienie in TypUtrudnienia.values) {
    switch (utrudnienie) {
      case TypUtrudnienia.awaria:
        print('Awaria na lini');
      case TypUtrudnienia.wypadek:
        print('Wypadek – zablokowana trasa');
      case TypUtrudnienia.objazd:
        print('Objazd');
      case TypUtrudnienia.opoznienie:
        print('Opóźnienie na lini');
    }
  }

  // --- Przypadek 3 ---
  // Zamiana napisu na StatusZgloszenia
  const tekst = 'Aktywne';

  final status = StatusZgloszenia.zRawValue(tekst);
  if (status != null) {
    print('Zmieniono napis na: $status');
  } else {
    print('Nie ma statusu o nazwie: $tekst');
  }
}

void przypadkiPowiadomienia() {
  naglowek('Powiadomienie');

  final p = Powiadomienie(tresc: '...');

  print('Przeczytane ${p.przeczytane}');
  p.oznaczJakoPrzeczytane();
  print('Przeczytane ${p.przeczytane}');

  final p2 = Powiadomienie(tresc: 'Awaria tramwaju lini 7');
  print('${p2.tresc} ${dataICzas(p2.data)}');
}

void przypadkiUzytkownicy() {
  naglowek('Uzytkownicy');

  final zglaszajacy = Zglaszajacy(login: 'jan', haslo: 'Zglaszajacy123');
  print(zglaszajacy.sprawdzHaslo('eloelo'));
  print(zglaszajacy.sprawdzHaslo('Zglaszajacy123'));

  final List<Uzytkownik> lista = [
    Pasazer(login: 'ania', haslo: 'Haslo123'),
    Zglaszajacy(login: 'jan', haslo: 'Haslo123'),
    Kierowca(login: 'marek', haslo: 'Haslo123'),
  ];

  for (final u in lista) {
    print('${u.etykietaRoli()} ${u.wagaGlosu()}');
  }

  zglaszajacy.dodajPowiadomienie(Powiadomienie(tresc: 'Pierwsze'));
  zglaszajacy.dodajPowiadomienie(Powiadomienie(tresc: 'Drugie'));
  zglaszajacy.dodajPowiadomienie(Powiadomienie(tresc: 'Trzecie'));

  print(zglaszajacy.liczbaNieprzeczytanych);

  zglaszajacy.powiadomienia[1].oznaczJakoPrzeczytane();

  print(zglaszajacy.liczbaNieprzeczytanych);

  for (var i = 1; i <= 10; i++) {
    zglaszajacy.zwiekszReputacje();
  }
  final statystyki = StatystykiUzytkownika(reputacja: zglaszajacy.reputacja);

  final zaufany = Zaufany();

  print(zaufany.czySpelnione(statystyki));

  final List<Osiagniecie> osiagniecia = [
    PierwszeZgloszenie(),
    PiecZgloszen(),
    Zaufany(),
    AktywnyGlosujacy(),
  ];

  const staty = StatystykiUzytkownika(liczbaZgloszen: 5, liczbaGlosow: 2, reputacja: 10);

  for (final o in osiagniecia) {
    if (o.czySpelnione(staty)) {
      print(o.nazwa);
    }
  }
  // final zdobyte = osiagniecia.where((o) => o.czySpelnione(staty));
}

void przypadkiZgloszenia() {
  naglowek('Zgloszenia');

  final z = Zgloszenie(
      id: '1',
      linia: '7',
      typ: TypUtrudnienia.awaria,
      opis: 'Urwany słup',
      adres: 'Rondo Mogilskie',
      szerokosc: 50.06,
      dlugosc: 19.96,
      zrodlo: ZrodloZgloszenia.spolecznosc);

  print(z.jestAktywne);
  print(dataICzas(z.wygasaO));

  final zglaszajacy = Zglaszajacy(login: 'adam', haslo: 'Adam123456');
  final kierowca = Kierowca(login: 'kierowca', haslo: 'Kierowca123');
  final pasazer = Pasazer(login: 'pasazer', haslo: 'Pasazer123');

  final glosZglaszajacego = Glos(autor: zglaszajacy, typ: TypGlosu.potwierdzenie);
  final glosKierowcy = Glos(autor: kierowca, typ: TypGlosu.potwierdzenie);
  final glosPasazera = Glos(autor: pasazer, typ: TypGlosu.potwierdzenie);

  try {
    z.dodajGlos(glosZglaszajacego);
  } catch (_) {}
  try {
    z.dodajGlos(glosKierowcy);
  } catch (_) {}

  print(z.glosy);
  print(z.liczbaPotwierdzen);

  try {
    z.dodajGlos(glosZglaszajacego);
  } on BladModelu catch (error) {
    print(error.localizedDescription);
  }

  try {
    z.dodajGlos(glosPasazera);
  } on BladModelu catch (error) {
    print(error.localizedDescription);
  }

  final teraz = DateTime.now();
  final kom1 = Komentarz(
      autor: zglaszajacy, tresc: 'elo1', data: teraz.subtract(const Duration(seconds: 600)));
  final kom2 = Komentarz(
      autor: zglaszajacy, tresc: 'elo2', data: teraz.subtract(const Duration(seconds: 300)));
  final kom3 = Komentarz(autor: zglaszajacy, tresc: 'elo3', data: DateTime.now());
  final kom4 = Komentarz(
      autor: zglaszajacy, tresc: 'elo4', data: teraz.subtract(const Duration(seconds: 900)));

  z.dodajKomentarz(kom1);
  z.dodajKomentarz(kom2);
  z.dodajKomentarz(kom3);
  z.dodajKomentarz(kom4);

  print(z.komentarze);

  final posortowane = z.komentarze..sort((a, b) => b.data.compareTo(a.data));

  print(posortowane);
}
