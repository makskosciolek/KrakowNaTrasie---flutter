// Rozkład jazdy z otwartych danych ZTP Kraków (GTFS, https://gtfs.ztp.krakow.pl, CC BY 4.0).
//
// Aplikacja pobiera paczkę GTFS_KRK_T.zip (tramwaje) albo GTFS_KRK_A.zip (autobusy),
// rozpakowuje ją, czyta pliki CSV i buduje z nich linie, kierunki, trasy i odjazdy.
// ZIP trzymamy na dysku (nowa wersja sprawdzana na serwerze, podmiana także w trakcie dnia),
// gotowy rozkład – w pamięci.
//
// Wersja WWW: serwer ZTP nie pozwala przeglądarkom pobierać plików (brak CORS),
// więc paczki ZIP kopiuje na stronę GitHub Actions (folder ztp/), a dane na żywo
// idą przez funkcję „ztp” w Supabase (supabase/functions/ztp).

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../model/enumy.dart';
import '../model/rozklad_jazdy.dart';
import '../model/ulubione.dart' show KolumnaLinii;
import 'sekrety.dart';
import 'ztp_platforma.dart' as platforma;

// MARK: - Pobieranie i pamięć podręczna

class BazaZTP {
  static const adres = 'https://gtfs.ztp.krakow.pl';

  /// Gotowe rozkłady (żeby nie parsować drugi raz w tej samej sesji).
  static final Map<RodzajPojazdu, RozkladZTP> _gotowe = {};

  /// Trwające ładowania – dwa ekrany proszące naraz czekają na to samo.
  static final Map<RodzajPojazdu, Future<RozkladZTP>> _wTrakcie = {};

  /// Rozkład już wczytany (bez czekania) – null, jeśli jeszcze go nie ma.
  static RozkladZTP? gotowy(RodzajPojazdu rodzaj) => _gotowe[rodzaj];

  static Future<RozkladZTP> rozklad(RodzajPojazdu rodzaj) {
    final r = _gotowe[rodzaj];
    if (r != null) return Future.value(r);
    final trwa = _wTrakcie[rodzaj];
    if (trwa != null) return trwa;

    final zadanie = () async {
      try {
        final zip = await _pobierzZip(rodzaj);
        _znacznikGotowego[rodzaj] = await platforma.wczytajZnacznik(_nazwa(rodzaj));
        // parsowanie trwa kilka sekund – na komputerze w osobnym wątku (isolate)
        final gotowy = await platforma.zbudujRozklad(zip, rodzaj);
        _gotowe[rodzaj] = gotowy;
        _ostatnieSprawdzenie[rodzaj] = DateTime.now();
        return gotowy;
      } finally {
        _wTrakcie.remove(rodzaj);
      }
    }();
    _wTrakcie[rodzaj] = zadanie;
    return zadanie;
  }

  /// Tramwaje i autobusy naraz: każdy rozkład trafia do strumienia, gdy tylko jest gotowy
  /// (mała paczka tramwajów nie czeka na 20 MB autobusów). Błędy pomijamy – strumień się kończy.
  static Stream<RozkladZTP> kolejno() {
    final kontroler = StreamController<RozkladZTP>();
    var zostalo = RodzajPojazdu.values.length;
    for (final r in RodzajPojazdu.values) {
      rozklad(r).then((g) {
        if (!kontroler.isClosed) kontroler.add(g);
      }, onError: (_) {}).whenComplete(() {
        zostalo--;
        if (zostalo == 0) kontroler.close();
      });
    }
    return kontroler.stream;
  }

  /// Oba rozkłady (te, które udało się wczytać) – czeka na oba; tramwaje pierwsze.
  static Future<List<RozkladZTP>> wszystkie() async {
    final wynik = await kolejno().toList();
    return RozkladZTP.tramwajePierwsze(wynik);
  }

  /// Rozkłady już wczytane (bez czekania), tramwaje pierwsze.
  static List<RozkladZTP> gotowe() => [
        for (final r in RodzajPojazdu.values)
          if (_gotowe[r] != null) _gotowe[r]!
      ];

  static String _nazwa(RodzajPojazdu rodzaj) => 'GTFS_KRK_${rodzaj.literaPliku}.zip';

  /// Po tylu godzinach pobieramy nowy rozkład – w tle, a do tego czasu używamy zapisanego.
  static const odswiezanieZipGodzin = 24;

  /// Starszego niż tyle dni rozkładu nie pokazujemy – czekamy na nowy (chyba że serwer nie odpowiada).
  static const maksWiekZipDni = 7;

  // MARK: Nowa wersja rozkładu
  //
  // ZTP wydaje nowy rozkład także w środku dnia (np. 3.12 o 12:18), a identyfikatory kursów (trip_id)
  // w nowej wersji oznaczają co innego: „block_976_trip_8” to w starej paczce 76, w nowej 70.
  // Pojazdy na żywo zgłaszają już kursy z nowej wersji – ze starym rozkładem dostają złą linię i trasę
  // (albo „?”, gdy kursu w starej paczce nie ma). Dlatego pytamy serwer (HEAD, bez pobierania),
  // czy paczka się zmieniła: przy starcie i co 10 min, a od razu – gdy pojazdy zgłaszają nieznane kursy.
  // (W przeglądarce pytamy o kopię paczki na naszej stronie – GitHub Actions odświeża ją co kilka godzin.)

  /// Co ile sekund pytamy serwer o nową wersję rozkładu (gdy dane na żywo wyglądają dobrze).
  static const sprawdzanieWersjiCoSekund = 600;

  /// Gdy tyle (lub więcej) pojazdów z GPS zgłasza kurs, którego nie ma w rozkładzie – sprawdzamy od razu.
  static const progNieznanychKursow = 0.05;
  static final Map<RodzajPojazdu, DateTime> _ostatnieSprawdzenie = {};
  static final Set<RodzajPojazdu> _wymiana = {};

  /// Znacznik paczki, z której zbudowano rozkład w pamięci (paczka na dysku mogła się już zmienić w tle).
  static final Map<RodzajPojazdu, String?> _znacznikGotowego = {};

  /// Znacznik wersji paczki na serwerze (Last-Modified, a gdy go brak – ETag).
  static String? _znacznik(http.BaseResponse? odpowiedz) {
    if (odpowiedz == null || odpowiedz.statusCode != 200) return null;
    return odpowiedz.headers['last-modified'] ?? odpowiedz.headers['etag'];
  }

