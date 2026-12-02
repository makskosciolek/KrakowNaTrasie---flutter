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

/// Pojazdy ZTP na żywo dla mapy: odświeżanie co 10 s, przyciąganie do trasy
/// i płynne przesuwanie wzdłuż trasy (żeby nie „ścinały” zakrętów i nie uciekały na boki).
class PojazdyNaZywo extends ChangeNotifier {
  static const coIleSekund = 10;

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

  Timer? _petla;
  bool _aktywna = false;
  bool _usuniety = false;

  /// Pętla odświeżania – działa, dopóki ekran mapy jest widoczny (zatrzymaj()).
  void start() {
    if (_aktywna) return;
    _aktywna = true;
    () async {
      while (_aktywna && !_usuniety) {
        await odswiez();
        if (!_aktywna || _usuniety) break;
        final czekaj = Completer<void>();
        _petla = Timer(const Duration(seconds: coIleSekund), czekaj.complete);
        await czekaj.future;
      }
    }();
  }

  void zatrzymaj() {
    _aktywna = false;
    _petla?.cancel();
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
    final nowe = <Pojazd>[];
    final bledy = <String>[];
    for (final rodzaj in RodzajPojazdu.values) {
      try {
        final rozklad = await BazaZTP.rozklad(rodzaj);
        if (!przystanki.any((p) => p.rodzaj == rodzaj)) {
          przystanki.addAll(rozklad.przystanki
              .map((p) => PrzystanekNaMapie(przystanek: p, rodzaj: rodzaj, rozklad: rozklad)));
        }
        for (final p in await BazaZTPNaZywo.pojazdy(rodzaj)) {
          nowe.add(_przyciagnij(p, rozklad));
        }
      } catch (error) {
        bledy.add(komunikatBledu(error));
      }
    }
    if (_usuniety) return;
    _blad = nowe.isEmpty && bledy.isNotEmpty ? bledy.first : null;
    if (nowe.isNotEmpty || bledy.isEmpty) _ostatniaAktualizacja = DateTime.now();
    await _przesun(nowe);
  }

  // MARK: Przyciąganie do trasy

  Pojazd _przyciagnij(Pojazd pojazd, RozkladZTP rozklad) {
    final id = pojazd.kierunekId;
    if (id == null) return pojazd;
    final k = _kierunki[id] ?? rozklad.kierunek(id);
    if (k == null) return pojazd;
    _kierunki[id] = k;
    final geo = _trasy[id] ??
        TrasaGeo([for (final w in k.trasa) (szerokosc: w.szerokosc, dlugosc: w.dlugosc)]);
    _trasy[id] = geo;

    final p = pojazd;
    Pojazd? stary;
    for (final s in _wszystkie) {
      if (s.id == p.id && s.kierunekId == id) {
        stary = s;
        break;
      }
    }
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

  /// Przejście ze starych pozycji do nowych w kilku krokach. Pojazdy na trasie jadą wzdłuż niej.
  Future<void> _przesun(List<Pojazd> nowe) async {
    final stare = <String, Pojazd>{};
    for (final p in _wszystkie) {
      stare.putIfAbsent(p.id, () => p);
    }
    _wszystkie = nowe;
    const kroki = 5;
    for (var krok = 1; krok <= kroki; krok++) {
      final u = krok / kroki;
      final klatka = nowe.map((n) {
        final s = stare[n.id];
        if (s == null) return n;
        final a = s.postepMetry, b = n.postepMetry, id = n.kierunekId;
        final geo = id == null ? null : _trasy[id];
        if (a != null && b != null && s.kierunekId == n.kierunekId && geo != null && b >= a && b - a < 3000) {
          final p = n.kopia();
          final punkt = geo.punkt(a + (b - a) * u);
          p.szerokosc = punkt.szerokosc;
          p.dlugosc = punkt.dlugosc;
          return p;
        }
        return s.przesunietyDo(n, u);
      }).toList();
      _pojazdy = _filtruj(klatka);
      _zmiana();
      if (_usuniety) return;
      if (krok < kroki) await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  List<Pojazd> _filtruj(List<Pojazd> lista) =>
      lista.where((p) => p.jestTramwajem ? _tramwaje : _autobusy).toList();

  void _przefiltruj() {
    _pojazdy = _filtruj(_wszystkie);
    _zmiana();
  }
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
          boxShadow: cien,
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
              Icon(p.jestOpozniony ? Icons.schedule : Icons.check_circle, size: 18, color: kolorStanu),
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
