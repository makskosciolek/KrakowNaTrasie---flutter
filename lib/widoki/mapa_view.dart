import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../baza/baza.dart';
import '../model/zgloszenie.dart';
import 'kolory.dart';
import 'lokalizacja.dart';
import 'szczegoly_zgloszenia_view.dart';
import 'wspolne.dart';

/// Mapa Krakowa z aktywnymi zgłoszeniami. Stuknięcie w pinezkę = szczegóły zgłoszenia.
class MapaView extends StatefulWidget {
  const MapaView({super.key});

  @override
  State<MapaView> createState() => _MapaViewState();
}

class _MapaViewState extends State<MapaView> {
  List<Zgloszenie> _zgloszenia = [];
  String? _blad;
  String? _wybraneId; // id zaznaczonej pinezki
  final _kamera = MapController();
  double _obrot = 0;
  LatLng? _mojaPozycja;

  List<Zgloszenie> get _aktywne => _zgloszenia.where((z) => z.jestAktywne).toList();

  @override
  void initState() {
    super.initState();
    Lokalizacja.zapytajOZgode().then((_) async {
      final p = await Lokalizacja.ciche();
      if (mounted && p != null) setState(() => _mojaPozycja = p);
    });
    _pobierz();
  }

  @override
  void dispose() {
    _kamera.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(
        context,
        tytul: 'Mapa utrudnień',
        akcje: [
          IconButton(
            tooltip: 'Odśwież',
            icon: Icon(Icons.refresh, color: Kolory.marka(context)),
            onPressed: _pobierz,
          ),
        ],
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
              onPositionChanged: (kamera, _) {
                if (kamera.rotation != _obrot) setState(() => _obrot = kamera.rotation);
              },
            ),
            children: [
              podkladMapy(),
              MarkerLayer(markers: [
                if (_mojaPozycja != null) znacznikUzytkownika(_mojaPozycja!),
                for (final z in _aktywne)
                  znacznik(
                    punkt: LatLng(z.szerokosc, z.dlugosc),
                    ikona: z.typ.ikona,
                    kolor: z.typ.kolor(context),
                    tytul: 'Linia ${z.linia}',
                    wybrany: z.id == _wybraneId,
                    naStukniecie: () => _pokaz(z),
                  ),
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
          if (_blad != null)
            Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, left: 60, right: 60),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Kolory.tloKarty(context).withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)],
                  ),
                  child: Text(_blad!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// `MapUserLocationButton` – przesuń mapę na moje położenie.
  Future<void> _pokazMnie() async {
    try {
      final p = await Lokalizacja.biezace();
      if (p == null || !mounted) return;
      setState(() => _mojaPozycja = p);
      _kamera.move(p, max(_kamera.camera.zoom, 15));
    } catch (_) {}
  }
}