  /// Adres paczki; `swiezy` – z dopiskiem, żeby przeglądarka nie podała kopii ze swojej pamięci.
  static Uri _adresZip(RodzajPojazdu rodzaj, {bool swiezy = false}) {
    final u = _adresPliku(_nazwa(rodzaj));
    if (!kIsWeb || !swiezy) return u;
    return u.replace(queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'});
  }

  /// Znacznik paczki obecnie na serwerze; null – serwer nie odpowiedział w `limit` sekund.
  /// W przeglądarce: plik `.wersja` obok kopii paczki (skrót zawartości z web.yml) – Last-Modified i ETag
  /// GitHub Pages zmieniają się przy każdym wdrożeniu strony, także gdy paczka jest ta sama.
  static Future<String?> _znacznikNaSerwerze(RodzajPojazdu rodzaj, int limit) async {
    try {
      if (kIsWeb) {
        final u = _adresZip(rodzaj, swiezy: true);
        final odp = await http
            .get(u.replace(path: '${u.path}.wersja'))
            .timeout(Duration(seconds: limit));
        final tekst = odp.body.trim();
        return odp.statusCode == 200 && tekst.isNotEmpty && tekst.length <= 64 ? tekst : null;
      }
      final odp = await http.head(_adresZip(rodzaj, swiezy: true)).timeout(Duration(seconds: limit));
      return _znacznik(odp);
    } catch (_) {
      return null;
    }
  }

  /// Czy na serwerze jest inna paczka niż ta o znaczniku `mamy` (null – nie wiadomo, serwer nie odpowiada).
  static Future<bool?> _jestNowaWersja(RodzajPojazdu rodzaj, String? mamy, int limit) async {
    final naSerwerze = await _znacznikNaSerwerze(rodzaj, limit);
    if (naSerwerze == null) return null;
    return naSerwerze != mamy;
  }

  /// Wołane przy każdym pobraniu pojazdów: co 10 min (albo od razu, gdy `pilne`) sprawdza wersję
  /// i w razie potrzeby pobiera nową paczkę i podmienia gotowy rozkład. Nie blokuje – działa w tle.
  static void sprawdzWersje(RodzajPojazdu rodzaj, {bool pilne = false}) {
    if (_gotowe[rodzaj] == null || _wTrakcie[rodzaj] != null || _wymiana.contains(rodzaj)) return;
    final odstep = pilne ? 60 : sprawdzanieWersjiCoSekund; // pilne też nie częściej niż co minutę
    final o = _ostatnieSprawdzenie[rodzaj];
    if (o != null && DateTime.now().difference(o).inSeconds < odstep) return;
    _ostatnieSprawdzenie[rodzaj] = DateTime.now();
    _wymiana.add(rodzaj);
    () async {
      try {
        if (await _jestNowaWersja(rodzaj, _znacznikGotowego[rodzaj], 10) != true) return;
        final zip = await _pobierzZipZSerwera(rodzaj, swiezy: true);
        final nowy = await platforma.zbudujRozklad(zip, rodzaj);
        _gotowe[rodzaj] = nowy;
        _znacznikGotowego[rodzaj] = await platforma.wczytajZnacznik(_nazwa(rodzaj));
      } catch (_) {
        // zostaje dotychczasowy rozkład
      } finally {
        _wymiana.remove(rodzaj);
      }
    }();
  }

  /// Adres pliku ZTP. W przeglądarce: ZIP z tej samej strony (kopia z GitHub Actions),
  /// pliki na żywo – przez funkcję „ztp” w Supabase.
  static Uri _adresPliku(String plik) {
    if (!kIsWeb) return Uri.parse('$adres/$plik');
    if (plik.endsWith('.zip')) return Uri.base.resolve('ztp/$plik');
    return Uri.parse('${Sekrety.supabaseURL}/functions/v1/ztp?plik=$plik');
  }

  /// Bez dodatkowych nagłówków – wtedy przeglądarka wysyła zwykłe GET bez zapytania wstępnego (CORS preflight).
  /// Funkcja „ztp” ma wyłączone „Verify JWT” (dane ZTP są publiczne), więc klucz nie jest potrzebny.
  static Map<String, String> _naglowki(String plik) => const {};

  /// ZIP z dysku, jeśli jest i serwer nie ma nowszej wersji (pytamy max 4 s – serwer ZTP potrafi nie
  /// odpowiadać przez minutę), inaczej z serwera ZTP. Gdy serwer milczy, a zapisany jest sprzed doby –
  /// nowy pobiera się w tle (i podmienia rozkład przez sprawdzWersje).
  static Future<Uint8List> _pobierzZip(RodzajPojazdu rodzaj) async {
    final nazwa = _nazwa(rodzaj);
    final wiek = await platforma.wiekWPamieci(nazwa);
    if (wiek != null && wiek < const Duration(days: maksWiekZipDni)) {
      final dane = await platforma.wczytajZPamieci(nazwa);
      if (dane != null) {
        final nowa = await _jestNowaWersja(rodzaj, await platforma.wczytajZnacznik(nazwa), 4);
        if (nowa == true) {
          try {
            return await _pobierzZipZSerwera(rodzaj, swiezy: true);
          } catch (_) {}
        }
        if (nowa == null && wiek > const Duration(hours: odswiezanieZipGodzin)) {
          _pobierzZipZSerwera(rodzaj).ignore(); // w tle
        }
        return dane;
      }
    }
    try {
      return await _pobierzZipZSerwera(rodzaj);
    } catch (_) {
      final stary = await platforma.wczytajZPamieci(nazwa); // offline / serwer nie działa – stara kopia
      if (stary != null) return stary;
      rethrow;
    }
  }

  /// Pobranie z serwera ZTP: do 3 prób, limit 20 s bez danych (zamiast czekania w nieskończoność), zapis na dysk.
  /// W przeglądarce adres ma wersję paczki (?v=skrót): pamięć przeglądarki działa, ale nigdy nie poda
  /// starej paczki pod nową wersją. Gdy wersji nie da się sprawdzić, `swiezy` pomija pamięć przeglądarki.
  static Future<Uint8List> _pobierzZipZSerwera(RodzajPojazdu rodzaj, {bool swiezy = false}) async {
    final nazwa = _nazwa(rodzaj);
    final wersjaWeb = kIsWeb ? await _znacznikNaSerwerze(rodzaj, 10) : null;
    final adresZip = wersjaWeb == null
        ? _adresZip(rodzaj, swiezy: swiezy)
        : _adresZip(rodzaj).replace(queryParameters: {'v': wersjaWeb});
    Object ostatniBlad = TimeoutException('Serwer ZTP nie odpowiada');
    for (var proba = 1; proba <= 3; proba++) {
      final klient = http.Client();
      try {
        final odp = await klient
            .send(http.Request('GET', adresZip))
            .timeout(const Duration(seconds: 20));
        if (odp.statusCode != 200) {
          throw const NiepoprawneDane('Serwer ZTP nie zwrócił rozkładu.');
        }
        final bajty = BytesBuilder(copy: false);
        await for (final kawalek in odp.stream.timeout(const Duration(seconds: 20))) {
          bajty.add(kawalek);
        }
        final dane = bajty.takeBytes();
        if (dane.isEmpty) throw const NiepoprawneDane('Serwer ZTP nie zwrócił rozkładu.');
        if (await platforma.zapiszWPamieci(nazwa, dane)) {
          await platforma.zapiszZnacznik(nazwa, kIsWeb ? wersjaWeb : _znacznik(odp));
        }
        return dane;
      } catch (blad) {
        if (_brakInternetu(blad)) rethrow; // bez internetu nie ma sensu ponawiać
        ostatniBlad = blad;
        if (proba < 3) await Future<void>.delayed(Duration(seconds: proba * 2));
      } finally {
        klient.close();
      }
    }
    throw ostatniBlad;
  }

  /// Urządzenie jest offline (a nie: serwer nie odpowiada).
  static bool _brakInternetu(Object blad) {
    final t = blad.toString().toLowerCase();
    return t.contains('network is unreachable') ||
        t.contains('unreachable network') ||
        t.contains('no address associated') ||
        t.contains('nodename nor servname') ||
        t.contains('no such host is known');
  }

  /// Plik z danymi na żywo (zawsze świeży).
  static Future<Uint8List> pobierzNaZywo(String plik) async {
    final http.Response odp;
    try {
      odp = await http.get(_adresPliku(plik), headers: _naglowki(plik)).timeout(const Duration(seconds: 15));
    } catch (_) {
      if (kIsWeb) {
        // Przeglądarka nie podaje szczegółów błędu CORS – to prawie zawsze brak funkcji „ztp” w Supabase.
        throw const NiepoprawneDane('Pojazdy na żywo: pośrednik danych ZTP (funkcja „ztp” w Supabase) '
            'nie odpowiada. Wdróż ją według instrukcji w README.');
      }
      rethrow;
    }
    if (odp.statusCode != 200) {
      if (kIsWeb && (odp.statusCode == 404 || odp.statusCode == 401)) {
        throw const NiepoprawneDane(
            'Pojazdy na żywo w przeglądarce wymagają funkcji „ztp” w Supabase (instrukcja w README).');
      }
      throw const NiepoprawneDane('Serwer ZTP nie zwrócił danych na żywo.');
    }
    return odp.bodyBytes;
  }
}

// MARK: - Rozkład (gotowe dane jednej paczki GTFS)

/// Kalendarz kursowania jednego service_id.
class _Serwis {
  final dniTygodnia = List<bool>.filled(7, false); // pon…niedz
  int od = 0, do_ = 0; // yyyymmdd
}

/// Linia i kierunek zatrzymujące się na słupku.
typedef LiniaIKierunek = ({LiniaZTP linia, KierunekLinii kierunek});

/// Informacje o kursie (dla pojazdów na żywo).
class InfoKursu {
  const InfoKursu({required this.numerLinii, required this.kierunekId, required this.cel});
  final String numerLinii;
  final String kierunekId;
  final String cel;
}

// Wpisy trzymamy kompaktowo jako liczby (autobusów jest ~1,5 mln odjazdów).
// Odjazd: (serwis * 2^20 + kurs) * 2^12 + minuty  – mieści się w 2^52 (dokładnie także w przeglądarce).
// Zamiast celu trzymamy numer kursu (cel jest w `celKursu`) – tyle samo pamięci, a da się
// sprawdzić, dokąd i o której ten kurs dojeżdża (połączenia „skąd → dokąd”).
int _wpis(int serwis, int minuty, int kurs) => (serwis * 1048576 + kurs) * 4096 + minuty;
int _wpisMinuty(int w) => w % 4096;
int _wpisKurs(int w) => (w ~/ 4096) % 1048576;
int _wpisSerwis(int w) => w ~/ 4096 ~/ 1048576;

// Plan kursu: przystanek * 2^12 + (minuty + 1)   (minuty = -1 → brak czasu)
int _plan(int przystanek, int minuty) => przystanek * 4096 + (minuty + 1);
int _planPrzystanek(int w) => w ~/ 4096;
int _planMinuty(int w) => w % 4096 - 1;

/// Numer przystanku (w `przystankiPoNumerze`) z wpisu planu kursu – dla planera podróży.
int planPrzystanek(int wpis) => _planPrzystanek(wpis);

/// Minuty od północy dnia rozkładowego z wpisu planu kursu (-1 = brak godziny) – dla planera podróży.
int planMinuty(int wpis) => _planMinuty(wpis);

/// Porównanie nazw jak w słowniku (polskie litery po swoich odpowiednikach: a < ą < b).
int porownajPolsku(String a, String b) {
  String klucz(String s) {
    const polskie = {'ą': 'a~', 'ć': 'c~', 'ę': 'e~', 'ł': 'l~', 'ń': 'n~', 'ó': 'o~', 'ś': 's~', 'ź': 'z~', 'ż': 'z~~'};
    final m = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final z = String.fromCharCode(r);
      m.write(polskie[z] ?? z);
    }
    return m.toString();
  }

