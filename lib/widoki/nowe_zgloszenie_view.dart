import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'trasy_wspolne.dart' show WczytaneRozklady;

import 'podpowiedzi.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../baza/baza.dart';
import '../model/enumy.dart';
import '../model/zgloszenie.dart';
import 'kolory.dart';
import 'lokalizacja.dart';
import 'stan_aplikacji.dart';
import 'wspolne.dart';

/// Formularz dodawania zgłoszenia (tylko zalogowany Zgłaszający / Kierowca).
/// Miejsce wybiera się stuknięciem w mapę – adres uzupełnia się sam.
class NoweZgloszenieView extends StatefulWidget {
  const NoweZgloszenieView({super.key, this.poDodaniu});

  /// Wywoływane po udanym zapisie – tablica się odświeża.
  final Future<void> Function()? poDodaniu;

  /// Środek Krakowa (Rynek Główny) – początkowy widok mapy.
  static const rynek = rynekGlowny;

  @override
  State<NoweZgloszenieView> createState() => _NoweZgloszenieViewState();
}

class _NoweZgloszenieViewState extends State<NoweZgloszenieView> {
  final _linia = TextEditingController();
  final _adres = TextEditingController();
  final _opis = TextEditingController();
  TypUtrudnienia _typ = TypUtrudnienia.opoznienie;
  bool _zapisywanie = false;
  String? _blad;

  // Mapa
  LatLng? _punkt; // wybrane miejsce (pinezka)
  final _kamera = MapController();
  double _obrot = 0;
  LatLng? _mojaPozycja; // UserAnnotation()
  String _adresZMapy = ''; // ostatni adres wpisany automatycznie
  bool _szukanieAdresu = false;
  bool _szukanieLokalizacji = false;

  bool get _czyPoprawne =>
      _liniaPoprawna && _adres.text.trim().isNotEmpty && _punkt != null;

  @override
  void initState() {
    super.initState();
    WczytaneRozklady.wspolne.wczytaj().then((_) { if (mounted) setState(() {}); });
    // pytamy o lokalizację, żeby działał przycisk „moja lokalizacja”
    Lokalizacja.zapytajOZgode().then((_) async {
      final p = await Lokalizacja.ciche();
      if (mounted && p != null) setState(() => _mojaPozycja = p);
    });
  }

  @override
  void dispose() {
    _linia.dispose();
    _adres.dispose();
    _opis.dispose();
    _kamera.dispose();
    super.dispose();
  }

