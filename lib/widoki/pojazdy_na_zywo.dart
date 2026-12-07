import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../baza/baza.dart';
import '../baza/ztp.dart';
import '../baza/ztp_na_zywo.dart';
import '../model/mapa.dart';
import '../model/rozklad_jazdy.dart';
import 'kolory.dart';

/// Pojazdy ZTP na żywo dla mapy: pozycje co 4 s (tak często ZTP generuje plik; z widoku całego miasta co 15 s),
/// przyciąganie do trasy i ruch co sekundę wzdłuż trasy. Pojazd wysyła GPS mniej więcej co 10 s, więc między
/// odczytami przesuwamy go ze średnią prędkością z ostatnich odczytów (licząc od chwili wysłania pozycji) – RuchPojazdu.
class PojazdyNaZywo extends ChangeNotifier {
  static const coIleSekund = 4;

  /// Z widoku całego miasta przesunięć nie widać – odświeżamy rzadziej, żeby mapa nie przycinała.
  static const coIleSekundZDaleka = 15;

  /// ~150 m (w stopniach szerokości) – mniejszych przesunięć z widoku całego miasta nie pokazujemy.
  static const progKropki = 0.00135;

  /// Drobnych korekt wstecz (m) nie pokazujemy – znacznik poczeka, aż pojazd go „dogoni”.
  static const tolerancjaCofania = 50.0;

  /// Ruch co sekundę tylko przy zbliżeniu albo wybranym pojeździe – z daleka przesunięć i tak nie widać,
  /// a ~750 kropek przerysowywanych co sekundę niepotrzebnie obciąża mapę. Ustawia MapaView.
  bool ruchCoSekunde = false;

  /// Widoczny fragment mapy przy zbliżeniu (null = całe miasto). Ruch co sekundę liczymy tylko tu
  /// i dla wybranego pojazdu. Ustawia MapaView.
  ObszarMapy? obszar;
  String? wybranyId;

  /// Kiedy użytkownik ostatnio przesuwał/przybliżał mapę – w trakcie gestu nie podmieniamy pojazdów
  /// (przerysowanie setek znaczników zacinałoby przesuwanie), zaległą klatkę pokażemy zaraz po nim.
  DateTime ostatniRuchKamery = DateTime.fromMillisecondsSinceEpoch(0);
  bool _zaleglaKlatka = false;

  List<Pojazd> _pojazdy = [];

  /// Słupki przystankowe tramwajów i autobusów (z rozkładu) – do pokazania na mapie.
  final List<PrzystanekNaMapie> przystanki = [];
  DateTime? _ostatniaAktualizacja;
  String? _blad;

  bool _tramwaje = true;
  bool _autobusy = true;

  List<Pojazd> get pojazdy => _pojazdy;
  DateTime? get ostatniaAktualizacja => _ostatniaAktualizacja;
  String? get blad => _blad;

  bool get tramwaje => _tramwaje;
  set tramwaje(bool v) {
    _tramwaje = v;
    _przefiltruj();
  }

  bool get autobusy => _autobusy;
  set autobusy(bool v) {
    _autobusy = v;
    _przefiltruj();
  }

  /// Ostatnie pełne dane (przed filtrem tramwaje/autobusy).
  List<Pojazd> _wszystkie = [];

  /// Geometria tras (po id kierunku) – liczona raz.
  final Map<String, TrasaGeo> _trasy = {};
  final Map<String, KierunekLinii> _kierunki = {};

  /// Położenie przystanków wzdłuż trasy (m od początku, rosnąco) – po id kierunku.
  final Map<String, List<double>> _przystankiNaTrasie = {};

  /// Ostatnie odczyty GPS pojazdu wzdłuż trasy i prędkość z nich (po id pojazdu) – patrz RuchPojazdu.
  Map<String, _Ruch> _ruch = {};

  /// Gdzie znacznik jest teraz pokazany (żeby nie cofał się o drobne korekty).
  final Map<String, ({String kierunekId, double postep})> _pokazany = {};

  Timer? _petla;
  Timer? _petlaRuchu;
  bool _aktywna = false;
  bool _usuniety = false;

