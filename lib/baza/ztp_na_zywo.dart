// Pojazdy na żywo z ZTP Kraków (GTFS-RT, https://gtfs.ztp.krakow.pl, CC BY 4.0):
//  • VehiclePositions_A/T.pb – pozycje GPS pojazdów,
//  • TripUpdates_A/T.pb      – prognozy przyjazdów → opóźnienie.
// Autobusy podają opóźnienie wprost (delay), tramwaje tylko przewidywany czas –
// wtedy liczymy je sami: prognoza minus czas z rozkładu (RozkladZTP.opoznienie).
// Kursy bez GPS, ale z prognozą, pokazujemy jako „pozycja szacowana” (z rozkładu + opóźnienia).

import 'dart:convert';
import 'dart:typed_data';

import '../model/enumy.dart';
import '../model/mapa.dart';
import '../model/rozklad_jazdy.dart';
import 'ztp.dart';

class BazaZTPNaZywo {
  /// Prognozy (opóźnienia) pobieramy rzadziej niż pozycje: plik jest ~10× większy (~0,7 MB),
  /// a opóźnienia zmieniają się wolno. Pozycje – przy każdym wywołaniu (ZTP generuje je co ~4 s).
  static const prognozyCoIleSekund = 60;

  /// Ostatnie prognozy (po rodzaju) i kiedy je pobrano.
  static final Map<RodzajPojazdu, ({DateTime czas, List<PrognozaRT> prognozy})> _zapamietanePrognozy = {};

  /// Wszystkie pojazdy danego rodzaju: z GPS + szacowane (bez przyciągania do trasy – to robi ekran).
  static Future<List<Pojazd>> pojazdy(RodzajPojazdu rodzaj) async {
    final rozklad = await BazaZTP.rozklad(rodzaj);
    final wyniki = await Future.wait<Object>([
      BazaZTP.pobierzNaZywo('VehiclePositions_${rodzaj.literaPliku}.pb'),
      _prognozy(rodzaj),
    ]);
    final pozycje = GtfsRT.pozycje(wyniki[0] as Uint8List);
    final lista = polacz(rodzaj, rozklad, pozycje, wyniki[1] as List<PrognozaRT>, DateTime.now());
    // Kursy nieobecne w rozkładzie = ZTP najpewniej wydało nową wersję (trip_id znaczą już co innego).
    final zGps = lista.where((p) => !p.szacowany && p.kurs != null).toList();
    final nieznane = zGps.where((p) => p.kierunekId == null).length;
    BazaZTP.sprawdzWersje(rodzaj,
        pilne: zGps.isNotEmpty && nieznane >= BazaZTP.progNieznanychKursow * zGps.length);
    return lista;
  }

  /// Prognozy z pamięci, jeśli mają < 60 s; inaczej świeże z ZTP. Gdy pobranie się nie uda,
  /// stare (do 5 min) są lepsze niż brak – pozycje i tak pokażemy.
  static Future<List<PrognozaRT>> _prognozy(RodzajPojazdu rodzaj) async {
    final zapamietane = _zapamietanePrognozy[rodzaj];
    int wiek() => zapamietane == null ? 1000000000 : DateTime.now().difference(zapamietane.czas).inSeconds;
    if (zapamietane != null && wiek() < prognozyCoIleSekund) return zapamietane.prognozy;
    try {
      final dane = await BazaZTP.pobierzNaZywo('TripUpdates_${rodzaj.literaPliku}.pb');
      final lista = GtfsRT.prognozy(dane);
      _zapamietanePrognozy[rodzaj] = (czas: DateTime.now(), prognozy: lista);
      return lista;
    } catch (_) {
      if (zapamietane != null && wiek() < 300) return zapamietane.prognozy;
      rethrow;
    }
  }

  /// Opóźnienia kursów (trip_id → sekundy) z prognoz ZTP – do odjazdów ulubionych na ekranie Start.
  static Future<Map<String, int>> opoznieniaKursowZTP(RozkladZTP rozklad) async {
    try {
      return opoznieniaKursow(rozklad, await _prognozy(rozklad.rodzaj));
    } catch (_) {
      return const {};
    }
  }

