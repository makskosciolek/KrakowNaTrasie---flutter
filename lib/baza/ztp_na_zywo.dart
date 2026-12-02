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
  /// Wszystkie pojazdy danego rodzaju: z GPS + szacowane (bez przyciągania do trasy – to robi ekran).
  static Future<List<Pojazd>> pojazdy(RodzajPojazdu rodzaj) async {
    final rozklad = await BazaZTP.rozklad(rodzaj);
    final wyniki = await Future.wait([
      BazaZTP.pobierzNaZywo('VehiclePositions_${rodzaj.literaPliku}.pb'),
      BazaZTP.pobierzNaZywo('TripUpdates_${rodzaj.literaPliku}.pb'),
    ]);
    return _zlozPojazdy(rodzaj, rozklad, wyniki[0], wyniki[1], DateTime.now());
  }

  static List<Pojazd> _zlozPojazdy(
      RodzajPojazdu rodzaj, RozkladZTP rozklad, Uint8List pozycje, Uint8List prognozy, DateTime teraz) {
    // 1. Opóźnienia z TripUpdates
    var opoznienia = <String, int>{};
    for (final t in GtfsRT.prognozy(prognozy)) {
      final d = t.opoznienie;
      final stop = t.przystanek, czas = t.przewidywany;
      if (d != null) {
        opoznienia[t.kurs] = d;
      } else if (stop != null && czas != null && rozklad.opoznienie(t.kurs, stop, czas) != null) {
        opoznienia[t.kurs] = rozklad.opoznienie(t.kurs, stop, czas)!;
      } else {
        opoznienia[t.kurs] = opoznienia[t.kurs] ?? 0; // jedzie, ale bez danych o opóźnieniu
      }
    }

    // Opóźnienie > 2 h to błąd danych (np. pojazd z kursem z innego dnia) – traktujemy jak brak danych.
    opoznienia = Map.fromEntries(opoznienia.entries.where((e) => e.value.abs() <= 2 * 3600));

    // 2. Pojazdy z GPS
    final wynik = <Pojazd>[];
    final zGps = <String>{};
    for (final p in GtfsRT.pozycje(pozycje)) {
      final kurs = p.kurs;
      final info = kurs == null ? null : rozklad.kurs(kurs);
      if (kurs != null) zGps.add(kurs);
      wynik.add(Pojazd(
        id: '${rodzaj.literaPliku}-${p.pojazd}',
        linia: info?.numerLinii ?? p.linia ?? '?',
        kierunek: info?.cel ?? '',
        jestTramwajem: rodzaj == RodzajPojazdu.tramwaj,
        szerokosc: p.szerokosc,
        dlugosc: p.dlugosc,
        kurs: kurs,
        kierunekId: info?.kierunekId,
        opoznienieSekundy: kurs == null ? null : opoznienia[kurs],
        numerTaborowy: p.numerTaborowy,
        aktualizacja: p.czas,
        surowaSzerokosc: p.szerokosc,
        surowaDlugosc: p.dlugosc,
      ));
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