  /// Pętle odświeżania (dane co 4 s, ruch co 1 s) – działają, dopóki ekran mapy jest widoczny (zatrzymaj()).
  void start() {
    if (_aktywna) return;
    _aktywna = true;
    _petlaRuchu = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_aktywna || _usuniety) return;
      if (_zaleglaKlatka) {
        _pokazKlatke();
      } else if (ruchCoSekunde) {
        _pokazKlatke(tylkoWidoczne: true);
      }
    });
    () async {
      while (_aktywna && !_usuniety) {
        await odswiez();
        if (!_aktywna || _usuniety) break;
        await _czekaj(coIleSekund);
        // z daleka: co 15 s – ale po przybliżeniu albo wybraniu pojazdu od razu wracamy do 4 s
        var czekam = coIleSekund;
        while (!ruchCoSekunde && czekam < coIleSekundZDaleka && _aktywna && !_usuniety) {
          await _czekaj(1);
          czekam += 1;
        }
      }
    }();
  }

  Future<void> _czekaj(int sekundy) {
    final czekaj = Completer<void>();
    _petla = Timer(Duration(seconds: sekundy), czekaj.complete);
    return czekaj.future;
  }

  void zatrzymaj() {
    _aktywna = false;
    _petla?.cancel();
    _petlaRuchu?.cancel();
  }

  @override
  void dispose() {
    _usuniety = true;
    zatrzymaj();
    super.dispose();
  }

  void _zmiana() {
    if (!_usuniety) notifyListeners();
  }

  KierunekLinii? kierunek(Pojazd p) {
    final id = p.kierunekId;
    return id == null ? null : _kierunki[id];
  }

  /// Trasa wybranego pojazdu podzielona na przejechaną i pozostałą część.
  /// Gdy pojazd nie był przyciągnięty (np. jest daleko), dzielimy w najbliższym punkcie trasy.
  ({List<LatLng> przejechana, List<LatLng> pozostala})? podzialTrasy(Pojazd p) {
    final id = p.kierunekId;
    final geo = id == null ? null : _trasy[id];
    if (geo == null) return null;
    final postep = p.postepMetry ??
        geo.rzut(p.surowaSzerokosc ?? p.szerokosc, p.surowaDlugosc ?? p.dlugosc)?.postep;
    if (postep == null) return null;
    final podzial = geo.podziel(postep);
    List<LatLng> naMape(List<PunktGeo> l) => [for (final x in l) LatLng(x.szerokosc, x.dlugosc)];
    return (przejechana: naMape(podzial.przejechana), pozostala: naMape(podzial.pozostala));
  }

  Future<void> odswiez() async {
    // poprzednie po id – przyciąganie szuka rzutu w okolicy poprzedniego (słownik zamiast szukania w liście)
    final poprzednie = <String, Pojazd>{};
    for (final p in _wszystkie) {
      poprzednie.putIfAbsent(p.id, () => p);
    }
    final nowe = <Pojazd>[];
    final bledy = <String>[];
    for (final rodzaj in RodzajPojazdu.values) {
      try {
        final rozklad = await BazaZTP.rozklad(rodzaj);
        if (!przystanki.any((p) => p.rodzaj == rodzaj)) {
          przystanki.addAll(rozklad.przystanki
              .map((p) => PrzystanekNaMapie(przystanek: p, rodzaj: rodzaj, rozklad: rozklad)));
        }
        final lista = await BazaZTPNaZywo.pojazdy(rodzaj);
        // Geometria nowych tras (rzutowanie przystanków) – partiami, żeby mapa nie zamarzała
        // przy pierwszym otwarciu (to setki tras).
        final brakujace = {for (final p in lista) if (p.kierunekId != null) p.kierunekId!}
          ..removeAll(_trasy.keys);
        await _policzGeometrie(brakujace, rozklad);
        if (_usuniety) return;
        for (final p in lista) {
          nowe.add(_przyciagnij(p, poprzednie[p.id]));
        }
      } catch (error) {
        bledy.add(komunikatBledu(error));
      }
    }
    if (_usuniety) return;
    _blad = nowe.isEmpty && bledy.isNotEmpty ? bledy.first : null;
    if (nowe.isNotEmpty || bledy.isEmpty) _ostatniaAktualizacja = DateTime.now();
    _zapamietajRuch(nowe);
    _wszystkie = nowe;
    _pokazKlatke();
  }

  // MARK: Przyciąganie do trasy

  /// Geometria kierunków (łamana w metrach + położenie przystanków wzdłuż trasy).
  Future<void> _policzGeometrie(Set<String> ids, RozkladZTP rozklad) async {
    var licznik = 0;
    for (final id in ids) {
      final k = rozklad.kierunek(id);
      if (k == null) continue;
      final geo = TrasaGeo([for (final w in k.trasa) (szerokosc: w.szerokosc, dlugosc: w.dlugosc)]);
      var ostatni = double.negativeInfinity; // przystanki po kolei, każdy dalej niż poprzedni
      final naTrasie = <double>[];
      for (final s in k.przystanki) {
        final r = geo.rzut(s.polozenie.szerokosc, s.polozenie.dlugosc,
            okolo: ostatni.isFinite ? ostatni : null);
        if (r == null || r.odleglosc > TrasaGeo.progPrzyciagania || r.postep <= ostatni) continue;
        ostatni = r.postep;
        naTrasie.add(r.postep);
      }
      _kierunki[id] = k;
      _trasy[id] = geo;
      _przystankiNaTrasie[id] = naTrasie;
      if (++licznik % 25 == 0) await Future<void>.delayed(Duration.zero); // oddaj sterowanie (mapa się rysuje)
    }
  }

  Pojazd _przyciagnij(Pojazd pojazd, Pojazd? poprzedni) {
    final id = pojazd.kierunekId;
    final geo = id == null ? null : _trasy[id];
    if (geo == null) return pojazd;

    final p = pojazd;
    final stary = poprzedni?.kierunekId == id ? poprzedni : null;
    final rzut = geo.rzut(p.szerokosc, p.dlugosc, okolo: stary?.postepMetry);
    if (rzut == null) return p;
    p.odTrasyMetry = rzut.odleglosc;
    if (rzut.odleglosc <= TrasaGeo.progPrzyciagania) {
      p.szerokosc = rzut.szerokosc;
      p.dlugosc = rzut.dlugosc;
      p.postepMetry = rzut.postep;
    }
    return p;
  }

  // MARK: Płynny ruch

  /// Po nowych danych: dopisujemy nowy odczyt GPS i liczymy prędkość wzdłuż trasy (RuchPojazdu).
  void _zapamietajRuch(List<Pojazd> nowe) {
    final nowyRuch = <String, _Ruch>{};
    for (final n in nowe) {
      final id = n.kierunekId, postep = n.postepMetry, czas = n.aktualizacja;
      if (n.szacowany || id == null || postep == null || czas == null) continue;
      final odczyt = OdczytGPS(czas: czas, postep: postep);
      final r = _ruch[n.id];
      if (r == null || r.kierunekId != id) {
        nowyRuch[n.id] = _Ruch(id, [odczyt], 0); // prędkość od 2. odczytu
        continue;
      }
      if (czas.difference(r.ostatni.czas).inMilliseconds < 500) {
        nowyRuch[n.id] = r; // ten sam odczyt GPS
        continue;
      }
      final odczyty = RuchPojazdu.przytnij([...r.odczyty, odczyt]);
      nowyRuch[n.id] = _Ruch(id, odczyty, RuchPojazdu.predkosc(odczyty));
    }
    _ruch = nowyRuch;
    _pokazany.removeWhere((k, _) => !nowyRuch.containsKey(k));
  }

  Pojazd _polozenieTeraz(Pojazd p, DateTime teraz) {
    final r = _ruch[p.id];
    final geo = r == null ? null : _trasy[r.kierunekId];
    if (r == null || geo == null) return p;
    var cel = RuchPojazdu.przewidywanyPostep(
      postep: r.ostatni.postep,
      predkosc: r.predkosc,
      sekundOdOdczytu: teraz.difference(r.ostatni.czas).inMilliseconds / 1000,
      dlugoscTrasy: geo.dlugoscMetry,
      przystanki: _przystankiNaTrasie[r.kierunekId] ?? const [],
    );
    final byl = _pokazany[p.id];
    if (byl != null && byl.kierunekId == r.kierunekId && byl.postep > cel && byl.postep - cel < tolerancjaCofania) {
      cel = byl.postep;
    }
    _pokazany[p.id] = (kierunekId: r.kierunekId, postep: cel);
    final wynik = p.kopia();
    final punkt = geo.punkt(cel);
    wynik.szerokosc = punkt.szerokosc;
    wynik.dlugosc = punkt.dlugosc;
    wynik.postepMetry = cel;
    return wynik;
  }

  /// Jedna klatka: pozycje „na teraz” pojazdów (po filtrze tramwaje/autobusy).
  /// tylkoWidoczne – ruch co sekundę: przesuwamy tylko pojazdy w widocznym obszarze i wybrany,
  /// pozostałe zostają tam, gdzie były.
  void _pokazKlatke({bool tylkoWidoczne = false}) {
    final teraz = DateTime.now();
    if (teraz.difference(ostatniRuchKamery).inMilliseconds < 700) {
      // użytkownik właśnie przesuwa mapę
      _zaleglaKlatka = _zaleglaKlatka || !tylkoWidoczne;
      return;
    }
    if (!tylkoWidoczne) _zaleglaKlatka = false;
    final o = obszar;
    final List<Pojazd> lista;
    if (tylkoWidoczne && o != null) {
      lista = [
        for (final p in _pojazdy)
          o.zawiera(p.szerokosc, p.dlugosc) || p.id == wybranyId ? _polozenieTeraz(p, teraz) : p
      ];
    } else if (!ruchCoSekunde) {
      // Widok całego miasta: kropki, które przesunęły się mniej niż ~150 m i nie zmieniły koloru,
      // zostawiamy bez zmian – na tej skali i tak tego nie widać.
      final byly = <String, Pojazd>{};
      for (final p in _pojazdy) {
        byly.putIfAbsent(p.id, () => p);
      }
      lista = [
        for (final n in _filtruj(_wszystkie))
          () {
            final nowy = _polozenieTeraz(n, teraz);
            final stary = byly[n.id];
            if (stary == null ||
                stary.jestOpozniony != nowy.jestOpozniony ||
                ((stary.opoznienieSekundy ?? 0) >= 600) != ((nowy.opoznienieSekundy ?? 0) >= 600) ||
                stary.szacowany != nowy.szacowany ||
                (stary.szerokosc - nowy.szerokosc).abs() >= progKropki ||
                (stary.dlugosc - nowy.dlugosc).abs() >= progKropki * 1.55) {
              return nowy;
            }
            return stary;
          }()
      ];
    } else {
      lista = [for (final p in _filtruj(_wszystkie)) _polozenieTeraz(p, teraz)];
    }
    _pojazdy = lista;
    _zmiana();
  }

  List<Pojazd> _filtruj(List<Pojazd> lista) =>
      lista.where((p) => p.jestTramwajem ? _tramwaje : _autobusy).toList();

  void _przefiltruj() => _pokazKlatke();
}