  static Map<String, int> opoznieniaKursow(RozkladZTP rozklad, List<PrognozaRT> prognozy) {
    // 1. Opóźnienia z TripUpdates
    final opoznienia = <String, int>{};
    for (final t in prognozy) {
      final d = t.opoznienie;
      final stop = t.przystanek, czas = t.przewidywany;
      final zRozkladu = d == null && stop != null && czas != null ? rozklad.opoznienie(t.kurs, stop, czas) : null;
      if (d != null) {
        opoznienia[t.kurs] = d;
      } else if (zRozkladu != null) {
        opoznienia[t.kurs] = zRozkladu;
      } else {
        opoznienia[t.kurs] = opoznienia[t.kurs] ?? 0; // jedzie, ale bez danych o opóźnieniu
      }
    }

    // Opóźnienie > 2 h to błąd danych (np. pojazd z kursem z innego dnia) – traktujemy jak brak danych.
    return Map.fromEntries(opoznienia.entries.where((e) => e.value.abs() <= 2 * 3600));
  }

  /// Łączy pozycje GPS z prognozami ZTP (osobno od pobierania – żeby dało się to przetestować).
  static List<Pojazd> polacz(RodzajPojazdu rodzaj, RozkladZTP rozklad, List<PozycjaRT> pozycje,
      List<PrognozaRT> prognozy, DateTime teraz) {
    final opoznienia = opoznieniaKursow(rozklad, prognozy);

    // 2. Pojazdy z GPS (z poprawką kursu, gdy pojazd zgłasza nie ten kurs – patrz KorektaKursow)
    final korekty = KorektaKursow(rozklad, pozycje, opoznienia, teraz);
    final wynik = <Pojazd>[];
    final zGps = <String>{...korekty.zajeteKursy};
    for (var n = 0; n < pozycje.length; n++) {
      final p = pozycje[n];
      final korekta = korekty.wyniki[n];
      final kurs = korekta.kurs ?? p.kurs;
      final info = kurs == null ? null : rozklad.kurs(kurs);
      if (kurs != null) zGps.add(kurs);
      final pojazd = Pojazd(
        id: '${rodzaj.literaPliku}-${p.pojazd}',
        linia: info?.numerLinii ?? p.linia ?? '?',
        kierunek: info?.cel ?? '',
        jestTramwajem: rodzaj == RodzajPojazdu.tramwaj,
        szerokosc: p.szerokosc,
        dlugosc: p.dlugosc,
        kurs: kurs,
        kierunekId: info?.kierunekId,
        numerTaborowy: p.numerTaborowy,
        aktualizacja: p.czas,
        surowaSzerokosc: p.szerokosc,
        surowaDlugosc: p.dlugosc,
      );
      switch (korekta.rodzaj) {
        case RodzajKorekty.bezZmian:
          pojazd.opoznienieSekundy =
              korekty.opoznieniaWgPrzystankow[n] ?? (p.kurs == null ? null : opoznienia[p.kurs]);
        case RodzajKorekty.innyKurs:
          pojazd.opoznienieSekundy = korekta.opoznienie;
          pojazd.kursZgloszony = p.kurs;
        case RodzajKorekty.niepewne:
          pojazd.opoznienieSekundy = null;
        case RodzajKorekty.naPetli:
          pojazd.opoznienieSekundy = null;
          pojazd.naPetli = true;
      }
      wynik.add(pojazd);
    }

    // 3. Kursy bez GPS, ale z prognozą ZTP → pozycja szacowana z rozkładu
    for (final k in rozklad.kursyWTrasie(teraz, zapas: 30)) {
      if (zGps.contains(k.kurs)) continue;
      final opoznienie = opoznienia[k.kurs];
      final info = rozklad.kurs(k.kurs);
      if (opoznienie == null || info == null) continue;
      final miejsce = rozklad.szacowanePolozenie(k.kurs, k.polnoc, teraz, opoznienie);
      if (miejsce == null) continue;
      wynik.add(Pojazd(
        id: '${rodzaj.literaPliku}-kurs-${k.kurs}',
        linia: info.numerLinii,
        kierunek: info.cel,
        jestTramwajem: rodzaj == RodzajPojazdu.tramwaj,
        szerokosc: miejsce.szerokosc,
        dlugosc: miejsce.dlugosc,
        kurs: k.kurs,
        kierunekId: info.kierunekId,
        opoznienieSekundy: opoznienie,
        aktualizacja: teraz,
        szacowany: true,
      ));
    }
    return wynik;
  }
}