  final c = klucz(a).compareTo(klucz(b));
  return c != 0 ? c : a.compareTo(b);
}

class RozkladZTP {
  RozkladZTP._({
    required this.rodzaj,
    required this.linie,
    required this.wersja,
    required this.przystanki,
    required Map<String, Map<String, List<int>>> odjazdy,
    required List<String> cele,
    required List<_Serwis> serwisy,
    required Map<int, ({Set<int> dodane, Set<int> usuniete})> wyjatki,
    required Map<String, int> indeksKursu,
    required List<String> idKursow,
    required List<int> serwisKursu,
    required List<Wspolrzedna> polozeniaPrzystankow,
    required this.nazwyPrzystankow,
    required this.przystankiPoNumerze,
    required List<int> kierunekKursu,
    required List<int> celKursu,
    required List<List<int>> planKursu,
    required Map<String, int> indeksPrzystanku,
    required List<String> idKierunkow,
    required List<String> numerKierunku,
    required Map<String, KierunekLinii> kierunkiPoId,
    required Map<String, List<LiniaIKierunek>> kierunkiPrzystanku,
  })  : _odjazdy = odjazdy,
        _cele = cele,
        _serwisy = serwisy,
        _wyjatki = wyjatki,
        _indeksKursu = indeksKursu,
        _idKursow = idKursow,
        _serwisKursu = serwisKursu,
        _polozeniaPrzystankow = polozeniaPrzystankow,
        _kierunekKursu = kierunekKursu,
        _celKursu = celKursu,
        _planKursu = planKursu,
        _indeksPrzystanku = indeksPrzystanku,
        _idKierunkow = idKierunkow,
        _numerKierunku = numerKierunku,
        _kierunkiPoId = kierunkiPoId,
        _kierunkiPrzystanku = kierunkiPrzystanku;

  final RodzajPojazdu rodzaj;
  final List<LiniaZTP> linie;

  /// Data wersji rozkładu (feed_version), np. "20261130".
  final String wersja;

  /// Wszystkie słupki, przez które jeździ jakaś linia (do pokazania na mapie).
  final List<PrzystanekZTP> przystanki;

  /// kierunek.id → stop_id → odjazdy
  final Map<String, Map<String, List<int>>> _odjazdy;
  final List<String> _cele;
  final List<_Serwis> _serwisy;

  /// yyyymmdd → (dodane, usunięte) service_id
  final Map<int, ({Set<int> dodane, Set<int> usuniete})> _wyjatki;

  // Dane do pojazdów na żywo: trip_id → linia, kierunek i plan kursu (przystanek, minuty).
  final Map<String, int> _indeksKursu;
  final List<String> _idKursow;
  final List<int> _serwisKursu;
  final List<Wspolrzedna> _polozeniaPrzystankow;
  final List<int> _kierunekKursu;
  final List<int> _celKursu;
  final List<List<int>> _planKursu;
  final Map<String, int> _indeksPrzystanku;
  final List<String> _idKierunkow;
  final List<String> _numerKierunku; // numer linii dla kierunku
  final Map<String, KierunekLinii> _kierunkiPoId;

  /// stop_id → linie i kierunki, które się na nim zatrzymują.
  final Map<String, List<LiniaIKierunek>> _kierunkiPrzystanku;

  /// Nazwy słupków w kolejności numerów przystanków (te same numery co w planach kursów).
  final List<String> nazwyPrzystankow;

  /// Słupki w kolejności numerów przystanków (te same numery co w planach kursów).
  final List<PrzystanekZTP> przystankiPoNumerze;

  // Dane dla planera podróży z przesiadkami (baza/planer_podrozy.dart) – tylko do odczytu.
  List<String> get idKursow => _idKursow;
  List<int> get serwisKursu => _serwisKursu;
  List<int> get kierunekKursu => _kierunekKursu;
  List<int> get celKursu => _celKursu;

  /// Plan każdego kursu: wpisy (planPrzystanek / planMinuty) w kolejności postojów.
  List<List<int>> get planKursu => _planKursu;
  List<String> get cele => _cele;
  List<String> get idKierunkow => _idKierunkow;
  List<String> get numerKierunku => _numerKierunku;
  Set<int> aktywneSerwisy(DateTime dzien) => _aktywneSerwisy(dzien);

