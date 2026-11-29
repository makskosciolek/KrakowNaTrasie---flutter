// "Moje konto" w konsoli – ten sam układ rozwijanych sekcji co w konto_view.dart
// (1. Dane konta, 2. Moje zgłoszenia, 3. Aktywność). Zawartość sekcji różni się
// od aplikacji: konsola nie ma e-maila ani daty założenia konta (są tylko w bazie).

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../model/enumy.dart';
import '../model/powiadomienie.dart';
import '../model/uzytkownicy.dart';
import '../model/zgloszenie.dart';
import 'dane_testowe.dart';

String? czytajLinie() => stdin.readLineSync(encoding: utf8);

// MARK: - Statystyki liczone z obiektów modelu (w aplikacji liczy je baza)

class StatystykiKonta {
  StatystykiKonta(Uzytkownik uzytkownik, List<Zgloszenie> zgloszenia) {
    final mojeZgloszenia = zgloszenia.where((z) => identical(z.autor, uzytkownik)).toList();
    moje = mojeZgloszenia;
    aktywne = mojeZgloszenia.where((z) => z.jestAktywne).length;

    final typy = <TypUtrudnienia, int>{};
    for (final z in mojeZgloszenia) {
      typy[z.typ] = (typy[z.typ] ?? 0) + 1;
    }
    wgTypu = typy;

    var glosy = 0;
    var kom = 0;
    for (final z in zgloszenia) {
      glosy += z.glosy.where((g) => identical(g.autor, uzytkownik)).length;
      kom += z.komentarze.where((k) => identical(k.autor, uzytkownik)).length;
    }
    oddaneGlosy = glosy;
    komentarze = kom;

    potwierdzeniaMoich = mojeZgloszenia.fold(0, (suma, z) => suma + z.liczbaPotwierdzen);
    reputacja = uzytkownik is Zglaszajacy ? uzytkownik.reputacja : 0; // Pasażer nie ma reputacji
  }

  late final List<Zgloszenie> moje;
  late final int aktywne;
  late final Map<TypUtrudnienia, int> wgTypu;
  late final int oddaneGlosy;
  late final int komentarze;
  late final int potwierdzeniaMoich;
  late final int reputacja;
}

// MARK: - Rysowanie sekcji

String _wyrownaj(String tekst, int szerokosc) =>
    tekst + ' ' * max(0, szerokosc - tekst.runes.length);

/// Rozwijana sekcja: ▶ zwinięta, ▼ rozwinięta.
void _sekcja(int nr, String tytul,
    {required String podsumowanie,
    required bool rozwinieta,
    required List<(String, String)> wiersze,
    List<String> dodatkowe = const []}) {
  print('${rozwinieta ? "▼" : "▶"} $nr. ${_wyrownaj(tytul, 18)} $podsumowanie');
  if (!rozwinieta) return;
  for (final (etykieta, wartosc) in wiersze) {
    print('      ${_wyrownaj(etykieta, 24)}$wartosc');
  }
  for (final linia in dodatkowe) {
    print('      $linia');
  }
}

void _pokazPanel(Uzytkownik u, StatystykiKonta s, Set<int> rozwiniete) {
  print('''

══════════════════════════════════════════════
  MOJE KONTO – ${u.login}${u.jestZweryfikowany ? "  ✔ zweryfikowany" : ""}
══════════════════════════════════════════════''');

  _sekcja(1, 'Dane konta',
      podsumowanie: u.etykietaRoli(),
      rozwinieta: rozwiniete.contains(1),
      wiersze: [
        ('Login', u.login),
        ('Rola', u.etykietaRoli()),
        ('Zweryfikowany', u.jestZweryfikowany ? 'Tak' : 'Nie'),
        ('Waga głosu', '×${u.wagaGlosu()}'),
        ('Może zgłaszać', u.mozeZglaszac() ? 'Tak' : 'Nie'),
        ('Powiadomienia', '${u.powiadomienia.length} (nieprzeczytane: ${u.liczbaNieprzeczytanych})'),
      ]);

  final lista = s.moje.isEmpty ? ['(brak zgłoszeń)'] : ['Lista:'];
  for (final z in s.moje) {
    lista.add('  ${z.jestAktywne ? "●" : "○"} linia ${z.linia} – ${z.typ.nazwa} @ ${z.adres}');
  }
  final wiersze2 = <(String, String)>[
    ('Wszystkie', '${s.moje.length}'),
    ('Aktywne teraz', '${s.aktywne}'),
  ];
  for (final typ in TypUtrudnienia.values) {
    wiersze2.add(('  ${typ.nazwa}', '${s.wgTypu[typ] ?? 0}'));
  }
  _sekcja(2, 'Moje zgłoszenia',
      podsumowanie: '${s.moje.length}',
      rozwinieta: rozwiniete.contains(2),
      wiersze: wiersze2,
      dodatkowe: lista);

  _sekcja(3, 'Aktywność',
      podsumowanie: '${s.reputacja} pkt',
      rozwinieta: rozwiniete.contains(3),
      wiersze: [
        ('Oddane głosy', '${s.oddaneGlosy}'),
        ('Komentarze', '${s.komentarze}'),
        ('Potwierdzenia moich', '${s.potwierdzeniaMoich}'),
        ('Reputacja', '${s.reputacja} pkt'),
      ]);
}