// MARK: - Korekta kursów

enum RodzajKorekty { bezZmian, innyKurs, niepewne, naPetli }

class WynikKorekty {
  const WynikKorekty(this.rodzaj, {this.kurs, this.opoznienie});

  static const bezZmian = WynikKorekty(RodzajKorekty.bezZmian);
  static const niepewne = WynikKorekty(RodzajKorekty.niepewne);
  static const naPetli = WynikKorekty(RodzajKorekty.naPetli);

  final RodzajKorekty rodzaj;

  /// Dopasowany kurs (tylko innyKurs).
  final String? kurs;
  final int? opoznienie;
}

/// Pojazd czasem zgłasza w GPS nie ten kurs, który faktycznie jedzie – np. poprzedni kurs tej samej linii.
/// ZTP liczy wtedy opóźnienie względem złego kursu: autobus jadący punktualnie na linii kursującej
/// co 7 min dostaje „+7 min”. Sprawdzamy więc pozycję GPS względem rozkładu:
///  • podejrzane jest opóźnienie ≥ 3 min (albo przyspieszenie) oraz dwa pojazdy na jednym kursie,
///  • szukamy kursu tego samego kierunku, który jest teraz w trasie, nie ma swojego pojazdu z GPS
///    i według rozkładu powinien być dokładnie tam, gdzie stoi pojazd,
///  • gdy taki jest – przypisujemy pojazd do niego (opóźnienie liczone z pozycji),
///  • gdy dwa pojazdy zgłaszają ten sam kurs, a dla „gorszego” nie ma innego kursu – brak danych.
/// Pojazd stojący na pętli (przy pierwszym albo ostatnim przystanku swojego kursu) czeka na odjazd i często
/// zgłasza jeszcze poprzedni kurs – nie pokazujemy mu opóźnienia, dopóki nie odjedzie z pętli.
class KorektaKursow {
  /// Tyle samo, co Pojazd.progOpoznienia – od tego opóźnienia kurs uznajemy za podejrzany.
  static const prog = 180;

  /// O tyle (s) dopasowany kurs musi być lepszy niż zgłoszony, żeby go zamienić.
  static const przewaga = 120;

  /// Wynik dla każdej pozycji (ta sama kolejność co `pozycje`).
  late final List<WynikKorekty> wyniki;

  /// Opóźnienie według przystanków (z bieżącej pozycji GPS względem rozkładu kursu) – po indeksie pozycji.
  /// Świeższe niż prognoza ZTP (pozycje co 4 s, prognozy co 60 s), więc to ono jest pokazywane;
  /// brak (np. objazd, pojazd poza trasą kursu) → opóźnienie z ZTP.
  final Map<int, int> opoznieniaWgPrzystankow = {};

  /// Kursy, których nie pokazujemy jako „pozycja szacowana”: zgłoszone przez pojazd,
  /// który przenieśliśmy na inny kurs (jego prognoza pochodzi z tego samego pojazdu).
  final Set<String> zajeteKursy = {};