  /// Północ danego dnia (czas lokalny – aplikacja jest dla Krakowa).
  static DateTime poczatekDnia(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime dodajDni(DateTime d, int dni) =>
      DateTime(d.year, d.month, d.day + dni, d.hour, d.minute, d.second);

  // MARK: Budowanie z ZIP-a

  /// Parsowanie paczki GTFS. `odpocznij` – w przeglądarce co jakiś czas oddaje sterowanie,
  /// żeby ekran nie zamarzł (na komputerze całość idzie w osobnym wątku).
  static Future<RozkladZTP> zZipa(Uint8List zip, RodzajPojazdu rodzaj,
      {Future<void> Function()? odpocznij}) async {
    Future<void> przerwa() async {
      if (odpocznij != null) await odpocznij();
    }

    final archiwum = ZipDecoder().decodeBytes(zip);
    Uint8List? plikOpcjonalny(String nazwa) {
      for (final f in archiwum.files) {
        if (!f.isFile) continue;
        final n = f.name.split('/').last;
        if (n == nazwa) {
          final c = f.content;
          return c is Uint8List ? c : Uint8List.fromList(c as List<int>);
        }
      }
      return null;
    }

    Uint8List plik(String nazwa) {
      final p = plikOpcjonalny(nazwa);
      if (p == null) throw NiepoprawneDane('W paczce ZTP brakuje $nazwa.');
      return p;
    }

    // feed_info.txt – wersja (opcjonalnie)
    var wersja = '';
    final info = plikOpcjonalny('feed_info.txt');
    if (info != null) {
      CSV.czytaj(info, ['feed_version'], (w) => wersja = w.tekst(0));
    }

    // stops.txt
    final przystanki = <String, PrzystanekZTP>{};
    final listaPrzystankow = <String>[];
    final indeksPrzystanku = <String, int>{};
    CSV.czytaj(plik('stops.txt'), ['stop_id', 'stop_name', 'stop_desc', 'stop_lat', 'stop_lon'], (w) {
      final id = w.tekst(0);
      if (!indeksPrzystanku.containsKey(id)) {
        indeksPrzystanku[id] = listaPrzystankow.length;
        listaPrzystankow.add(id);
      }
      przystanki[id] = PrzystanekZTP(
        id: id,
        nazwa: w.tekst(1),
        numerSlupka: w.tekst(2),
        polozenie: Wspolrzedna(szerokosc: w.ulamek(3), dlugosc: w.ulamek(4)),
      );
    });

    // routes.txt
    final numery = <String, String>{};
    CSV.czytaj(plik('routes.txt'), ['route_id', 'route_short_name'], (w) {
      numery[w.tekst(0)] = w.tekst(1);
    });

    // calendar.txt + calendar_dates.txt
    final indeksSerwisu = <String, int>{};
    final serwisy = <_Serwis>[];
    int serwis(String id) {
      final i = indeksSerwisu[id];
      if (i != null) return i;
      final nowy = serwisy.length;
      indeksSerwisu[id] = nowy;
      serwisy.add(_Serwis());
      return nowy;
    }

    const dni = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
    final kalendarz = plikOpcjonalny('calendar.txt');
    if (kalendarz != null) {
      CSV.czytaj(kalendarz, ['service_id', ...dni, 'start_date', 'end_date'], (w) {
        final i = serwis(w.tekst(0));
        for (var d = 0; d < 7; d++) {
          serwisy[i].dniTygodnia[d] = w.liczba(1 + d) == 1;
        }
        serwisy[i].od = w.liczba(8);
        serwisy[i].do_ = w.liczba(9);
      });
    }
    final wyjatki = <int, ({Set<int> dodane, Set<int> usuniete})>{};
    final daty = plikOpcjonalny('calendar_dates.txt');
    if (daty != null) {
      CSV.czytaj(daty, ['service_id', 'date', 'exception_type'], (w) {
        final s = serwis(w.tekst(0)), data = w.liczba(1);
        final wpis = wyjatki.putIfAbsent(data, () => (dodane: <int>{}, usuniete: <int>{}));
        if (w.liczba(2) == 1) {
          wpis.dodane.add(s);
        } else {
          wpis.usuniete.add(s);
        }
      });
    }
    await przerwa();

    // trips.txt
    final indeksKursu = <String, int>{};
    final kursKierunek = <int>[];
    final kursSerwis = <int>[];
    final kursCel = <int>[];
    final kursKsztalt = <String>[];
    final kierunki = <({String linia, String id})>[];
    final indeksKierunku = <String, int>{};
    final cele = <String>[];
    final indeksCelu = <String, int>{};
    CSV.czytaj(plik('trips.txt'),
        ['trip_id', 'route_id', 'service_id', 'trip_headsign', 'direction_id', 'shape_id'], (w) {
      final linia = w.tekst(1);
      final idKierunku = '$linia|${w.tekst(4)}';
      var k = indeksKierunku[idKierunku];
      if (k == null) {
        k = kierunki.length;
        indeksKierunku[idKierunku] = k;
        kierunki.add((linia: linia, id: idKierunku));
      }
      final celTekst = w.tekst(3);
      var cel = indeksCelu[celTekst];
      if (cel == null) {
        cel = cele.length;
        indeksCelu[celTekst] = cel;
        cele.add(celTekst);
      }
      indeksKursu[w.tekst(0)] = kursKierunek.length;
      kursKierunek.add(k);
      kursSerwis.add(serwis(w.tekst(2)));
      kursCel.add(cel);
      kursKsztalt.add(w.tekst(5));
    });
    await przerwa();

    // stop_times.txt – największy plik; wiersze są pogrupowane po kursie
    final liczbaKursow = kursKierunek.length;
    final odjazdyKierunkow = List<Map<String, List<int>>>.generate(kierunki.length, (_) => {});
    // trasa kursu: (kolejność * 2^20 + przystanek) * 2^12 + (minuty + 1) – sortowanie liczb = po kolejności
    final trasyKursow = List<List<int>>.generate(liczbaKursow, (_) => <int>[]);
    var biezacy = -1;
    await CSV.czytajZPrzerwami(plik('stop_times.txt'),
        ['trip_id', 'departure_time', 'stop_id', 'stop_sequence'], odpocznij, (w) {
      if (!w.rowneZapamietanemu(0)) {
        w.zapamietaj(0);
        biezacy = indeksKursu[w.tekst(0)] ?? -1;
      }
      if (biezacy < 0) return;
      final przystanek = w.tekst(2);
      final nrPrzystanku = indeksPrzystanku[przystanek];
      if (nrPrzystanku == null) return;
      final czas = w.czas(1);
      final kolejnosc = w.liczba(3);
      trasyKursow[biezacy].add((kolejnosc * 1048576 + nrPrzystanku) * 4096 + ((czas ?? -1) + 1));
      if (czas != null) {
        odjazdyKierunkow[kursKierunek[biezacy]]
            .putIfAbsent(przystanek, () => <int>[])
            .add(_wpis(kursSerwis[biezacy], czas, biezacy));
      }
    });
    await przerwa();

    // Dla każdego kierunku: najczęstszy wariant trasy (kolejność przystanków) i jego cel.
    final planKursu = List<List<int>>.generate(liczbaKursow, (i) {
      final t = trasyKursow[i]..sort();
      return [for (final x in t) _plan((x ~/ 4096) % 1048576, x % 4096 - 1)];
    });
    trasyKursow.clear();

    final kursyKierunku = List<List<int>>.generate(kierunki.length, (_) => <int>[]);
    for (var i = 0; i < liczbaKursow; i++) {
      if (planKursu[i].isNotEmpty) kursyKierunku[kursKierunek[i]].add(i);
    }
    final wzorce = List<({List<String> przystanki, String ksztalt, String cel})?>.filled(kierunki.length, null);
    final potrzebneKsztalty = <String>{};
    for (var k = 0; k < kierunki.length; k++) {
      final licznik = <String, ({int ile, int kurs})>{};
      for (final i in kursyKierunku[k]) {
        final klucz = planKursu[i].map(_planPrzystanek).join(',');
        final stary = licznik[klucz];
        licznik[klucz] = (ile: (stary?.ile ?? 0) + 1, kurs: stary?.kurs ?? i);
      }
      if (licznik.isEmpty) continue;
      var najlepszy = licznik.values.first;
      for (final v in licznik.values) {
        if (v.ile > najlepszy.ile) najlepszy = v;
      }
      final kurs = najlepszy.kurs;
      final trasa = [for (final x in planKursu[kurs]) listaPrzystankow[_planPrzystanek(x)]];
      final celeWzorca = <int, int>{};
      for (final i in kursyKierunku[k]) {
        if (planKursu[i].length == trasa.length) {
          celeWzorca[kursCel[i]] = (celeWzorca[kursCel[i]] ?? 0) + 1;
        }
      }
      var cel = '';
      var ileCel = -1;
      celeWzorca.forEach((c, ile) {
        if (ile > ileCel) {
          ileCel = ile;
          cel = cele[c];
        }
      });
      wzorce[k] = (
        przystanki: trasa,
        ksztalt: kursKsztalt[kurs],
        cel: cel.isEmpty ? (przystanki[trasa.last]?.nazwa ?? '') : cel,
      );
      potrzebneKsztalty.add(kursKsztalt[kurs]);
    }
    await przerwa();

    // shapes.txt – tylko kształty wybranych wariantów
    final ksztalty = <String, List<({int nr, Wspolrzedna p})>>{};
    final plikKsztaltow = plikOpcjonalny('shapes.txt');
    if (plikKsztaltow != null) {
      var potrzebny = false;
      var biezacyKsztalt = '';
      await CSV.czytajZPrzerwami(plikKsztaltow,
          ['shape_id', 'shape_pt_lat', 'shape_pt_lon', 'shape_pt_sequence'], odpocznij, (w) {
        if (!w.rowneZapamietanemu(0)) {
          w.zapamietaj(0);
          biezacyKsztalt = w.tekst(0);
          potrzebny = potrzebneKsztalty.contains(biezacyKsztalt);
        }
        if (!potrzebny) return;
        ksztalty.putIfAbsent(biezacyKsztalt, () => []).add(
            (nr: w.liczba(3), p: Wspolrzedna(szerokosc: w.ulamek(1), dlugosc: w.ulamek(2))));
      });
    }

    // Linie z kierunkami
    final kierunkiLinii = <String, List<KierunekLinii>>{};
    final odjazdy = <String, Map<String, List<int>>>{};
    for (var k = 0; k < kierunki.length; k++) {
      final wzorzec = wzorce[k];
      if (wzorzec == null) continue;
      final przystankiTrasy = [
        for (final id in wzorzec.przystanki)
          if (przystanki[id] != null) przystanki[id]!
      ];
      final punkty = List.of(ksztalty[wzorzec.ksztalt] ?? <({int nr, Wspolrzedna p})>[])
        ..sort((a, b) => a.nr.compareTo(b.nr));
      var trasa = [for (final x in punkty) x.p];
      if (trasa.isEmpty) trasa = [for (final p in przystankiTrasy) p.polozenie]; // brak shapes → linia prosta
      kierunkiLinii.putIfAbsent(kierunki[k].linia, () => []).add(KierunekLinii(
            id: kierunki[k].id,
            cel: wzorzec.cel,
            przystanki: przystankiTrasy,
            trasa: trasa,
          ));
      odjazdy[kierunki[k].id] = odjazdyKierunkow[k];
    }
    final linie = <LiniaZTP>[];
    kierunkiLinii.forEach((id, ks) {
      final numer = numery[id];
      if (numer == null) return;
      ks.sort((a, b) => a.id.compareTo(b.id));
      linie.add(LiniaZTP(id: id, numer: numer, rodzaj: rodzaj, kierunki: ks));
    });
    linie.sort(LiniaZTP.porownaj);

    final idKursow = List<String>.filled(liczbaKursow, '');
    indeksKursu.forEach((id, i) => idKursow[i] = id);
    final poId = <String, KierunekLinii>{};
    for (final ks in kierunkiLinii.values) {
      for (final k in ks) {
        poId[k.id] = k;
      }
    }
    final naPrzystanku = <String, List<LiniaIKierunek>>{};
    final slupki = <String, PrzystanekZTP>{};
    for (final linia in linie) {
      for (final k in linia.kierunki) {
        for (final p in k.przystanki) {
          if (p == k.przystanki.last) continue; // na pętli końcowej się nie odjeżdża
          naPrzystanku.putIfAbsent(p.id, () => []).add((linia: linia, kierunek: k));
          slupki[p.id] = p;
        }
      }
    }

    return RozkladZTP._(
      rodzaj: rodzaj,
      linie: linie,
      wersja: wersja,
      przystanki: slupki.values.toList(),
      odjazdy: odjazdy,
      cele: cele,
      serwisy: serwisy,
      wyjatki: wyjatki,
      indeksKursu: indeksKursu,
      idKursow: idKursow,
      serwisKursu: kursSerwis,
      polozeniaPrzystankow: [
        for (final id in listaPrzystankow)
          przystanki[id]?.polozenie ?? const Wspolrzedna(szerokosc: 0, dlugosc: 0)
      ],
      nazwyPrzystankow: [for (final id in listaPrzystankow) przystanki[id]?.nazwa ?? ''],
      przystankiPoNumerze: [
        for (final id in listaPrzystankow)
          przystanki[id] ??
              PrzystanekZTP(id: id, nazwa: '', numerSlupka: '', polozenie: const Wspolrzedna(szerokosc: 0, dlugosc: 0))
      ],
      kierunekKursu: kursKierunek,
      celKursu: kursCel,
      planKursu: planKursu,
      indeksPrzystanku: indeksPrzystanku,
      idKierunkow: [for (final k in kierunki) k.id],
      numerKierunku: [for (final k in kierunki) numery[k.linia] ?? k.linia],
      kierunkiPoId: poId,
      kierunkiPrzystanku: naPrzystanku,
    );
  }

  // MARK: Kursy (dla pojazdów na żywo)

  InfoKursu? kurs(String tripId) {
    final i = _indeksKursu[tripId];
    if (i == null) return null;
    final k = _kierunekKursu[i];
    return InfoKursu(numerLinii: _numerKierunku[k], kierunekId: _idKierunkow[k], cel: _cele[_celKursu[i]]);
  }

  KierunekLinii? kierunek(String id) => _kierunkiPoId[id];

  /// Opóźnienie w sekundach: przewidywany czas na przystanku minus czas z rozkładu.
  /// Dzień rozkładowy nie jest znany (kursy po północy), więc bierzemy ten, który daje mniejszą różnicę.
  int? opoznienie(String tripId, String przystanek, DateTime przewidywany) {
    final i = _indeksKursu[tripId];
    final p = _indeksPrzystanku[przystanek];
    if (i == null || p == null) return null;
    int? minutyPlanu;
    for (final x in _planKursu[i]) {
      if (_planPrzystanek(x) == p) {
        minutyPlanu = _planMinuty(x);
        break;
      }
    }
    if (minutyPlanu == null || minutyPlanu < 0) return null;
    final polnoc = poczatekDnia(przewidywany);
    int? najlepszy;
    for (final dni in const [0, -1]) {
      final planowy = dodajDni(polnoc, dni).add(Duration(minutes: minutyPlanu));
      final d = przewidywany.difference(planowy).inSeconds;
      if (najlepszy == null || d.abs() < najlepszy.abs()) najlepszy = d;
    }
    return najlepszy;
  }

  /// Kursy, które według rozkładu są teraz w trasie (także nocne z wczorajszego dnia rozkładowego).
  List<({String kurs, DateTime polnoc})> kursyWTrasie(DateTime teraz, {int zapas = 0}) {
    final wynik = <({String kurs, DateTime polnoc})>[];
    for (final dni in const [0, -1]) {
      final polnoc = dodajDni(poczatekDnia(teraz), dni);
      final aktywne = _aktywneSerwisy(polnoc);
      final m = teraz.difference(polnoc).inSeconds ~/ 60;
      for (var i = 0; i < _planKursu.length; i++) {
        if (!aktywne.contains(_serwisKursu[i])) continue;
        int? start, koniec;
        for (final x in _planKursu[i]) {
          final mm = _planMinuty(x);
          if (mm < 0) continue;
          start ??= mm;
          koniec = mm;
        }
        if (start == null || koniec == null) continue;
        if (start <= m && m <= koniec + zapas) wynik.add((kurs: _idKursow[i], polnoc: polnoc));
      }
    }
    return wynik;
  }

  /// Gdzie według rozkładu (przesuniętego o opóźnienie) powinien być pojazd:
  /// interpolacja między przystankiem poprzednim a następnym.
  Wspolrzedna? szacowanePolozenie(String tripId, DateTime polnoc, DateTime teraz, int opoznienie) {
    final i = _indeksKursu[tripId];
    if (i == null) return null;
    final t = (teraz.difference(polnoc).inMilliseconds / 1000 - opoznienie) / 60; // minuty rozkładowe
    final plan = [for (final x in _planKursu[i]) if (_planMinuty(x) >= 0) x];
    if (plan.isEmpty) return null;
    Wspolrzedna pol(int x) => _polozeniaPrzystankow[_planPrzystanek(x)];
    if (t <= _planMinuty(plan.first)) return pol(plan.first);
    if (t >= _planMinuty(plan.last)) return pol(plan.last);
    for (var j = 1; j < plan.length; j++) {
      if (_planMinuty(plan[j]) >= t) {
        final a = pol(plan[j - 1]), b = pol(plan[j]);
        final czas = (_planMinuty(plan[j]) - _planMinuty(plan[j - 1])).toDouble();
        final u = czas > 0 ? (t - _planMinuty(plan[j - 1])) / czas : 1.0;
        return Wspolrzedna(
          szerokosc: a.szerokosc + u * (b.szerokosc - a.szerokosc),
          dlugosc: a.dlugosc + u * (b.dlugosc - a.dlugosc),
        );
      }
    }
    return null;
  }

  /// Czy pojazd stoi na pętli swojego kursu: nie dalej niż `prog` metrów od pierwszego albo ostatniego przystanku.
  /// Na pętli autobus czeka na odjazd i często zgłasza jeszcze poprzedni kurs – opóźnienie byłoby fałszywe.
  bool naPetli(String tripId, Wspolrzedna polozenie, {double prog = 200}) {
    final i = _indeksKursu[tripId];
    if (i == null || _planKursu[i].isEmpty) return false;
    final kx = 111320 * math.cos(polozenie.szerokosc * math.pi / 180), ky = 110540.0; // metry na stopień
    for (final x in [_planKursu[i].first, _planKursu[i].last]) {
      final s = _polozeniaPrzystankow[_planPrzystanek(x)];
      final dx = (s.dlugosc - polozenie.dlugosc) * kx, dy = (s.szerokosc - polozenie.szerokosc) * ky;
      if (math.sqrt(dx * dx + dy * dy) <= prog) return true;
    }
    return false;
  }

  /// Opóźnienie policzone z pozycji GPS: o ile sekund później niż w rozkładzie kurs jest w tym miejscu.
  /// Pozycję rzutujemy na łamaną przystanków kursu, a czas rozkładowy w punkcie rzutu interpolujemy.
  /// Gdy trasa przechodzi tą samą ulicą kilka razy, wybieramy wynik najbliższy `wskazowce`.
  /// null – pozycja dalej niż `prog` metrów od trasy kursu (to nie może być ten kurs).
  int? opoznienieZPozycji(String tripId, DateTime polnoc, DateTime teraz, Wspolrzedna polozenie,
      {int wskazowka = 0, double prog = 400}) {
    final i = _indeksKursu[tripId];
    if (i == null) return null;
    final plan = [for (final x in _planKursu[i]) if (_planMinuty(x) >= 0) x];
    if (plan.length < 2) return null;
    final kx = 111320 * math.cos(polozenie.szerokosc * math.pi / 180), ky = 110540.0; // metry na stopień
    final sekundyOdPolnocy = teraz.difference(polnoc).inMilliseconds / 1000;

    final trafienia = <({double odleglosc, int opoznienie})>[];
    for (var j = 1; j < plan.length; j++) {
      final a = _polozeniaPrzystankow[_planPrzystanek(plan[j - 1])];
      final b = _polozeniaPrzystankow[_planPrzystanek(plan[j])];
      final ax = (a.dlugosc - polozenie.dlugosc) * kx, ay = (a.szerokosc - polozenie.szerokosc) * ky;
      final dx = (b.dlugosc - a.dlugosc) * kx, dy = (b.szerokosc - a.szerokosc) * ky;
      final u = (-(ax * dx + ay * dy) / math.max(dx * dx + dy * dy, 1e-9)).clamp(0.0, 1.0).toDouble();
      final ex = ax + u * dx, ey = ay + u * dy;
      final odleglosc = math.sqrt(ex * ex + ey * ey);
      if (odleglosc > prog) continue;
      final m0 = _planMinuty(plan[j - 1]), m1 = _planMinuty(plan[j]);
      final minuty = m0 + u * (m1 - m0);
      trafienia.add((odleglosc: odleglosc, opoznienie: (sekundyOdPolnocy - minuty * 60).toInt()));
    }
    if (trafienia.isEmpty) return null;
    final najblizsza = trafienia.map((t) => t.odleglosc).reduce(math.min);
    int? wynik;
    for (final t in trafienia) {
      if (t.odleglosc > najblizsza + 100) continue;
      if (wynik == null || (t.opoznienie - wskazowka).abs() < (wynik - wskazowka).abs()) wynik = t.opoznienie;
    }
    return wynik;
  }

  /// Wszystkie przystanki kursu z godziną planową i przewidywaną (planowa + opóźnienie) – do karty pojazdu.
  /// Dzień rozkładowy (dziś albo wczoraj – kursy nocne) wybieramy ten, w którym kurs jest teraz w trasie.
  List<PostojKursu> przebiegKursu(String tripId, DateTime teraz, int opoznienie) {
    final i = _indeksKursu[tripId];
    if (i == null) return const [];
    final plan = [for (final x in _planKursu[i]) if (_planMinuty(x) >= 0) x];
    if (plan.isEmpty) return const [];
    final pierwszy = _planMinuty(plan.first), ostatni = _planMinuty(plan.last);
    // odległość „teraz” od okna kursu (0 = w trakcie)
    double odstep(DateTime polnoc) {
      final m = (teraz.difference(polnoc).inMilliseconds / 1000 - opoznienie) / 60;
      return math.max(math.max(pierwszy - m, m - ostatni), 0.0);
    }

    final dzis = poczatekDnia(teraz), wczoraj = dodajDni(dzis, -1);
    final polnoc = odstep(wczoraj) < odstep(dzis) ? wczoraj : dzis;
    return [
      for (final w in plan)
        PostojKursu(
          nazwa: nazwyPrzystankow[_planPrzystanek(w)],
          planowo: polnoc.add(Duration(minutes: _planMinuty(w))),
          przewidywany: polnoc.add(Duration(minutes: _planMinuty(w), seconds: opoznienie)),
        )
    ];
  }

  /// Numery linii zatrzymujących się na słupku (bez powtórzeń, w kolejności rozkładowej).
  List<LiniaZTP> liniePrzystanku(PrzystanekZTP p) {
    final widziane = <String>{};
    final wynik = <LiniaZTP>[];
    for (final lk in _kierunkiPrzystanku[p.id] ?? const <LiniaIKierunek>[]) {
      if (widziane.add(lk.linia.id)) wynik.add(lk.linia);
    }
    wynik.sort(LiniaZTP.porownaj);
    return wynik;
  }

  /// Najbliższe odjazdy wszystkich linii z jednego słupka (tablica odjazdów przystanku).
  List<({LiniaZTP linia, KierunekLinii kierunek, Odjazd odjazd})> odjazdyZPrzystanku(
      PrzystanekZTP p, DateTime teraz,
      {int ile = 8}) {
    final wynik = <({LiniaZTP linia, KierunekLinii kierunek, Odjazd odjazd})>[];
    final kierunki = <String>{};
    for (final lk in _kierunkiPrzystanku[p.id] ?? const <LiniaIKierunek>[]) {
      if (!kierunki.add(lk.kierunek.id)) continue;
      for (final o in najblizsze(lk.kierunek, p, teraz, ile: ile)) {
        wynik.add((linia: lk.linia, kierunek: lk.kierunek, odjazd: o));
      }
    }
    wynik.sort((a, b) => a.odjazd.czas.compareTo(b.odjazd.czas));
    return wynik.take(ile).toList();
  }

  // MARK: Odjazdy

  /// Czy dany service_id kursuje w dany dzień (calendar + wyjątki z calendar_dates).
  Set<int> _aktywneSerwisy(DateTime dzien) {
    final data = dzien.year * 10000 + dzien.month * 100 + dzien.day;
    final dzienTygodnia = dzien.weekday - 1; // poniedziałek = 0 … niedziela = 6
    final wynik = <int>{};
    for (var i = 0; i < _serwisy.length; i++) {
      final s = _serwisy[i];
      if (s.dniTygodnia[dzienTygodnia] && s.od <= data && data <= s.do_) wynik.add(i);
    }
    final w = _wyjatki[data];
    if (w != null) {
      wynik.addAll(w.dodane);
      wynik.removeAll(w.usuniete);
    }
    return wynik;
  }

  /// Wszystkie odjazdy w dniu rozkładowym `dzien` (także kursy po północy, np. 24:35).
  List<Odjazd> odjazdy(KierunekLinii kierunek, PrzystanekZTP przystanek, DateTime dzien) {
    final wpisy = _odjazdy[kierunek.id]?[przystanek.id];
    if (wpisy == null) return [];
    final polnoc = poczatekDnia(dzien);
    final aktywne = _aktywneSerwisy(polnoc);
    final wybrane = [for (final w in wpisy) if (aktywne.contains(_wpisSerwis(w))) w]
      ..sort((a, b) => _wpisMinuty(a).compareTo(_wpisMinuty(b)));
    return [
      for (final w in wybrane)
        Odjazd(
          kurs: _idKursow[_wpisKurs(w)],
          minuty: _wpisMinuty(w),
          czas: polnoc.add(Duration(minutes: _wpisMinuty(w))),
          cel: _cele[_celKursu[_wpisKurs(w)]],
        )
    ];
  }

  /// Odjazdy kolumny ulubionej linii – bez kursów skróconych, które nie dojeżdżają do wybranego przystanku.
  List<Odjazd> odjazdyKolumny(KolumnaLinii kolumna, DateTime teraz) {
    final lista = najblizsze(kolumna.kierunek, kolumna.start, teraz, ile: 1 << 30);
    return lista.where((o) => podrozLinii(o, kolumna.start, kolumna.cel) != null).take(3).toList();
  }

  /// Odcinek od wybranego słupka do końca konkretnego kursu (albo do `cel`), również po północy.
  PodrozZTP? podrozLinii(Odjazd o, PrzystanekZTP start, [PrzystanekZTP? cel]) {
    final id = o.kurs;
    if (id == null) return null;
    final i = _indeksKursu[id];
    final info = kurs(id);
    final nr = _indeksPrzystanku[start.id];
    if (i == null || info == null || nr == null) return null;
    final plan = _planKursu[i];
    final j = plan.indexWhere((x) => _planPrzystanek(x) == nr && _planMinuty(x) == o.minuty);
    if (j < 0) return null;
    int koniec;
    if (cel != null) {
      final numer = _indeksPrzystanku[cel.id];
      if (numer == null) return null;
      var indeks = -1;
      for (var x = j + 1; x < plan.length; x++) {
        if (_planPrzystanek(plan[x]) == numer && _planMinuty(plan[x]) >= 0) {
          indeks = x;
          break;
        }
      }
      if (indeks < 0) return null;
      koniec = indeks;
    } else {
      koniec = plan.length - 1;
    }
    final dalsze = [
      for (var x = j + 1; x <= koniec; x++)
        if (_planMinuty(plan[x]) >= o.minuty) plan[x]
    ];
    if (dalsze.isEmpty) return null;
    final ostatni = dalsze.last;
    final postoje = [
      for (final wpis in dalsze.sublist(0, dalsze.length - 1))
        () {
          final p = przystankiPoNumerze[_planPrzystanek(wpis)];
          return PostojPosredni(
              polozenie: p.polozenie,
              nazwa: p.nazwa,
              numerSlupka: p.numerSlupka,
              czas: o.czas.add(Duration(minutes: _planMinuty(wpis) - o.minuty)));
        }()
    ];
    final etap = PrzejazdOdcinek(
      kurs: id,
      numerLinii: info.numerLinii,
      rodzaj: rodzaj,
      cel: o.cel,
      kierunekId: info.kierunekId,
      skad: start,
      dokad: przystankiPoNumerze[_planPrzystanek(ostatni)],
      odjazd: o.czas,
      przyjazd: o.czas.add(Duration(minutes: _planMinuty(ostatni) - o.minuty)),
      posrednie: postoje,
    );
    return PodrozZTP([OdcinekPrzejazd(etap)]);
  }

  /// Planowy przyjazd kursu na ostatni przystanek.
  DateTime? przyjazdNaKoniec(Odjazd odjazd) {
    final id = odjazd.kurs;
    final i = id == null ? null : _indeksKursu[id];
    if (i == null || _planKursu[i].isEmpty) return null;
    final koniec = _planMinuty(_planKursu[i].last);
    if (koniec <= odjazd.minuty) return null;
    return odjazd.czas.add(Duration(minutes: koniec - odjazd.minuty));
  }

  /// Najbliższe `ile` odjazdów od chwili `teraz` (bierze pod uwagę wczorajsze kursy nocne i jutro).
  List<Odjazd> najblizsze(KierunekLinii kierunek, PrzystanekZTP przystanek, DateTime teraz, {int ile = 6}) {
    final wynik = <Odjazd>[];
    final granica = teraz.subtract(const Duration(seconds: 30));
    for (var przesuniecie = -1; przesuniecie <= 1; przesuniecie++) {
      final dzien = dodajDni(teraz, przesuniecie);
      wynik.addAll(odjazdy(kierunek, przystanek, dzien).where((o) => !o.czas.isBefore(granica)));
    }
    wynik.sort((a, b) => a.czas.compareTo(b.czas));
    return wynik.take(ile).toList();
  }

  // MARK: Połączenia „skąd → dokąd” (ulubione)
  //
  // Szukamy bez przesiadek: każdy słupek o nazwie `skad`, każda linia i kierunek, który tam staje
  // i w którego (najczęstszym) przebiegu dalej jest przystanek o nazwie `dokad`. Potem dla każdego
  // odjazdu sprawdzamy plan TEGO kursu (planKursu) – godzina przyjazdu jest dokładna dla kursu,
  // a kursy skrócone (np. zjazd do zajezdni przed `dokad`) odpadają.

  /// Nazwy przystanków (bez powtórzeń, posortowane po polsku) – do podpowiedzi przy wpisywaniu.
  List<String> get nazwyPrzystankowPosortowane =>
      przystanki.map((p) => p.nazwa).toSet().toList()..sort(porownajPolsku);

  /// Kierunki z `skad` do `dokad` według przebiegu kierunku (bez godzin).
  List<({LiniaZTP linia, KierunekLinii kierunek, PrzystanekZTP slupek})> _kandydaciPolaczenia(
      String skad, String dokad) {
    if (skad == dokad) return const [];
    final wynik = <({LiniaZTP linia, KierunekLinii kierunek, PrzystanekZTP slupek})>[];
    final widziane = <String>{};
    for (final p in przystanki) {
      if (p.nazwa != skad) continue;
      for (final lk in _kierunkiPrzystanku[p.id] ?? const <LiniaIKierunek>[]) {
        final trasa = lk.kierunek.przystanki;
        final i = trasa.indexWhere((x) => x.id == p.id);
        if (i < 0) continue;
        var dalej = false;
        for (var x = i + 1; x < trasa.length; x++) {
          if (trasa[x].nazwa == dokad) {
            dalej = true;
            break;
          }
        }
        if (!dalej || !widziane.add('${lk.kierunek.id}|${p.id}')) continue;
        wynik.add((linia: lk.linia, kierunek: lk.kierunek, slupek: p));
      }
    }
    return wynik;
  }

  /// Linie, którymi da się dojechać z `skad` do `dokad` bez przesiadki (do powiadomień i podglądu).
  List<LiniaZTP> liniePolaczenia(String skad, String dokad) {
    final widziane = <String>{};
    final wynik = [
      for (final k in _kandydaciPolaczenia(skad, dokad))
        if (widziane.add(k.linia.id)) k.linia
    ];
    wynik.sort(LiniaZTP.porownaj);
    return wynik;
  }

  /// Najbliższe odjazdy z przystanku `skad` (wszystkie słupki) do `dokad`, od chwili `teraz`
  /// do `koniec` (null = bez limitu, czyli do końca jutrzejszego dnia rozkładowego), max `ile`.
  List<OdjazdPolaczenia> polaczenia(String skad, String dokad, DateTime teraz, {DateTime? koniec, int ile = 40}) {
    final kandydaci = _kandydaciPolaczenia(skad, dokad);
    if (kandydaci.isEmpty) return const [];
    final odChwili = teraz.subtract(const Duration(seconds: 30));
    final wynik = <OdjazdPolaczenia>[];
    for (var przesuniecie = -1; przesuniecie <= 1; przesuniecie++) {
      final polnoc = poczatekDnia(dodajDni(teraz, przesuniecie));
      final aktywne = _aktywneSerwisy(polnoc);
      for (final c in kandydaci) {
        final wpisy = _odjazdy[c.kierunek.id]?[c.slupek.id];
        final nrSlupka = _indeksPrzystanku[c.slupek.id];
        if (wpisy == null || nrSlupka == null) continue;
        for (final w in wpisy) {
          if (!aktywne.contains(_wpisSerwis(w))) continue;
          final minuty = _wpisMinuty(w);
          final czas = polnoc.add(Duration(minutes: minuty));
          if (czas.isBefore(odChwili) || (koniec != null && czas.isAfter(koniec))) continue;
          // plan tego kursu: ten postój i dalej pierwszy przystanek o nazwie `dokad`
          final k = _wpisKurs(w);
          final plan = _planKursu[k];
          final j = plan.indexWhere((x) => _planPrzystanek(x) == nrSlupka && _planMinuty(x) == minuty);
          if (j < 0) continue;
          int? minutyCelu;
          for (var x = j + 1; x < plan.length; x++) {
            if (_planMinuty(plan[x]) >= 0 && nazwyPrzystankow[_planPrzystanek(plan[x])] == dokad) {
              minutyCelu = _planMinuty(plan[x]);
              break;
            }
          }
          if (minutyCelu == null) continue;
          wynik.add(OdjazdPolaczenia(
            id: '${rodzaj.literaPliku}|$k|${polnoc.millisecondsSinceEpoch ~/ 1000}|${c.slupek.id}',
            numerLinii: c.linia.numer,
            rodzaj: rodzaj,
            kierunekId: c.kierunek.id,
            cel: _cele[_celKursu[k]],
            slupek: c.slupek,
            odjazd: czas,
            przyjazd: polnoc.add(Duration(minutes: minutyCelu)),
          ));
        }
      }
    }
    wynik.sort((a, b) => a.odjazd.compareTo(b.odjazd));
    return wynik.take(ile).toList();
  }

  /// Połączenia z kilku rozkładów naraz (tramwaje + autobusy), posortowane po godzinie odjazdu.
  static List<OdjazdPolaczenia> polaczeniaW(List<RozkladZTP> rozklady, String skad, String dokad, DateTime teraz,
      {DateTime? koniec, int ile = 40}) {
    final wszystkie = [
      for (final r in rozklady) ...r.polaczenia(skad, dokad, teraz, koniec: koniec, ile: ile)
    ]..sort((a, b) => a.odjazd.compareTo(b.odjazd));
    return wszystkie.take(ile).toList();
  }

  /// Linie z kilku rozkładów obsługujące połączenie (tramwaje przed autobusami).
  static List<LiniaZTP> liniePolaczeniaW(List<RozkladZTP> rozklady, String skad, String dokad) => [
        for (final r in tramwajePierwsze(rozklady)) ...r.liniePolaczenia(skad, dokad)
      ];

  /// Nazwy przystanków ze wszystkich rozkładów (bez powtórzeń, posortowane).
  static List<String> nazwyPrzystankowW(List<RozkladZTP> rozklady) =>
      {for (final r in rozklady) ...r.nazwyPrzystankowPosortowane}.toList()..sort(porownajPolsku);

  /// Linia o numerze z któregoś z rozkładów.
  static ({LiniaZTP linia, RozkladZTP rozklad})? liniaW(String numer, List<RozkladZTP> rozklady) {
    for (final r in rozklady) {
      for (final l in r.linie) {
        if (l.numer == numer) return (linia: l, rozklad: r);
      }
    }
    return null;
  }

  /// Tramwaje przed autobusami (kolejność list i wyników).
  static List<RozkladZTP> tramwajePierwsze(List<RozkladZTP> rozklady) => [
        ...rozklady.where((r) => r.rodzaj == RodzajPojazdu.tramwaj),
        ...rozklady.where((r) => r.rodzaj != RodzajPojazdu.tramwaj),
      ];
}

// MARK: - CSV (szybki parser bajtowy – stop_times.txt autobusów ma ~120 MB)

class CSV {
  CSV._(this._bajty, this._mapa);

