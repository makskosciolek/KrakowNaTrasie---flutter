import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'podpowiedzi.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../baza/baza.dart';
import '../model/mapa.dart';
import '../model/rozklad_jazdy.dart';
import '../model/zgloszenie.dart';
import 'kolory.dart';
import 'lokalizacja.dart';
import 'pojazdy_na_zywo.dart';
import 'szczegoly_zgloszenia_view.dart';
import 'wspolne.dart';

/// Co pokazać na mapie (przełącznik u góry).
enum WarstwaMapy {
  wszystko('Wszystko'),
  pojazdy('Pojazdy'),
  utrudnienia('Utrudnienia');

  const WarstwaMapy(this.rawValue);
  final String rawValue;

  bool get pokazPojazdy => this != WarstwaMapy.utrudnienia;
  bool get pokazUtrudnienia => this != WarstwaMapy.pojazdy;
}

/// Mapa Krakowa: aktywne zgłoszenia + pojazdy ZTP na żywo (tramwaje i autobusy) + przystanki.
/// Stuknięcie w pinezkę = szczegóły zgłoszenia, w pojazd = karta z linią i opóźnieniem,
/// w przystanek = najbliższe odjazdy. Po zgodzie na lokalizację mapa przybliża się na okolicę.
/// Kurs z planu podróży do pokazania na mapie: pojazd (gdy jest w danych na żywo) albo przystanek wsiadania.
class KursNaMapie {
  const KursNaMapie({
    required this.kurs,
    required this.numer,
    required this.tramwaj,
    required this.przystanek,
    required this.czas,
    this.pokazPrzystanek = false,
  });

  final String kurs;
  final String numer;
  final bool tramwaj;
  final PrzystanekZTP przystanek;
  final DateTime czas;
  final bool pokazPrzystanek;

  KursNaMapie get celPrzystanku =>
      KursNaMapie(kurs: kurs, numer: numer, tramwaj: tramwaj, przystanek: przystanek, czas: czas, pokazPrzystanek: true);

  String get idPrzystanku => '${(tramwaj ? RodzajPojazdu.tramwaj : RodzajPojazdu.autobus).literaPliku}-${przystanek.id}';

  static KursNaMapie? zEtapu(PrzejazdOdcinek? etap) {
    final id = etap?.kurs;
    if (etap == null || id == null || id.isEmpty) return null;
    return KursNaMapie(
        kurs: id, numer: etap.numerLinii, tramwaj: etap.tramwaj, przystanek: etap.skad, czas: etap.odjazd);
  }

  bool pasuje(Pojazd p) => p.kurs == kurs && p.linia == numer && p.jestTramwajem == tramwaj;
}

class MapaView extends StatefulWidget {
  const MapaView({super.key, this.szukany});

  /// Kurs do odszukania (z planu podróży) – mapa przybliża się na pojazd albo przystanek.
  final KursNaMapie? szukany;

  @override
  State<MapaView> createState() => _MapaViewState();
}

class _MapaViewState extends State<MapaView> {
  List<Zgloszenie> _zgloszenia = [];
  String? _blad;
  String? _wybraneId; // id zaznaczonej pinezki
  final _lokalizacja = SledzenieLokalizacji();
  bool _wysrodkowano = false; // przybliżenie na użytkownika tylko raz na wejście
  final _kamera = MapController();
  double _obrot = 0;

  // Pojazdy na żywo
  final _naZywo = PojazdyNaZywo();
  WarstwaMapy _warstwa = WarstwaMapy.wszystko;
  String? _wybranyPojazdId;
  String? _wybranyPrzystanekId;
  LatLngBounds? _widoczny;
  Timer? _opoznienieWidoku;

  double get _rozpietosc {
    final w = _widoczny;
    return w == null ? 0.08 : (w.north - w.south).abs();
  }

  /// Numery linii pokazujemy dopiero po przybliżeniu (inaczej mapa to jedna plama).
  bool get _zblizona => _rozpietosc < 0.045;