  KorektaKursow(RozkladZTP rozklad, List<PozycjaRT> pozycje, Map<String, int> opoznienia, DateTime teraz) {
    wyniki = List<WynikKorekty>.filled(pozycje.length, WynikKorekty.bezZmian);

    final polnocKursu = <String, DateTime>{};
    final kursyKierunku = <String, List<String>>{};
    // zapas 120 min – żeby sprawdzić według przystanków także mocno opóźnione kursy (np. +50 min w korku)
    for (final k in rozklad.kursyWTrasie(teraz, zapas: 120)) {
      if (polnocKursu.containsKey(k.kurs)) continue;
      polnocKursu[k.kurs] = k.polnoc;
      final kierunek = rozklad.kurs(k.kurs)?.kierunekId;
      if (kierunek != null) (kursyKierunku[kierunek] ??= []).add(k.kurs);
    }
    Wspolrzedna miejsce(PozycjaRT p) => Wspolrzedna(szerokosc: p.szerokosc, dlugosc: p.dlugosc);
    int? zPozycji(String kurs, PozycjaRT p, int wskazowka) {
      final polnoc = polnocKursu[kurs];
      if (polnoc == null) return null;
      return rozklad.opoznienieZPozycji(kurs, polnoc, teraz, miejsce(p), wskazowka: wskazowka);
    }

    bool naPetli(int n) => wyniki[n].rodzaj == RodzajKorekty.naPetli;

    // Pojazdy na pętli: bez opóźnienia i bez udziału w dopasowaniu (nie blokują kursów innym pojazdom).
    for (var n = 0; n < pozycje.length; n++) {
      final k = pozycje[n].kurs;
      if (k != null && rozklad.naPetli(k, miejsce(pozycje[n]))) wyniki[n] = WynikKorekty.naPetli;
    }

    // Pojazdy zgłaszające ten sam kurs: „właściwy” to ten, którego pozycja najlepiej pasuje do prognozy ZTP.
    final pojazdyKursu = <String, List<int>>{};
    for (var n = 0; n < pozycje.length; n++) {
      final k = pozycje[n].kurs;
      if (k != null && !naPetli(n)) (pojazdyKursu[k] ??= []).add(n);
    }
    final nadmiarowe = <int>{};
    pojazdyKursu.forEach((kurs, lista) {
      if (lista.length < 2) return;
      final ztp = opoznienia[kurs] ?? 0;
      int ocena(int n) {
        final d = zPozycji(kurs, pozycje[n], ztp);
        return d == null ? 1000000000 : (d - ztp).abs();
      }

      var najlepszy = lista.first;
      for (final n in lista) {
        if (ocena(n) < ocena(najlepszy)) najlepszy = n;
      }
      nadmiarowe.addAll(lista.where((n) => n != najlepszy));
    });

    // Opóźnienie według przystanków dla zgłoszonego kursu (wskazówka = ZTP, gdy trasa wraca tą samą ulicą).
    for (var n = 0; n < pozycje.length; n++) {
      final kurs = pozycje[n].kurs;
      if (kurs == null || naPetli(n)) continue;
      final d = zPozycji(kurs, pozycje[n], opoznienia[kurs] ?? 0);
      if (d != null) opoznieniaWgPrzystankow[n] = d;
    }

    final przydzielone = <String>{}; // kursy już przydzielone przez korektę
    for (var n = 0; n < pozycje.length; n++) {
      if (naPetli(n)) continue;
      final p = pozycje[n];
      final kurs = p.kurs;
      final kierunek = kurs == null ? null : rozklad.kurs(kurs)?.kierunekId;
      if (kurs == null || kierunek == null) continue;
      final ztp = opoznieniaWgPrzystankow[n] ?? opoznienia[kurs]; // świeższe według przystanków
      final duplikat = nadmiarowe.contains(n);
      if (!duplikat && (ztp ?? 0).abs() < prog) continue;

      // Kandydaci: ten sam kierunek, w trasie, bez własnego pojazdu z GPS, zgodni z prognozą ZTP (jeśli jest).
      String? najlepszyKurs;
      int? najlepszeOpoznienie;
      for (final inny in kursyKierunku[kierunek] ?? const <String>[]) {
        if (inny == kurs || pojazdyKursu.containsKey(inny) || przydzielone.contains(inny)) continue;
        final d = zPozycji(inny, p, 0);
        if (d == null) continue;
        final prognoza = opoznienia[inny];
        if (prognoza != null && (prognoza - d).abs() > prog) continue; // ZTP widzi go gdzie indziej
        if (najlepszeOpoznienie == null || d.abs() < najlepszeOpoznienie.abs()) {
          najlepszyKurs = inny;
          najlepszeOpoznienie = d;
        }
      }

      if (najlepszyKurs != null &&
          najlepszeOpoznienie != null &&
          najlepszeOpoznienie.abs() < prog &&
          (duplikat || najlepszeOpoznienie.abs() + przewaga <= (ztp ?? 0).abs())) {
        wyniki[n] = WynikKorekty(RodzajKorekty.innyKurs, kurs: najlepszyKurs, opoznienie: najlepszeOpoznienie);
        przydzielone.add(najlepszyKurs);
        zajeteKursy.add(kurs);
      } else if (duplikat) {
        wyniki[n] = WynikKorekty.niepewne;
      }
    }
  }
}