class _Ruch {
  _Ruch(this.kierunekId, this.odczyty, this.predkosc);

  final String kierunekId;
  final List<OdczytGPS> odczyty; // rosnąco po czasie, ostatni = najświeższy
  final double predkosc; // m/s wzdłuż trasy

  OdczytGPS get ostatni => odczyty.last;
}

/// Widoczny fragment mapy (środek ± pół rozpiętości, z zapasem) – patrz PojazdyNaZywo.obszar.
class ObszarMapy {
  ObszarMapy({
    required this.szerokosc,
    required this.dlugosc,
    required double rozpietoscSzerokosci,
    required double rozpietoscDlugosci,
    double zapas = 1.5,
  })  : polSzerokosci = rozpietoscSzerokosci / 2 * zapas,
        polDlugosci = rozpietoscDlugosci / 2 * zapas;

  final double szerokosc, dlugosc;
  final double polSzerokosci, polDlugosci;

  bool zawiera(double sz, double dl) =>
      (sz - szerokosc).abs() < polSzerokosci && (dl - dlugosc).abs() < polDlugosci;
}

/// Słupek na mapie razem z rozkładem, z którego pochodzi (do tablicy odjazdów).
class PrzystanekNaMapie {
  const PrzystanekNaMapie({required this.przystanek, required this.rodzaj, required this.rozklad});