  final Uint8List _bajty;
  final List<int> _mapa; // żądana kolumna → numer kolumny w pliku (-1 = brak)
  final _poczatki = List<int>.filled(64, 0);
  final _konce = List<int>.filled(64, 0);
  int _liczbaPol = 0;

  // zapamiętane pole (np. trip_id poprzedniego wiersza)
  int _zapA = 0, _zapB = 0;
  bool _maZapamietane = false;

  /// Czyta plik CSV z nagłówkiem i woła `wiersz` dla każdego wiersza danych.
  /// `kolumny` – nazwy kolumn, które nas interesują; w bloku odwołujemy się do nich po indeksie.
  static void czytaj(Uint8List dane, List<String> kolumny, void Function(CSV w) wiersz) {
    final w = _przygotuj(dane, kolumny);
    if (w == null) return;
    var i = w.$2;
    final c = w.$1;
    while (i < dane.length) {
      i = c._wczytajWiersz(i, dane.length);
      if (c._liczbaPol > 1 || c._konce[0] > c._poczatki[0]) wiersz(c);
    }
  }

  /// Jak `czytaj`, ale co ~50 tys. wierszy oddaje sterowanie (przeglądarka nie zamarza).
  static Future<void> czytajZPrzerwami(Uint8List dane, List<String> kolumny,
      Future<void> Function()? odpocznij, void Function(CSV w) wiersz) async {
    if (odpocznij == null) {
      czytaj(dane, kolumny, wiersz);
      return;
    }
    final w = _przygotuj(dane, kolumny);
    if (w == null) return;
    var i = w.$2;
    final c = w.$1;
    var licznik = 0;
    while (i < dane.length) {
      i = c._wczytajWiersz(i, dane.length);
      if (c._liczbaPol > 1 || c._konce[0] > c._poczatki[0]) wiersz(c);
      if (++licznik % 50000 == 0) await odpocznij();
    }
  }

