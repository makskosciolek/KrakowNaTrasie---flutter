// Dane testowe zamiast bazy Supabase – odpowiednik sql/03_konta_testowe.sql.

import '../model/enumy.dart';
import '../model/powiadomienie.dart';
import '../model/rejestr_uzytkownikow.dart';
import '../model/uzytkownicy.dart';
import '../model/zgloszenie.dart';

class DaneTestowe {
  DaneTestowe() {
    // --- konta testowe (te same loginy i hasła co w bazie) ---
    final kierowca = Kierowca(login: 'kierowca', haslo: 'Kierowca123');
    final zglaszajacy = Zglaszajacy(login: 'zglaszajacy', haslo: 'Zglaszajacy123');
    zglaszajacy.ustawReputacje(3); // jak w sql/03
    rejestr.dodaj(kierowca);
    rejestr.dodaj(zglaszajacy);

    kierowca.dodajPowiadomienie(
        Powiadomienie(tresc: 'Witaj w Kraków na Trasie! Twoje konto zostało utworzone.'));
    zglaszajacy.dodajPowiadomienie(
        Powiadomienie(tresc: 'Witaj w Kraków na Trasie! Twoje konto zostało utworzone.'));
    zglaszajacy.dodajPowiadomienie(
        Powiadomienie(tresc: 'Twoje zgłoszenie na linii 52 zostało potwierdzone.'));

    // --- zgłoszenia ---
    final teraz = DateTime.now();
    final z1 = Zgloszenie(
        id: '1',
        linia: '52',
        typ: TypUtrudnienia.awaria,
        opis: 'Tramwaj stoi, zerwana sieć trakcyjna',
        adres: 'Rondo Mogilskie',
        szerokosc: 50.0654,
        dlugosc: 19.9604,
        zrodlo: ZrodloZgloszenia.spolecznosc,
        autor: zglaszajacy,
        dataDodania: teraz.subtract(const Duration(minutes: 15)));
    final z2 = Zgloszenie(
        id: '2',
        linia: '18',
        typ: TypUtrudnienia.objazd,
        opis: 'Remont torowiska, tramwaje jadą przez Basztową',
        adres: 'Rondo Grunwaldzkie',
        szerokosc: 50.0478,
        dlugosc: 19.9301,
        zrodlo: ZrodloZgloszenia.spolecznosc,
        autor: kierowca,
        dataDodania: teraz.subtract(const Duration(minutes: 30)));
    final z3 = Zgloszenie(
        id: '3',
        linia: '4',
        typ: TypUtrudnienia.opoznienie,
        opis: 'Opóźnienie ok. 15 minut',
        adres: 'Dworzec Główny',
        szerokosc: 50.0677,
        dlugosc: 19.9474,
        zrodlo: ZrodloZgloszenia.spolecznosc,
        autor: zglaszajacy,
        dataDodania: teraz.subtract(const Duration(hours: 2))); // już wygasłe
    final z4 = Zgloszenie(
        id: '4',
        linia: '139',
        typ: TypUtrudnienia.awaria,
        opis: 'Zepsuty autobus na przystanku',
        adres: 'Plac Centralny',
        szerokosc: 50.0717,
        dlugosc: 20.0378,
        zrodlo: ZrodloZgloszenia.spolecznosc,
        autor: zglaszajacy,
        dataDodania: teraz.subtract(const Duration(minutes: 5)));
    final z5 = Zgloszenie(
        id: '5',
        linia: '50',
        typ: TypUtrudnienia.objazd,
        opis: 'Wypadek, objazd przez Lubicz',
        adres: 'Rondo Matecznego',
        szerokosc: 50.0365,
        dlugosc: 19.9406,
        zrodlo: ZrodloZgloszenia.ztp);

    // --- głosy i komentarze ---
    void sprobuj(void Function() f) {
      try {
        f();
      } catch (_) {}
    }

    sprobuj(() => z1.dodajGlos(Glos(autor: kierowca, typ: TypGlosu.potwierdzenie)));
    sprobuj(() => z4.dodajGlos(Glos(autor: kierowca, typ: TypGlosu.podwazenie)));
    sprobuj(() => z2.dodajGlos(Glos(autor: zglaszajacy, typ: TypGlosu.potwierdzenie)));
    sprobuj(() => z5.dodajGlos(Glos(autor: zglaszajacy, typ: TypGlosu.potwierdzenie)));
    sprobuj(() => z5.dodajGlos(Glos(autor: kierowca, typ: TypGlosu.potwierdzenie)));

    z1.dodajKomentarz(Komentarz(autor: kierowca, tresc: 'Potwierdzam, stoję za nim.'));
    z2.dodajKomentarz(Komentarz(autor: zglaszajacy, tresc: 'Objazd wydłuża trasę o ok. 10 minut.'));
    z5.dodajKomentarz(Komentarz(autor: zglaszajacy, tresc: 'Dzięki za info!'));

    zgloszenia = [z1, z2, z3, z4, z5];
  }

  final rejestr = RejestrUzytkownikow();
  List<Zgloszenie> zgloszenia = [];
}