  final PrzystanekZTP przystanek;
  final RodzajPojazdu rodzaj;
  final RozkladZTP rozklad;

  String get id => '${rodzaj.literaPliku}-${przystanek.id}';
}

// MARK: - Znacznik na mapie

extension PojazdUI on Pojazd {
  /// Kolor: na czas = kolor rodzaju, opóźniony = bursztyn, mocno opóźniony (≥ 10 min) = czerwień.
  Color kolor(BuildContext c) {
    if ((opoznienieSekundy ?? 0) >= 600) return KoloryZTP.opoznienieDuze(c);
    if (jestOpozniony) return KoloryZTP.opoznienie(c);
    return jestTramwajem ? KoloryZTP.tramwaj(c) : KoloryZTP.autobus(c);
  }

  IconData get ikona {
    if (jestOpozniony) return Icons.schedule;
    return jestTramwajem ? Icons.tram : Icons.directions_bus;
  }

  String get tekstOpoznienia {
    if (naPetli) return 'na pętli – czeka na odjazd';
    final s = opoznienieSekundy;
    if (s == null) return 'brak danych o punktualności';
    final m = s ~/ 60;
    if (jestOpozniony) return 'opóźniony $m min';
    if (m >= 1) return 'prawie na czas (+$m min)';
    if (m <= -1) return 'przed czasem ${-m} min';
    return 'na czas';
  }
}