  List<Zgloszenie> get _aktywne => _zgloszenia.where((z) => z.jestAktywne && _pasujeLinia(z.linia)).toList();

  /// Filtr linii (puste = wszystkie).
  final Set<String> _filtrLinii = {};
  bool _pasujeLinia(String numer) => _filtrLinii.isEmpty || _filtrLinii.contains(numer);
  bool _szukajKursu = true;
  String? _znaleziony;

  void _znajdzKurs() {
    final cel = widget.szukany;
    if (cel == null || cel.pokazPrzystanek || !_szukajKursu || !_pasujeLinia(cel.numer)) return;
    final pasujace = _naZywo.pojazdy.where(cel.pasuje).toList();
    if (pasujace.isEmpty) return;
    final p = pasujace.firstWhere((x) => !x.szacowany, orElse: () => pasujace.first);
    if (_znaleziony == p.id) return;
    _znaleziony = p.id;
    _wybranyPojazdId = p.id;
    _wybranyPrzystanekId = null;
    try {
      _kamera.move(LatLng(p.szerokosc, p.dlugosc), 17);
    } catch (_) {}
  }

  Future<void> _wybierzLinie() async {
    final numery = {for (final p in _naZywo.pojazdy) p.linia, ..._filtrLinii}.toList()
      ..sort((a, b) => (int.tryParse(a) ?? 9999).compareTo(int.tryParse(b) ?? 9999));
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, odswiez) => AlertDialog(
          title: Text(_filtrLinii.isEmpty ? 'Wszystkie linie' : 'Wybrane: ${_filtrLinii.length}'),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: numery.isEmpty
                  ? const Text('Pobieram linie…')
                  : Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final n in numery)
                        FilterChip(
                          label: Text(n),
                          selected: _filtrLinii.contains(n),
                          onSelected: (v) => odswiez(() => v ? _filtrLinii.add(n) : _filtrLinii.remove(n)),
                        ),
                    ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => odswiez(_filtrLinii.clear), child: const Text('Wyczyść')),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Gotowe')),
          ],
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      final cel = widget.szukany;
      if (cel != null && !_pasujeLinia(cel.numer)) _szukajKursu = false;
    });
  }

  Pojazd? get _wybranyPojazd {
    if (!_warstwa.pokazPojazdy) return null;
    for (final p in _naZywo.pojazdy) {
      if (p.id == _wybranyPojazdId) return p;
    }
    return null;
  }

  PrzystanekNaMapie? get _wybranyPrzystanek {
    if (!_warstwa.pokazPojazdy) return null;
    for (final s in _naZywo.przystanki) {
      if (s.id == _wybranyPrzystanekId) return s;
    }
    return null;
  }

  /// Przystanki dopiero przy dużym zbliżeniu i tylko w widocznym obszarze (jest ich ~3 tys.).
  List<PrzystanekNaMapie> get _widocznePrzystanki {
    final r = _widoczny;
    if (!_warstwa.pokazPojazdy || r == null || _rozpietosc >= 0.022) return const [];
    final srodek = r.center;
    final ds = (r.north - r.south).abs() * 0.6, dd = (r.east - r.west).abs() * 0.6;
    return _naZywo.przystanki.where((s) {
      final pol = s.przystanek.polozenie;
      return (s.rodzaj == RodzajPojazdu.tramwaj ? _naZywo.tramwaje : _naZywo.autobusy) &&
          (pol.szerokosc - srodek.latitude).abs() < ds &&
          (pol.dlugosc - srodek.longitude).abs() < dd;
    }).toList();
  }

  /// Przy zbliżeniu rysujemy tylko pojazdy w widocznym obszarze (z zapasem) – mapa działa płynniej.
  List<Pojazd> get _widocznePojazdy {
    if (!_warstwa.pokazPojazdy) return const [];
    final r = _widoczny;
    if (!_zblizona || r == null) return _naZywo.pojazdy.where((p) => _pasujeLinia(p.linia)).toList();
    final srodek = r.center;
    final ds = (r.north - r.south).abs() * 0.75, dd = (r.east - r.west).abs() * 0.75;
    return _naZywo.pojazdy
        .where((p) =>
            _pasujeLinia(p.linia) &&
            (p.szerokosc - srodek.latitude).abs() < ds &&
            (p.dlugosc - srodek.longitude).abs() < dd)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _naZywo.addListener(_odswiezWidok);
    _lokalizacja.addListener(_przyblizNaUzytkownika);
    final cel = widget.szukany;
    if (cel != null) {
      _warstwa = WarstwaMapy.pojazdy;
      if (cel.pokazPrzystanek) {
        _szukajKursu = false;
        _wybranyPrzystanekId = cel.idPrzystanku;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          try {
            _kamera.move(LatLng(cel.przystanek.polozenie.szerokosc, cel.przystanek.polozenie.dlugosc), 17);
          } catch (_) {}
        });
      }
    } else {
      _lokalizacja.start(); // pierwszy raz: pytanie o zgodę
    }
    _pobierz();
    _naZywo.start(); // co 4 s nowe pozycje, ruch co 1 s; zatrzymuje się po wyjściu z mapy
  }

  @override
  void dispose() {
    _opoznienieWidoku?.cancel();
    _naZywo.removeListener(_odswiezWidok);
    _naZywo.dispose();
    _lokalizacja.removeListener(_przyblizNaUzytkownika);
    _lokalizacja.dispose();
    _kamera.dispose();
    super.dispose();
  }

  void _odswiezWidok() {
    _znajdzKurs();
    if (mounted) setState(() {});
  }

  /// Pierwsza pozycja po wejściu na mapę → przybliżenie na okolicę (ok. 1,5 km).
  /// Później już nie przesuwamy – użytkownik może swobodnie oglądać mapę.
  void _przyblizNaUzytkownika() {
    if (!mounted) return;
    setState(() {}); // kropka „tu jesteś”
    final c = _lokalizacja.polozenie;
    if (_wysrodkowano || c == null) return;
    _wysrodkowano = true;
    try {
      _kamera.move(c, 15.5);
    } catch (_) {}
  }

  Future<void> _pobierz() async {
    try {
      final wynik = await BazaZgloszen.pobierzWszystkie();
      if (!mounted) return;
      setState(() {
        _zgloszenia = wynik;
        _blad = _aktywne.isEmpty ? 'Brak aktywnych utrudnień' : null;
      });
    } catch (error) {
      if (mounted) setState(() => _blad = komunikatBledu(error));
    }
  }

  Future<void> _pokaz(Zgloszenie z) async {
    setState(() => _wybraneId = z.id);
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5, // .presentationDetents([.medium, .large])
        minChildSize: 0.25,
        maxChildSize: 1.0,
        snap: true,
        snapSizes: const [0.5],
        builder: (kontekst, przewijanie) => ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          child: SzczegolyZgloszeniaView(zgloszenie: z, przewijanie: przewijanie),
        ),
      ),
    );
    if (mounted) setState(() => _wybraneId = null);
  }

  /// Ruch co sekundę tylko przy zbliżeniu (dla widocznego obszaru) albo dla wybranego pojazdu.
  void _ustawRuch() {
    final w = _widoczny;
    _naZywo.ruchCoSekunde = _zblizona || _wybranyPojazdId != null;
    _naZywo.wybranyId = _wybranyPojazdId;
    _naZywo.obszar = _zblizona && w != null
        ? ObszarMapy(
            szerokosc: w.center.latitude,
            dlugosc: w.center.longitude,
            rozpietoscSzerokosci: (w.north - w.south).abs(),
            rozpietoscDlugosci: (w.east - w.west).abs())
        : ObszarMapy(szerokosc: 0, dlugosc: 0, rozpietoscSzerokosci: 0, rozpietoscDlugosci: 0); // z daleka: tylko wybrany
  }

  void _zmianaWidoku(MapCamera kamera) {
    _naZywo.ostatniRuchKamery = DateTime.now();
    if (kamera.rotation != _obrot) setState(() => _obrot = kamera.rotation);
    // odpowiednik onMapCameraChange(frequency: .onEnd)
    _opoznienieWidoku?.cancel();
    _opoznienieWidoku = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _widoczny = kamera.visibleBounds);
    });
  }

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'mapa', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    _ustawRuch(); // zależy od zbliżenia i wybranego pojazdu – oba zmieniają się przez setState
    final wybranyPojazd = _wybranyPojazd;
    final wybranyPrzystanek = _wybranyPrzystanek;
    final mojaPozycja = _lokalizacja.polozenie;

    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(
        context,
        akcje: [_menuWarstw(context)],
      ).copyWithTitle(
        // u góry: co pokazać na mapie
        SizedBox(
          width: 270,
          child: SegmentedButton<WarstwaMapy>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
            ),
            segments: [
              for (final w in WarstwaMapy.values) ButtonSegment(value: w, label: Text(w.rawValue)),
            ],
            selected: {_warstwa},
            onSelectionChanged: (s) => setState(() => _warstwa = s.first),
          ),
        ),
      ),
      body: Stack(
        children: [
          PrzyblizanieGestem(
            kamera: _kamera,
            child: FlutterMap(
              mapController: _kamera,
              options: MapOptions(
                initialCenter: rynekGlowny, // Rynek Główny
                initialZoom: 13,
                minZoom: minPrzyblizenie,
                maxZoom: maxPrzyblizenie,
                onPositionChanged: (kamera, _) => _zmianaWidoku(kamera),
                onMapReady: () {
                  try {
                    setState(() => _widoczny = _kamera.camera.visibleBounds);
                  } catch (_) {}
                },
              ),
              children: [
                podkladMapy(),
                // trasa wybranego pojazdu: przejechana – wyblakła w białe paski, pozostała – pełny kolor
                if (wybranyPojazd != null) _trasaPojazdu(context, wybranyPojazd),
                MarkerLayer(markers: [
                  if (mojaPozycja != null) znacznikUzytkownika(mojaPozycja),
                  for (final s in _widocznePrzystanki)
                    Marker(
                      point: LatLng(s.przystanek.polozenie.szerokosc, s.przystanek.polozenie.dlugosc),
                      // dół słupka znaku wskazuje przystanek (Annotation z anchor: .bottom w wersji Swift)
                      alignment: Alignment.topCenter,
                      width: ZnacznikPrzystanku.szerokosc(s.id == _wybranyPrzystanekId),
                      height: ZnacznikPrzystanku.wysokosc(s.id == _wybranyPrzystanekId),
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _wybranyPojazdId = null;
                          _wybranyPrzystanekId = s.id == _wybranyPrzystanekId ? null : s.id;
                        }),
                        child: Tooltip(
                          message: s.przystanek.nazwa,
                          child: ZnacznikPrzystanku(rodzaj: s.rodzaj, zaznaczony: s.id == _wybranyPrzystanekId),
                        ),
                      ),
                    ),
                  if (_warstwa.pokazUtrudnienia)
                    for (final z in _aktywne)
                      znacznik(
                        punkt: LatLng(z.szerokosc, z.dlugosc),
                        ikona: z.typ.ikona,
                        kolor: z.typ.kolor(context),
                        tytul: 'Linia ${z.linia}',
                        wybrany: z.id == _wybraneId,
                        naStukniecie: () => _pokaz(z),
                      ),
                  for (final p in _widocznePojazdy) _znacznikPojazdu(p),
                ]),
                const PodpisMapy(),
              ],
            ),
          ),
          KontrolkiMapy(
            kamera: _kamera,
            obrot: _obrot,
            naPolnoc: () => _kamera.rotate(0),
            mojaLokalizacja: _pokazMnie,
          ),
          if (_warstwa.pokazPojazdy || _blad != null)
            Align(alignment: Alignment.topCenter, child: _pasekStanu(context)),
          if (wybranyPojazd != null || wybranyPrzystanek != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: wybranyPojazd != null
                      ? KartaPojazdu(
                          key: ValueKey(wybranyPojazd.id),
                          pojazd: wybranyPojazd,
                          zamknij: () => setState(() => _wybranyPojazdId = null),
                        )
                      : KartaPrzystanku(
                          key: ValueKey(wybranyPrzystanek!.id),
                          slupek: wybranyPrzystanek,
                          zamknij: () => setState(() => _wybranyPrzystanekId = null),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Marker _znacznikPojazdu(Pojazd p) {
    final szczegoly = _zblizona || p.id == _wybranyPojazdId;
    return Marker(
      point: LatLng(p.szerokosc, p.dlugosc),
      width: szczegoly ? 90 : 22,
      height: szczegoly ? 30 : 22,
      child: GestureDetector(
        onTap: () => setState(() {
          _wybranyPrzystanekId = null;
          _wybranyPojazdId = p.id == _wybranyPojazdId ? null : p.id;
        }),
        child: ZnacznikPojazdu(pojazd: p, szczegoly: szczegoly, zaznaczony: p.id == _wybranyPojazdId),
      ),
    );
  }

  Widget _trasaPojazdu(BuildContext context, Pojazd p) {
    final kolor = p.jestTramwajem ? KoloryZTP.tramwaj(context) : KoloryZTP.autobus(context);
    final podzial = _naZywo.podzialTrasy(p);
    if (podzial != null) {
      return PolylineLayer(polylines: [
        Polyline(
          points: podzial.przejechana,
          color: kolor.withValues(alpha: 0.35),
          strokeWidth: 7,
          strokeCap: StrokeCap.butt,
          strokeJoin: StrokeJoin.round,
        ),
        Polyline(
          points: podzial.przejechana,
          color: Colors.white.withValues(alpha: 0.9),
          strokeWidth: 3,
          strokeCap: StrokeCap.butt,
          strokeJoin: StrokeJoin.round,
          pattern: StrokePattern.dashed(segments: const [5, 6]),
        ),
        Polyline(
          points: podzial.pozostala,
          color: Colors.white,
          strokeWidth: 9,
          strokeCap: StrokeCap.round,
          strokeJoin: StrokeJoin.round,
        ),
        Polyline(
          points: podzial.pozostala,
          color: kolor,
          strokeWidth: 6,
          strokeCap: StrokeCap.round,
          strokeJoin: StrokeJoin.round,
        ),
      ]);
    }
    final k = _naZywo.kierunek(p);
    if (k == null) return const SizedBox.shrink();
    return PolylineLayer(polylines: [
      Polyline(
        points: [for (final w in k.trasa) LatLng(w.szerokosc, w.dlugosc)],
        color: kolor.withValues(alpha: 0.7),
        strokeWidth: 5,
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
    ]);
  }

  Widget _menuWarstw(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Warstwy',
      icon: Icon(Icons.layers, color: Kolory.marka(context)),
      onSelected: (wybor) {
        switch (wybor) {
          case 'tramwaje':
            _naZywo.tramwaje = !_naZywo.tramwaje;
          case 'autobusy':
            _naZywo.autobusy = !_naZywo.autobusy;
          case 'odswiez':
            _pobierz();
            _naZywo.odswiez();
          case 'linie':
            _wybierzLinie();
          case 'wszystkie':
            setState(_filtrLinii.clear);
        }
      },
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: 'tramwaje',
          checked: _naZywo.tramwaje,
          child: const Row(children: [Icon(Icons.tram, size: 20), SizedBox(width: 8), Text('Tramwaje na żywo')]),
        ),
        CheckedPopupMenuItem(
          value: 'autobusy',
          checked: _naZywo.autobusy,
          child: const Row(
              children: [Icon(Icons.directions_bus, size: 20), SizedBox(width: 8), Text('Autobusy na żywo')]),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'linie',
          child: Row(children: [Icon(Icons.filter_list, size: 20), SizedBox(width: 8), Text('Filtruj linie')]),
        ),
        if (_filtrLinii.isNotEmpty)
          const PopupMenuItem(
            value: 'wszystkie',
            child: Row(children: [Icon(Icons.clear, size: 20), SizedBox(width: 8), Text('Wszystkie linie')]),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'odswiez',
          child: Row(children: [Icon(Icons.refresh, size: 20), SizedBox(width: 8), Text('Odśwież')]),
        ),
      ],
    );
  }

  // MARK: Pasek stanu (warstwy, na żywo, legenda)

  Widget _pasekStanu(BuildContext context) {
    final szary = Kolory.drugorzedny(context);
    final czas = _naZywo.ostatniaAktualizacja;
    String dwa(int n) => n.toString().padLeft(2, '0');
    return Container(
      margin: const EdgeInsets.only(top: 8, left: 56, right: 56),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: tloKartyNaMapie(context).copyWith(borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_warstwa.pokazPojazdy) ...[
            DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_naZywo.blad != null) ...[
                    Icon(Icons.wifi_off, size: 14, color: KoloryZTP.opoznienie(context)),
                    const SizedBox(width: 8),
                    Flexible(child: Text(_naZywo.blad!, textAlign: TextAlign.center)),
                  ] else if (czas != null) ...[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(color: Kolory.zielony, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                          '${_filtrLinii.isEmpty ? '' : 'Linie ${(_filtrLinii.toList()..sort()).join(', ')} · '}'
                          'Na żywo · ${_naZywo.pojazdy.where((p) => _pasujeLinia(p.linia)).length} pojazdów · ${dwa(czas.hour)}:${dwa(czas.minute)}'),
                    ),
                  ] else ...[
                    const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 8),
                    const Flexible(child: Text('Pobieram pojazdy z ZTP…')),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            DefaultTextStyle.merge(
              style: TextStyle(fontSize: 11, color: szary),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 13,
                      height: 8,
                      child: Stack(children: [
                        _kropka(KoloryZTP.tramwaj(context)),
                        Positioned(left: 5, child: _kropka(KoloryZTP.autobus(context))),
                      ]),
                    ),
                    const SizedBox(width: 4),
                    const Text('na czas'),
                    const SizedBox(width: 10),
                    _kropka(KoloryZTP.opoznienie(context)),
                    const SizedBox(width: 4),
                    const Text('3–9 min'),
                    const SizedBox(width: 10),
                    _kropka(KoloryZTP.opoznienieDuze(context)),
                    const SizedBox(width: 4),
                    const Text('10+ min'),
                    const SizedBox(width: 10),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: szary, width: 1.5)),
                    ),
                    const SizedBox(width: 4),
                    const Text('bez GPS'),
                  ],
                ),
              ),
            ),
          ],
          if (_blad != null && _warstwa.pokazUtrudnienia)
            Padding(
              padding: EdgeInsets.only(top: _warstwa.pokazPojazdy ? 4 : 0),
              child: Text(_blad!, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: szary)),
            ),
        ],
      ),
    );
  }

  Widget _kropka(Color kolor) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: kolor, shape: BoxShape.circle),
      );

  /// `MapUserLocationButton` – przesuń mapę na moje położenie.
  Future<void> _pokazMnie() async {
    try {
      final p = _lokalizacja.polozenie ?? await Lokalizacja.biezace();
      if (p == null || !mounted) return;
      _kamera.move(p, max(_kamera.camera.zoom, 15));
    } catch (_) {}
  }

}

extension _TytulAppBar on AppBar {
  /// AppBar z innym tytułem (pasekTytulu ustawia tylko tekst).
  AppBar copyWithTitle(Widget tytul) => AppBar(
        title: tytul,
        centerTitle: true,
        backgroundColor: backgroundColor,
        surfaceTintColor: surfaceTintColor,
        scrolledUnderElevation: scrolledUnderElevation,
        actions: actions,
        automaticallyImplyLeading: automaticallyImplyLeading,
      );
}