  static (CSV, int)? _przygotuj(Uint8List dane, List<String> kolumny) {
    if (dane.isEmpty) return null;
    var start = 0;
    if (dane.length >= 3 && dane[0] == 0xEF && dane[1] == 0xBB && dane[2] == 0xBF) start = 3; // BOM

    // nagłówek
    final czytnik = CSV._(dane, const []);
    final i = czytnik._wczytajWiersz(start, dane.length);
    final naglowek = [for (var k = 0; k < czytnik._liczbaPol; k++) czytnik._surowy(k)];
    final mapa = [for (final k in kolumny) naglowek.indexOf(k)];
    return (CSV._(dane, mapa), i);
  }

  /// Dzieli jeden wiersz na pola (z obsługą cudzysłowów); zwraca początek następnego wiersza.
  int _wczytajWiersz(int start, int koniec) {
    final b = _bajty;
    var i = start;
    var pole = 0;
    var poczatekPola = i;
    var wCudzyslowie = false;
    _liczbaPol = 0;
    while (i < koniec) {
      final x = b[i];
      if (wCudzyslowie) {
        if (x == 0x22) {
          if (i + 1 < koniec && b[i + 1] == 0x22) {
            i += 1;
          } else {
            wCudzyslowie = false;
          }
        }
      } else if (x == 0x22 && i == poczatekPola) {
        wCudzyslowie = true;
      } else if (x == 0x2C) {
        _zapisz(pole, poczatekPola, i);
        pole += 1;
        poczatekPola = i + 1;
      } else if (x == 0x0A) {
        _zapisz(pole, poczatekPola, i);
        _liczbaPol = pole + 1 < 64 ? pole + 1 : 64;
        return i + 1;
      }
      i += 1;
    }
    _zapisz(pole, poczatekPola, i);
    _liczbaPol = pole + 1 < 64 ? pole + 1 : 64;
    return i;
  }