// MARK: - GTFS-RT (tylko pola, których używamy)

class PozycjaRT {
  String? kurs;
  String? linia;
  double szerokosc = 0, dlugosc = 0;
  DateTime? czas;
  String pojazd = '';
  String numerTaborowy = '';
}

class PrognozaRT {
  String kurs = '';
  int? opoznienie; // sekundy, jeśli ZTP podało wprost
  String? przystanek; // pierwszy przystanek z prognozą
  DateTime? przewidywany; // i przewidywany czas na nim
}

class GtfsRT {
  static int _licznik = 0;

  /// FeedMessage.entity(2) → FeedEntity.vehicle(4) → VehiclePosition
  static List<PozycjaRT> pozycje(Uint8List dane) {
    final wynik = <PozycjaRT>[];
    _encje(dane, 4, (v) {
      final p = PozycjaRT();
      Protobuf.pola(v, (nr, w) {
        switch (nr) {
          case 1: // TripDescriptor
            Protobuf.pola(w.bajty, (n, x) {
              if (n == 1) p.kurs = x.tekst;
              if (n == 5) p.linia = x.tekst;
            });
          case 2: // Position
            Protobuf.pola(w.bajty, (n, x) {
              if (n == 1) p.szerokosc = x.f32;
              if (n == 2) p.dlugosc = x.f32;
            });
          case 5:
            p.czas = DateTime.fromMillisecondsSinceEpoch(w.liczba * 1000);
          case 8: // VehicleDescriptor
            Protobuf.pola(w.bajty, (n, x) {
              if (n == 1) p.pojazd = x.tekst;
              if (n == 3 || (n == 2 && p.numerTaborowy.isEmpty)) p.numerTaborowy = x.tekst;
            });
        }
      });
      if (p.pojazd.isEmpty) p.pojazd = p.kurs ?? 'p${_licznik++}';
      if (p.szerokosc != 0) wynik.add(p);
    });
    return wynik;
  }

  /// FeedMessage.entity(2) → FeedEntity.trip_update(3) → TripUpdate
  static List<PrognozaRT> prognozy(Uint8List dane) {
    final wynik = <PrognozaRT>[];
    _encje(dane, 3, (t) {
      final p = PrognozaRT();
      Protobuf.pola(t, (nr, w) {
        if (nr == 1) {
          Protobuf.pola(w.bajty, (n, x) {
            if (n == 1) p.kurs = x.tekst;
          });
        } else if (nr == 5) {
          p.opoznienie = w.int32;
        } else if (nr == 2 && p.przystanek == null && p.opoznienie == null) {
          // pierwszy StopTimeUpdate
          String? stop;
          int? opoznienie;
          DateTime? czas;
          Protobuf.pola(w.bajty, (n, x) {
            if (n == 4) stop = x.tekst;
            if (n == 2 || n == 3) {
              // arrival / departure (StopTimeEvent)
              Protobuf.pola(x.bajty, (e, y) {
                if (e == 1) opoznienie = y.int32;
                if (e == 2) czas = DateTime.fromMillisecondsSinceEpoch(y.liczba * 1000);
              });
            }
          });
          if (opoznienie != null) {
            p.opoznienie = opoznienie;
          } else if (czas != null) {
            p.przystanek = stop;
            p.przewidywany = czas;
          }
        }
      });
      if (p.kurs.isNotEmpty) wynik.add(p);
    });
    return wynik;
  }

