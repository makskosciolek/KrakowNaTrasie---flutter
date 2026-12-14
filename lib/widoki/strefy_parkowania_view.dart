// Strefy płatnego parkowania w Krakowie: mapa sektorów A/B/C, parkomaty wybranego sektora, cennik i stan
// „teraz płatne / bez opłat”, kalkulator, najbliższy parkomat, „Mój postój” (położenie auta) i bilet parkingowy.
// (Kompas do parkomatu z wersji Swift pominięty – Windows i przeglądarka nie mają kompasu; jest odległość
// i trasa piesza w mapach.)

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../baza/pamiec.dart';
import '../baza/parking_krakow.dart';
import '../baza/taryfa_parkingowa.dart';
import 'bilety.dart';
import 'kolory.dart';
import 'wspolne.dart';

class StrefyParkowaniaView extends StatefulWidget {
  const StrefyParkowaniaView({super.key, this.wbudowany = false});

  /// true – w zakładce Mapa (bez własnego paska tytułu).
  final bool wbudowany;

  @override
  State<StrefyParkowaniaView> createState() => _StrefyParkowaniaViewState();
}

class _StrefyParkowaniaViewState extends State<StrefyParkowaniaView> {
  static const _krakow = LatLng(50.057, 19.944);
  final _kamera = MapController();
  ParkingKrakow _dane = ParkingKrakow();
  Position? _pomiar;
  String? _wybor; // id sektora; '' = punkt poza strefą
  bool _szczegoly = false;
  bool _zwiniety = false;
  bool _karta = false;
  int _godziny = 2;
  bool _brakZgody = false;

  String get _samochod => Pamiec.tekst('parking.auto') ?? '';

  @override
  void initState() {
    super.initState();
    _wczytaj();
  }

  Future<void> _wczytaj() async {
    final lokalne = await ParkingKrakow.lokalne();
    if (mounted) setState(() => _dane = lokalne);
    try {
      if (await Geolocator.checkPermission() case LocationPermission.always || LocationPermission.whileInUse) {
        await _lokalizuj(przyblizaj: true, cicho: true);
      }
    } catch (_) {}
    try {
      final nowe = await ParkingKrakow.odswiez();
      if (nowe != null && mounted) setState(() => _dane = nowe);
    } catch (_) {}
  }

  SektorOPP? get _tutaj {
    final p = _pomiar;
    if (p == null || p.accuracy > 100) return null;
    for (final s in _dane.sektory) {
      if (s.zawiera(LatLng(p.latitude, p.longitude))) return s;
    }
    return null;
  }

  SektorOPP? get _sektor {
    final w = _wybor;
    if (w == null) return _tutaj;
    for (final s in _dane.sektory) {
      if (s.id == w) return s;
    }
    return null;
  }

  void _wybierzPunkt(LatLng c) {
    String id = '';
    for (final s in _dane.sektory) {
      if (s.zawiera(c)) {
        id = s.id;
        break;
      }
    }
    setState(() {
      _zwiniety = false;
      _wybor = id;
    });
  }

  void _przybliz(LatLng c) {
    try {
      _kamera.move(c, 16);
    } catch (_) {}
  }