  void _zapisz(int pole, int od, int do_) {
    if (pole >= 64) return;
    var a = od, b = do_;
    if (b > a && _bajty[b - 1] == 0x0D) b -= 1; // \r
    if (b - a >= 2 && _bajty[a] == 0x22 && _bajty[b - 1] == 0x22) {
      a += 1;
      b -= 1;
    } // "tekst"
    _poczatki[pole] = a;
    _konce[pole] = b;
  }

  String _surowy(int pole) =>
      utf8.decode(Uint8List.sublistView(_bajty, _poczatki[pole], _konce[pole]), allowMalformed: true);

  (int, int)? _zakres(int k) {
    final p = _mapa[k];
    if (p < 0 || p >= _liczbaPol) return null;
    return (_poczatki[p], _konce[p]);
  }

  String tekst(int k) {
    final z = _zakres(k);
    if (z == null) return '';
    final s = utf8.decode(Uint8List.sublistView(_bajty, z.$1, z.$2), allowMalformed: true);
    return s.contains('""') ? s.replaceAll('""', '"') : s;
  }

  /// Zapamiętuje pole (bez tworzenia napisu) – do szybkiego sprawdzania „ten sam kurs?”.
  void zapamietaj(int k) {
    final z = _zakres(k);
    _zapA = z?.$1 ?? 0;
    _zapB = z?.$2 ?? 0;
    _maZapamietane = true;
  }