class ZnacznikPojazdu extends StatelessWidget {
  const ZnacznikPojazdu({super.key, required this.pojazd, required this.szczegoly, required this.zaznaczony});

  final Pojazd pojazd;

  /// Przy zbliżeniu: numer linii i ikona; z daleka – sama kropka.
  final bool szczegoly;
  final bool zaznaczony;

  @override
  Widget build(BuildContext context) {
    final kolor = pojazd.kolor(context);
    const cien = [BoxShadow(color: Color(0x40000000), blurRadius: 2, offset: Offset(0, 1))];
    final Widget tresc;
    if (szczegoly) {
      tresc = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: kolor.withValues(alpha: pojazd.szacowany ? 0.6 : 1),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: cien,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(pojazd.ikona, size: 11, color: Colors.white),
            const SizedBox(width: 3),
            Text(pojazd.linia,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
            if (pojazd.jestOpozniony) ...[
              const SizedBox(width: 3),
              Text('+${pojazd.opoznienieMinuty}',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
            ],
          ],
        ),
      );
    } else {
      tresc = Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: kolor.withValues(alpha: pojazd.szacowany ? 0.5 : 1),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          // bez cienia – na ~750 kropkach z daleka mocno spowalnia mapę
        ),
      );
    }
    return Semantics(
      label: '${pojazd.jestTramwajem ? 'Tramwaj' : 'Autobus'} ${pojazd.linia}, ${pojazd.tekstOpoznienia}',
      child: Center(child: Transform.scale(scale: zaznaczony ? 1.3 : 1, child: tresc)),
    );
  }
}

/// Półprzezroczyste tło kart na mapie (`.regularMaterial`).
BoxDecoration tloKartyNaMapie(BuildContext context) => BoxDecoration(
      color: Kolory.tloKarty(context).withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(20),
      boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 12, offset: Offset(0, 4))],
    );

// MARK: - Karta wybranego pojazdu

class KartaPojazdu extends StatelessWidget {
  const KartaPojazdu({super.key, required this.pojazd, required this.zamknij});

  final Pojazd pojazd;
  final VoidCallback zamknij;