  static void _encje(Uint8List dane, int pole, void Function(Uint8List) blok) {
    Protobuf.pola(dane, (nr, w) {
      if (nr != 2) return;
      Protobuf.pola(w.bajty, (n, x) {
        if (n == pole) blok(x.bajty);
      });
    });
  }
}

/// Minimalny czytnik formatu Protocol Buffers (varint, 32/64-bit, length-delimited).
/// Liczby liczone tak, żeby były dokładne także w przeglądarce (JavaScript ma 53 bity).
class Wartosc {
  /// Wartość liczbowa (dokładna do 2^49 – wystarcza na czasy i identyfikatory).
  int liczba = 0;

  /// Dolne 32 bity – do pól int32 (ujemne opóźnienia są zapisane na 10 bajtach).
  int niski32 = 0;
  Uint8List bajty = Uint8List(0);

  double get f32 {
    final b = ByteData(4)..setUint32(0, niski32, Endian.little);
    return b.getFloat32(0, Endian.little);
  }

  int get int32 => niski32 >= 0x80000000 ? niski32 - 0x100000000 : niski32;

  String get tekst => utf8.decode(bajty, allowMalformed: true);
}

class Protobuf {
  static const _potegi = [
    1, 128, 16384, 2097152, 268435456, 34359738368, 4398046511104, 562949953421312, //
  ];

  static void pola(Uint8List b, void Function(int nr, Wartosc w) blok) {
    var i = 0;
    final koniec = b.length;

    Wartosc varint() {
      final w = Wartosc();
      var k = 0;
      var niski = 0;
      while (true) {
        if (i >= koniec || k >= 10) throw const NiepoprawneDane('Uszkodzone dane ZTP.');
        final x = b[i];
        i += 1;
        final cyfra = x & 0x7F;
        if (k < 5) niski += cyfra * _potegi[k];
        if (k < 7) w.liczba += cyfra * _potegi[k];
        k += 1;
        if (x < 0x80) break;
      }
      w.niski32 = niski % 0x100000000;
      return w;
    }

    Wartosc staly(int n) {
      if (i + n > koniec) throw const NiepoprawneDane('Uszkodzone dane ZTP.');
      final w = Wartosc();
      var niski = 0;
      for (var k = 0; k < 4 && k < n; k++) {
        niski += b[i + k] * const [1, 256, 65536, 16777216][k];
      }
      w.niski32 = niski;
      w.liczba = niski;
      if (n == 8) {
        var wysoki = 0;
        for (var k = 4; k < 6; k++) {
          wysoki += b[i + k] * const [1, 256][k - 4];
        }
        w.liczba = niski + wysoki * 0x100000000;
      }
      i += n;
      return w;
    }

    while (i < koniec) {
      final klucz = varint().liczba;
      final typ = klucz % 8;
      final nr = klucz ~/ 8;
      Wartosc w;
      switch (typ) {
        case 0:
          w = varint();
        case 1:
          w = staly(8);
        case 5:
          w = staly(4);
        case 2:
          final dl = varint().liczba;
          if (dl < 0 || i + dl > koniec) throw const NiepoprawneDane('Uszkodzone dane ZTP.');
          w = Wartosc()..bajty = Uint8List.sublistView(b, i, i + dl);
          i += dl;
        default:
          throw const NiepoprawneDane('Nieznany format danych ZTP.');
      }
      blok(nr, w);
    }
  }
}