  /// Czy pole ma tę samą treść co zapamiętane.
  bool rowneZapamietanemu(int k) {
    if (!_maZapamietane) return false;
    final z = _zakres(k);
    final a = z?.$1 ?? 0, b = z?.$2 ?? 0;
    if (b - a != _zapB - _zapA) return false;
    for (var i = 0; i < b - a; i++) {
      if (_bajty[a + i] != _bajty[_zapA + i]) return false;
    }
    return true;
  }

  int liczba(int k) {
    final z = _zakres(k);
    if (z == null) return 0;
    var wynik = 0;
    for (var i = z.$1; i < z.$2; i++) {
      final c = _bajty[i] - 48;
      if (c < 0 || c > 9) break;
      wynik = wynik * 10 + c;
    }
    return wynik;
  }

  double ulamek(int k) {
    final z = _zakres(k);
    if (z == null) return 0;
    return double.tryParse(String.fromCharCodes(Uint8List.sublistView(_bajty, z.$1, z.$2))) ?? 0;
  }

  /// "HH:MM:SS" → minuty od północy (godziny mogą być ≥ 24).
  int? czas(int k) {
    final z = _zakres(k);
    if (z == null || z.$2 <= z.$1) return null;
    var godziny = 0, minuty = 0, czesc = 0;
    for (var i = z.$1; i < z.$2; i++) {
      final c = _bajty[i];
      if (c == 0x3A) {
        czesc += 1;
        if (czesc == 2) break;
        continue;
      }
      final cyfra = c - 48;
      if (cyfra < 0 || cyfra > 9) return null;
      if (czesc == 0) {
        godziny = godziny * 10 + cyfra;
      } else {
        minuty = minuty * 10 + cyfra;
      }
    }
    return czesc >= 1 ? godziny * 60 + minuty : null;
  }
}