  String _dwa(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final p = pojazd;
    final tekst = p.tekstOpoznienia;
    final szary = Kolory.drugorzedny(context);
    final Color kolorStanu = p.opoznienieSekundy == null
        ? szary
        : (p.jestOpozniony ? p.kolor(context) : Kolory.statusAktywne(context));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: tloKartyNaMapie(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.jestTramwajem ? KoloryZTP.tramwaj(context) : KoloryZTP.autobus(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(p.linia,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.kierunek.isEmpty ? 'Kierunek nieznany' : '→ ${p.kierunek}',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      [p.jestTramwajem ? 'Tramwaj' : 'Autobus', p.numerTaborowy]
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
                      style: TextStyle(fontSize: 12, color: szary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Zamknij',
                onPressed: zamknij,
                icon: Icon(Icons.cancel, size: 26, color: szary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(p.naPetli ? Icons.pause_circle : (p.jestOpozniony ? Icons.schedule : Icons.check_circle),
                  size: 18, color: kolorStanu),
              const SizedBox(width: 6),
              Text(tekst.substring(0, 1).toUpperCase() + tekst.substring(1),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kolorStanu)),
            ],
          ),
          if (p.szacowany) ...[
            const SizedBox(height: 10),
            _info(context, Icons.location_off, 'Pojazd nie wysyła GPS – pozycja szacowana z rozkładu i opóźnienia'),
          ] else if ((p.odTrasyMetry ?? 0) > TrasaGeo.progPrzyciagania) ...[
            const SizedBox(height: 10),
            _info(context, Icons.assistant_direction, 'GPS ${p.odTrasyMetry!.toInt()} m od trasy – możliwy objazd'),
          ],
          if (p.naPetli) ...[
            const SizedBox(height: 10),
            _info(context, Icons.u_turn_right,
                'Opóźnienie pokażemy po odjeździe z pętli, gdy dopasujemy pojazd do kursu'),
          ],
          if (p.kursZgloszony != null) ...[
            const SizedBox(height: 10),
            _info(context, Icons.sync_alt,
                'Pojazd zgłaszał inny kurs – punktualność liczona dla kursu dopasowanego po położeniu'),
          ],
          if (p.aktualizacja != null) ...[
            const SizedBox(height: 10),
            Text(
              'Pozycja z ${_dwa(p.aktualizacja!.hour)}:${_dwa(p.aktualizacja!.minute)}:${_dwa(p.aktualizacja!.second)}',
              style: TextStyle(fontSize: 11, color: szary.withValues(alpha: 0.7)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _info(BuildContext context, IconData ikona, String tekst) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikona, size: 14, color: Kolory.drugorzedny(context)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(tekst, style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
          ),
        ],
      );
}

// MARK: - Przystanek na mapie

class ZnacznikPrzystanku extends StatelessWidget {
  const ZnacznikPrzystanku({super.key, required this.rodzaj, required this.zaznaczony});

  final RodzajPojazdu rodzaj;
  final bool zaznaczony;

  @override
  Widget build(BuildContext context) {
    final r = zaznaczony ? 16.0 : 9.0;
    return Center(
      child: Container(
        width: r,
        height: r,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: rodzaj.kolor(context), width: 2),
        ),
      ),
    );
  }
}

/// Tablica odjazdów przystanku: najbliższe odjazdy wszystkich linii (rozkład planowy).
class KartaPrzystanku extends StatefulWidget {
  const KartaPrzystanku({super.key, required this.slupek, required this.zamknij});

  final PrzystanekNaMapie slupek;
  final VoidCallback zamknij;

  @override
  State<KartaPrzystanku> createState() => _KartaPrzystankuState();
}

class _KartaPrzystankuState extends State<KartaPrzystanku> {
  Timer? _zegar;

  @override
  void initState() {
    super.initState();
    // co 30 s odświeżamy „za X min”
    _zegar = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  String _zaIle(Odjazd o, DateTime teraz) {
    final m = o.zaIleMinut(teraz);
    return m == 0 ? 'teraz' : (m < 60 ? '$m min' : o.tekst);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.slupek;
    final teraz = DateTime.now();
    final odjazdy = s.rozklad.odjazdyZPrzystanku(s.przystanek, teraz, ile: 6);
    final szary = Kolory.drugorzedny(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: tloKartyNaMapie(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: s.rodzaj.kolor(context), borderRadius: BorderRadius.circular(9)),
                child: Icon(s.rodzaj.ikona, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.przystanek.nazwa, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    Text(
                      'Słupek ${s.przystanek.numerSlupka} · linie: '
                      '${s.rozklad.liniePrzystanku(s.przystanek).map((l) => l.numer).join(', ')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: szary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Zamknij',
                onPressed: widget.zamknij,
                icon: Icon(Icons.cancel, size: 26, color: szary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (odjazdy.isEmpty)
            Text('Brak odjazdów w najbliższym czasie.', style: TextStyle(fontSize: 15, color: szary)),
          for (final o in odjazdy)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 38, minHeight: 24),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(color: o.linia.kolor(context), borderRadius: BorderRadius.circular(6)),
                    child: Text(o.linia.numer,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(o.odjazd.cel,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                  ),
                  Text(_zaIle(o.odjazd, teraz),
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()])),
                ],
              ),
            ),
          Text('Rozkład planowy ZTP', style: TextStyle(fontSize: 11, color: szary.withValues(alpha: 0.7))),
        ],
      ),
    );
  }
}