  Future<void> _lokalizuj({bool przyblizaj = true, bool cicho = false}) async {
    try {
      var z = await Geolocator.checkPermission();
      if (z == LocationPermission.denied && !cicho) z = await Geolocator.requestPermission();
      if (z != LocationPermission.always && z != LocationPermission.whileInUse) {
        if (!cicho) _komunikat('Włącz dostęp do lokalizacji albo wybierz miejsce na mapie.');
        setState(() => _brakZgody = true);
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _pomiar = p;
        _wybor = null;
        _zwiniety = false;
      });
      final tu = LatLng(p.latitude, p.longitude);
      if (przyblizaj && p.accuracy <= 100 && const Distance().as(LengthUnit.Meter, tu, const LatLng(50.06, 19.94)) < 15000) {
        _przybliz(tu);
      }
    } catch (_) {
      if (!cicho) _komunikat('Nie udało się ustalić położenia.');
    }
  }

  void _komunikat(String tekst) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Parkowanie'),
        content: Text(tekst),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
  }

  Future<void> _szukajAdresu() async {
    final pole = TextEditingController();
    final adres = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Szukaj w Krakowie'),
        content: TextField(controller: pole, autofocus: true, decoration: const InputDecoration(hintText: 'Ulica i numer')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Anuluj')),
          TextButton(onPressed: () => Navigator.pop(c, pole.text), child: const Text('Szukaj')),
        ],
      ),
    );
    if (adres == null || adres.trim().isEmpty) return;
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'q': '$adres, Kraków',
        'limit': '1',
        'accept-language': 'pl',
      });
      final odp = await http.get(uri, headers: {if (!kIsWeb) 'User-Agent': 'KrakowNaTrasie/1.0 (projekt studencki)'});
      final lista = odp.statusCode == 200 ? jsonDecode(utf8.decode(odp.bodyBytes)) as List : const [];
      if (lista.isEmpty) throw Exception();
      final m = lista.first as Map<String, dynamic>;
      final c = LatLng(double.parse('${m['lat']}'), double.parse('${m['lon']}'));
      _wybierzPunkt(c);
      _przybliz(c);
    } catch (_) {
      _komunikat('Nie znaleziono adresu. Sprawdź pisownię i połączenie z internetem.');
    }
  }

  LatLng? get _auto {
    final p = _samochod.split(',').map(double.tryParse).toList();
    if (p.length != 2 || p[0] == null || p[1] == null) return null;
    return LatLng(p[0]!, p[1]!);
  }

  static LatLng _srodek(List<LatLng> punkty) {
    var s = 0.0, d = 0.0;
    for (final p in punkty) {
      s += p.latitude;
      d += p.longitude;
    }
    return LatLng(s / punkty.length, d / punkty.length);
  }

  @override
  Widget build(BuildContext context) {
    final tresc = Column(children: [
      Expanded(child: _mapa()),
      Container(color: Kolory.tloKarty(context), child: SafeArea(top: false, child: _panel())),
    ]);
    if (widget.wbudowany) return tresc;
    return Scaffold(
      appBar: pasekTytulu(context, tytul: 'Strefy parkowania', akcje: [
        IconButton(tooltip: 'Szukaj adresu', icon: const Icon(Icons.search), onPressed: _szukajAdresu),
        IconButton(
            tooltip: 'Cały Kraków',
            icon: const Icon(Icons.map_outlined),
            onPressed: () {
              try {
                _kamera.move(_krakow, 12.5);
              } catch (_) {}
            }),
      ]),
      body: tresc,
    );
  }

  Widget _mapa() {
    final aktywny = _sektor?.id;
    final auto = _auto;
    final p = _pomiar;
    return Stack(children: [
      PrzyblizanieGestem(
        kamera: _kamera,
        child: FlutterMap(
          mapController: _kamera,
          options: MapOptions(
            initialCenter: _krakow,
            initialZoom: 12.5,
            minZoom: minPrzyblizenie,
            maxZoom: maxPrzyblizenie,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onTap: (_, c) => setState(() {
              _zwiniety = true;
              _szczegoly = false;
            }),
            onLongPress: (_, c) => _wybierzPunkt(c),
          ),
          children: [
            podkladMapy(),
            PolygonLayer(polygons: [
              for (final s in _dane.sektory)
                for (final o in s.obszary)
                  Polygon(
                    points: o.first,
                    holePointsList: o.length > 1 ? o.sublist(1) : null,
                    color: s.kolor.withValues(alpha: aktywny == s.id ? 0.39 : 0.17),
                    borderColor: s.kolor,
                    borderStrokeWidth: aktywny == s.id ? 3 : 1,
                  ),
            ]),
            MarkerLayer(markers: [
              for (final s in _dane.sektory)
                Marker(
                  point: _srodek(s.obszary.first.first),
                  width: 46,
                  height: 28,
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _wybor = s.id;
                      _zwiniety = false;
                    }),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Kolory.tloKarty(context).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: s.kolor, width: 2),
                      ),
                      child: Text(s.id, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              if (aktywny != null)
                for (final pm in _dane.parkomaty.where((x) => x.sektor == aktywny))
                  Marker(
                    point: pm.punkt,
                    width: 22,
                    height: 22,
                    child: Tooltip(
                      message: pm.adres,
                      child: Container(
                        decoration: BoxDecoration(color: Kolory.markaCiemny, borderRadius: BorderRadius.circular(5)),
                        alignment: Alignment.center,
                        child: const Text('P', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
              if (auto != null)
                Marker(
                  point: auto,
                  width: 34,
                  height: 34,
                  child: Tooltip(
                    message: 'Moje auto',
                    child: CircleAvatar(
                        backgroundColor: Kolory.marka(context),
                        child: const Icon(Icons.directions_car, color: Colors.white, size: 18)),
                  ),
                ),
              if (p != null)
                Marker(
                  point: LatLng(p.latitude, p.longitude),
                  width: 18,
                  height: 18,
                  child: Container(
                    decoration: BoxDecoration(
                        color: Colors.blue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                  ),
                ),
            ]),
            const PodpisMapy(),
          ],
        ),
      ),
      Positioned(
        right: 12,
        bottom: 12,
        child: FloatingActionButton.small(
          heroTag: null,
          tooltip: 'Moja lokalizacja',
          onPressed: _lokalizuj,
          child: const Icon(Icons.my_location),
        ),
      ),
      if (widget.wbudowany)
        Positioned(
          right: 12,
          top: 12,
          child: FloatingActionButton.small(
              heroTag: null, tooltip: 'Szukaj adresu', onPressed: _szukajAdresu, child: const Icon(Icons.search)),
        ),
    ]);
  }

  String get _tytul {
    if (_dane.sektory.isEmpty) return 'Brak danych o strefach';
    if (_wybor != null) return 'Punkt poza miejską strefą';
    final p = _pomiar;
    if (p != null) return p.accuracy > 100 ? 'Niedokładna lokalizacja' : 'Poza miejską strefą';
    return _brakZgody ? 'Wybierz sektor' : 'Wybierz sektor';
  }

  Widget _panel() {
    final sektor = _sektor;
    final tutaj = _tutaj;
    final drugorzedny = TextStyle(fontSize: 12, color: Kolory.drugorzedny(context));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PanelBiletu(),
        InkWell(
          onTap: () => setState(() => _zwiniety ? _zwiniety = false : _szczegoly = !_szczegoly),
          child: SizedBox(
            height: 40,
            child: Row(children: [
              Text(sektor != null ? 'Sektor ${sektor.id}' : _tytul,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (tutaj != null)
                Text('Jesteś w ${tutaj.id}  ',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Kolory.marka(context))),
              Text(_zwiniety
                  ? 'Rozwiń'
                  : _szczegoly
                      ? 'Zwiń'
                      : 'Więcej', style: const TextStyle(fontSize: 12)),
              Icon(_szczegoly ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up),
            ]),
          ),
        ),
        if (!_zwiniety)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: _szczegoly ? 340 : (sektor == null ? 55 : 220)),
            child: SingleChildScrollView(
              child: DefaultTextStyle.merge(
                style: const TextStyle(fontSize: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (sektor != null) ...[
                    _cennik(sektor),
                    if (_pomiar != null && _pomiar!.accuracy <= 100 && tutaj?.strefa == sektor.strefa)
                      _najblizszy(_pomiar!, sektor.strefa),
                  ] else
                    const Text('Dotknij numeru sektora na mapie (albo przytrzymaj miejsce) lub użyj przycisku lokalizacji.',
                        style: TextStyle(fontSize: 14)),
                  if (_szczegoly) ...[
                    if (sektor != null)
                      Row(children: [
                        Expanded(
                          child: Text(() {
                            final t = TaryfaParkingowa(strefa: sektor.strefa, karta: _karta);
                            final koszt = t.stawki.take(math.min(3, _godziny)).fold(0, (a, b) => a + b) +
                                math.max(0, _godziny - 3) * t.stawki[3];
                            return 'Płatne godziny: $_godziny · $koszt zł';
                          }(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                        ),
                        IconButton(
                            onPressed: _godziny > 1 ? () => setState(() => _godziny--) : null,
                            icon: const Icon(Icons.remove_circle_outline)),
                        IconButton(
                            onPressed: _godziny < 13 ? () => setState(() => _godziny++) : null,
                            icon: const Icon(Icons.add_circle_outline)),
                      ]),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Karta Krakowska'),
                      value: _karta,
                      onChanged: (v) => setState(() => _karta = v),
                    ),
                    Text('Tylko dla pojazdu przypisanego do aktywnej karty. Sprawdź warunki zniżki.', style: drugorzedny),
                    _mojPostoj(),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Godziny i zasady parkowania', style: TextStyle(fontSize: 14)),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('A · codziennie 9:00–22:00 poza niedzielami handlowymi. Z Kartą wszystkie niedziele '
                            'bez opłat.\nB i C · pon.–sob. 9:00–22:00.\nW święta parkowanie jest bezpłatne.'),
                        const SizedBox(height: 6),
                        Text(
                            'Granice i parkomaty są orientacyjne. Sprawdź znaki przy miejscu postoju, zwłaszcza przy granicy '
                            'sektora. Parkingi prywatne mają własne cenniki.',
                            style: drugorzedny),
                        const SizedBox(height: 6),
                        Text('Dane mapy · ZTP Kraków / ArcGIS · pobrano ${_dane.data}', style: drugorzedny),
                        TextButton(
                          onPressed: () => otworzLink(
                              'https://zdmk.krakow.pl/parkowanie/strefa-platnego-parkowania/informacje-ogolne-i-oplaty/'),
                          child: const Text('Zasady i taryfy ZDMK'),
                        ),
                      ],
                    ),
                  ],
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _cennik(SektorOPP s) {
    final t = TaryfaParkingowa(strefa: s.strefa, karta: _karta);
    final stan = t.stan(DateTime.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(stan.platne ? 'Teraz płatne' : 'Teraz bez opłat',
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: stan.platne ? Kolory.akcent(context) : Kolory.statusAktywne(context))),
      Text(stan.opis, style: TextStyle(color: Kolory.drugorzedny(context))),
      TextButton.icon(
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: () => setState(() {
          _karta = !_karta;
          _szczegoly = true;
        }),
        icon: const Icon(Icons.swap_horiz, size: 16),
        label: Text(_karta ? 'Karta Krakowska · suma za płatne godziny' : 'Standard · suma za płatne godziny',
            style: const TextStyle(fontSize: 12)),
      ),
      Row(children: [
        for (var n = 1; n <= 4; n++)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(color: s.kolor.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(10)),
              child: Column(children: [
                Text('$n godz.', style: TextStyle(color: Kolory.drugorzedny(context))),
                Text('${t.stawki.take(n).fold(0, (a, b) => a + b)} zł',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      Text('Kolejno za godzinę: ${t.stawki[0]}, ${t.stawki[1]}, ${t.stawki[2]} zł, potem ${t.stawki[3]} zł/godz.',
          style: TextStyle(color: Kolory.drugorzedny(context))),
    ]);
  }

  Widget _najblizszy(Position p, String strefa) {
    final tu = LatLng(p.latitude, p.longitude);
    const d = Distance();
    ParkomatOPP? cel;
    double najm = double.infinity;
    for (final pm in _dane.parkomaty) {
      if (!pm.sektor.startsWith(strefa)) continue;
      final x = d.as(LengthUnit.Meter, tu, pm.punkt);
      if (x < najm) {
        najm = x;
        cel = pm;
      }
    }
    if (cel == null) return const SizedBox.shrink();
    final c = cel;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Parkomat · ok. ${najm.round()} m', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            Text(c.adres),
            Text('Karta: ${c.karta}', style: TextStyle(color: Kolory.drugorzedny(context))),
          ]),
        ),
        IconButton.filledTonal(
          tooltip: 'Trasa piesza do parkomatu',
          onPressed: () => trasaPiesza(c.punkt.latitude, c.punkt.longitude),
          icon: const Icon(Icons.directions_walk),
        ),
      ]),
      Text('Najbliższy w podstrefie $strefa w linii prostej · GPS ±${p.accuracy.round()} m',
          style: TextStyle(color: Kolory.drugorzedny(context))),
    ]);
  }

  Widget _mojPostoj() {
    final cel = _auto;
    final p = _pomiar;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(),
      const Text('Mój postój', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      if (cel != null)
        Row(children: [
          if (p != null)
            Text('Ok. ${const Distance().as(LengthUnit.Meter, LatLng(p.latitude, p.longitude), cel).round()} m  '),
          TextButton(onPressed: () => trasaPiesza(cel.latitude, cel.longitude), child: const Text('Wróć do auta')),
          const Spacer(),
          TextButton(
            onPressed: () => setState(() => Pamiec.usun('parking.auto')),
            child: Text('Usuń', style: TextStyle(color: Kolory.czerwony(context))),
          ),
        ])
      else
        TextButton.icon(
          onPressed: () async {
            await _lokalizuj(przyblizaj: false);
            final p = _pomiar;
            if (p == null || p.accuracy > 50) {
              _komunikat('Użyj przycisku lokalizacji i poczekaj na dokładniejszy sygnał GPS.');
              return;
            }
            setState(() => Pamiec.ustawTekst('parking.auto', '${p.latitude},${p.longitude}'));
          },
          icon: const Icon(Icons.directions_car),
          label: const Text('Zapamiętaj położenie auta'),
        ),
      const Divider(),
    ]);
  }
}