// MARK: - Pętla ekranu konta

void ekranKonta(Uzytkownik u, DaneTestowe dane) {
  final rozwiniete = <int>{1}; // na start rozwinięte "Dane konta" (jak w aplikacji)

  while (true) {
    _pokazPanel(u, StatystykiKonta(u, dane.zgloszenia), rozwiniete);

    print('\n[1–3] rozwiń/zwiń sekcję   [4] dodaj zgłoszenie   [0] wyloguj');
    final wybor = czytajLinie()?.trim();
    if (wybor == null) return;

    switch (wybor) {
      case '0':
        print('Wylogowano.');
        return;
      case '1':
      case '2':
      case '3':
        final nr = int.parse(wybor);
        if (rozwiniete.contains(nr)) {
          rozwiniete.remove(nr);
        } else {
          rozwiniete.add(nr);
        }
      case '4':
        _dodajZgloszenie(u, dane);
        rozwiniete.add(2); // pokaż od razu zaktualizowane zgłoszenia
      default:
        print('Nieznana opcja.');
    }
  }
}

// MARK: - Dodawanie zgłoszenia (jak NoweZgloszenieView, tylko w konsoli)

String _noweId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final s = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-'
          '${s.substring(16, 20)}-${s.substring(20)}'
      .toUpperCase();
}

void _dodajZgloszenie(Uzytkownik u, DaneTestowe dane) {
  if (!u.mozeZglaszac()) {
    print('Rola ${u.etykietaRoli()} nie może dodawać zgłoszeń.');
    return;
  }
  print('Numer linii:');
  final linia = czytajLinie()?.trim();
  if (linia == null || linia.isEmpty) {
    print('Anulowano – nie podano linii.');
    return;
  }
  print('Typ: 1 – Awaria, 2 – Opóźnienie, 3 – Objazd');
  final t = czytajLinie();
  final n = t == null ? null : int.tryParse(t.trim());
  if (n == null || n < 1 || n > 3) {
    print('Anulowano – zły typ.');
    return;
  }
  print('Adres / przystanek:');
  final adres = czytajLinie() ?? '';
  print('Opis:');
  final opis = czytajLinie() ?? '';

  final z = Zgloszenie(
      id: _noweId(),
      linia: linia,
      typ: TypUtrudnienia.values[n - 1],
      opis: opis,
      adres: adres,
      szerokosc: 50.0614,
      dlugosc: 19.9366,
      zrodlo: ZrodloZgloszenia.spolecznosc,
      autor: u);
  dane.zgloszenia.add(z);
  print('Dodano: $z');
}

// MARK: - Logowanie i rejestracja

void logowanie(DaneTestowe dane) {
  print('\nKonta testowe:  kierowca / Kierowca123   zglaszajacy / Zglaszajacy123');
  print('Login:');
  final login = czytajLinie();
  if (login == null) return;
  print('Hasło:');
  final haslo = czytajLinie();
  if (haslo == null) return;

  try {
    final u = dane.rejestr.zaloguj(login: login, haslo: haslo);
    print('Zalogowano jako $u.');
    ekranKonta(u, dane);
  } on BladModelu catch (error) {
    print('Błąd: ${error.localizedDescription}');
  }
}

void rejestracja(DaneTestowe dane) {
  print('\nNowy login (3–20 znaków, litery, cyfry, _):');
  final login = czytajLinie();
  if (login == null) return;
  print('Hasło (min. 8 znaków, cyfra i wielka litera):');
  final haslo = czytajLinie();
  if (haslo == null) return;
  print('Powtórz hasło:');
  final powtorzone = czytajLinie();
  if (powtorzone == null) return;

  try {
    final nowy =
        dane.rejestr.zarejestruj(login: login, haslo: haslo, powtorzoneHaslo: powtorzone);
    nowy.dodajPowiadomienie(
        Powiadomienie(tresc: 'Witaj w Kraków na Trasie! Twoje konto zostało utworzone.'));
    print('Konto utworzone: $nowy. Możesz się zalogować.');
  } on BladModelu catch (error) {
    print('Błąd: ${error.localizedDescription}');
  }
}