  void _zamknij() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'nowe_zgloszenie', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    final marka = Kolory.marka(context);
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(
        context,
        tytul: 'Nowe zgłoszenie',
        leadingWidth: 96,
        leading: TextButton(
          onPressed: _zamknij,
          child: Text('Anuluj', style: TextStyle(fontSize: 17, color: marka)),
        ),
        akcje: [
          if (_zapisywanie)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
              ),
            )
          else
            TextButton(
              onPressed: _czyPoprawne ? _zapisz : null,
              child: Text('Dodaj',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: _czyPoprawne ? marka : Kolory.drugorzedny(context))),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 16),
        children: [
          // Na górze: duże ikony typów – stuknięcie wybiera typ (jak w Figmie).
          SekcjaListy(
            naglowek: 'Rodzaj utrudnienia',
            przezroczysta: true,
            bezOdstepow: true,
            children: [
              Row(
                children: [
                  for (final (i, t) in TypUtrudnienia.values.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _kafelTypu(context, t)),
                  ],
                ],
              ),
            ],
          ),
          SekcjaListy(naglowek: 'Linia', children: [
            TextField(
              controller: _linia,
              autocorrect: false,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 17),
              decoration: _bezRamki(context, 'Numer linii, np. 52'),
            ),
            if (_linia.text.isNotEmpty && _znaneLinie != null && !_liniaPoprawna)
              Text('Nie ma linii ${_linia.text} w rozkładzie ZTP Kraków.',
                  style: TextStyle(fontSize: 13, color: Kolory.czerwony(context)))
            else if (_linia.text.isNotEmpty && _znaneLinie != null)
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final l in WczytaneRozklady.wspolne.lista
                    .expand((r) => r.linie)
                    .where((l) => l.numer.startsWith(_linia.text) && l.numer != _linia.text)
                    .take(15))
                  ActionChip(
                      label: Text(l.numer),
                      onPressed: () => setState(() => _linia.text = l.numer)),
              ]),
          ]),
          SekcjaListy(
            naglowek: 'Miejsce',
            stopka: Text(_punkt == null
                ? 'Stuknij w mapę, aby zaznaczyć miejsce utrudnienia.'
                : 'Stuknij w inne miejsce, aby przesunąć pinezkę.'),
            children: [
              WierszBezOdstepow(child: SizedBox(height: 260, child: _mapa(context))),
              InkWell(
                onTap: _szukanieLokalizacji ? null : _uzyjMojejLokalizacji,
                child: Row(
                  children: [
                    Icon(Icons.near_me, size: 20, color: marka),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Użyj mojej lokalizacji',
                          style: TextStyle(
                              fontSize: 17,
                              color: _szukanieLokalizacji ? Kolory.drugorzedny(context) : marka)),
                    ),
                    if (_szukanieLokalizacji)
                      const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _adres,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 17),
                      decoration: _bezRamki(context, 'Przystanek / ulica'),
                    ),
                  ),
                  if (_szukanieAdresu)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ),
            ],
          ),
          SekcjaListy(naglowek: 'Opis (opcjonalnie)', children: [
            TextField(
              controller: _opis,
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontSize: 17),
              decoration: _bezRamki(context, 'Co się dzieje?'),
            ),
          ]),
          if (_blad != null)
            SekcjaListy(children: [
              Text(_blad!, style: TextStyle(fontSize: 17, color: Kolory.czerwony(context))),
            ]),
        ],
      ),
    );
  }

  InputDecoration _bezRamki(BuildContext context, String podpowiedz) => InputDecoration(
        hintText: podpowiedz,
        hintStyle: TextStyle(color: Kolory.drugorzedny(context)),
        border: InputBorder.none,
        isCollapsed: true,
      );

  // MARK: - Wybór typu

  Widget _kafelTypu(BuildContext context, TypUtrudnienia t) {
    final wybrany = _typ == t;
    final kolor = t.kolor(context);
    return AnimatedScale(
      scale: wybrany ? 1.0 : 0.97,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutBack,
      child: Material(
        color: Kolory.tloKarty(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: wybrany ? kolor : Colors.transparent, width: 2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() => _typ = t),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: wybrany ? kolor : kolor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(t.ikona, size: 26, color: wybrany ? Colors.white : kolor),
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(t.nazwa,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: wybrany ? kolor : Kolory.glowny(context))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // MARK: - Mapa

  Widget _mapa(BuildContext context) {
    final punkt = _punkt;
    return Stack(
      children: [
        PrzyblizanieGestem(
          kamera: _kamera,
          child: FlutterMap(
          mapController: _kamera,
          options: MapOptions(
            initialCenter: NoweZgloszenieView.rynek,
            initialZoom: 14.3,
              minZoom: minPrzyblizenie,
              maxZoom: maxPrzyblizenie,
            // punkt na ekranie -> współrzędne geograficzne
            onTap: (_, wsp) => _wybierz(wsp),
            onPositionChanged: (kamera, _) {
              if (kamera.rotation != _obrot) setState(() => _obrot = kamera.rotation);
            },
          ),
          children: [
            podkladMapy(),
            MarkerLayer(markers: [
              if (_mojaPozycja != null) znacznikUzytkownika(_mojaPozycja!),
              if (punkt != null)
                znacznik(
                  punkt: punkt,
                  ikona: _typ.ikona,
                  kolor: _typ.kolor(context),
                  tytul: _adres.text.isEmpty ? _typ.nazwa : _adres.text,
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
      ],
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

  Set<String>? get _znaneLinie {
    final l = WczytaneRozklady.wspolne.lista;
    return l.isEmpty ? null : {for (final r in l) for (final x in r.linie) x.numer};
  }

  bool get _liniaPoprawna {
    try {
      Zgloszenie.sprawdzLinie(_linia.text, znane: _znaneLinie);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _wybierz(LatLng wsp) {
    try {
      Zgloszenie.sprawdzMiejsce(wsp.latitude, wsp.longitude);
    } catch (e) {
      setState(() => _blad = komunikatBledu(e)); // np. Tychy – poza obszarem ZTP, pinezki nie stawiamy
      return;
    }
    setState(() {
      _punkt = wsp;
      _blad = null;
    });
    _uzupelnijAdres(wsp);
  }

  /// Pinezka w aktualnym położeniu urządzenia (pierwszy odczyt z GPS).
  Future<void> _uzyjMojejLokalizacji() async {
    setState(() => _szukanieLokalizacji = true);
    try {
      final wsp = await Lokalizacja.biezace();
      if (!mounted) return;
      if (wsp == null) {
        setState(() => _blad = 'Nie udało się ustalić lokalizacji.');
        return;
      }
      setState(() => _mojaPozycja = wsp);
      _wybierz(wsp);
      _kamera.move(wsp, 17);
    } on BrakDostepuDoLokalizacji {
      if (mounted) setState(() => _blad = 'Brak dostępu do lokalizacji – włącz go w Ustawieniach.');
    } catch (_) {
      if (mounted) setState(() => _blad = 'Nie udało się ustalić lokalizacji.');
    } finally {
      if (mounted) setState(() => _szukanieLokalizacji = false);
    }
  }

  /// Odwrotne geokodowanie: współrzędne -> nazwa ulicy.
  /// Nie nadpisuje adresu, który użytkownik wpisał ręcznie.
  Future<void> _uzupelnijAdres(LatLng wsp) async {
    if (!(_adres.text.isEmpty || _adres.text == _adresZMapy)) return;
    setState(() => _szukanieAdresu = true);
    try {
      final wynik = await Lokalizacja.adres(wsp);
      if (!mounted || wynik == null || wynik.isEmpty) return;
      if (!(_adres.text.isEmpty || _adres.text == _adresZMapy)) return;
      setState(() {
        _adres.text = wynik;
        _adresZMapy = wynik;
      });
    } finally {
      if (mounted) setState(() => _szukanieAdresu = false);
    }
  }

  // MARK: - Zapis

  Future<void> _zapisz() async {
    final stan = StanScope.read(context);
    final autor = stan.biezacy;
    if (!autor.mozeZglaszac()) {
      setState(() => _blad = 'Zaloguj się, aby dodawać zgłoszenia.');
      return;
    }
    final punkt = _punkt;
    if (punkt == null) {
      setState(() => _blad = 'Zaznacz miejsce na mapie.');
      return;
    }
    try {
      Zgloszenie.sprawdzLinie(_linia.text.trim(), znane: _znaneLinie);
      Zgloszenie.sprawdzMiejsce(punkt.latitude, punkt.longitude);
    } catch (e) {
      setState(() => _blad = komunikatBledu(e));
      return;
    }
    setState(() => _zapisywanie = true);

    final z = Zgloszenie(
      id: _noweId(),
      linia: _linia.text.trim(),
      typ: _typ,
      opis: _opis.text.trim(),
      adres: _adres.text.trim(),
      szerokosc: punkt.latitude,
      dlugosc: punkt.longitude,
      zrodlo: ZrodloZgloszenia.spolecznosc,
      autor: autor,
    );
    try {
      await BazaZgloszen.dodaj(z);
      await stan.odswiezProfil(); // nowe osiągnięcia (np. „Pierwsze zgłoszenie”)
      await widget.poDodaniu?.call();
      if (mounted) _zamknij();
    } catch (error) {
      if (mounted) setState(() => _blad = komunikatBledu(error));
    } finally {
      if (mounted) setState(() => _zapisywanie = false);
    }
  }

  /// `UUID().uuidString` – losowy identyfikator (wersja 4).
  static String _noweId() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
    final s = List.generate(16, h).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-'
            '${s.substring(16, 20)}-${s.substring(20)}'
        .toUpperCase();
  }
}
