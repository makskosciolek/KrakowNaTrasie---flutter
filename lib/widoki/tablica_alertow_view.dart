//
//  tablica_alertow_view.dart
//  Kraków na Trasie (Flutter) – przepisane z TablicaAlertowView.swift
//  (Krystian Długosz, 16/11/2026).
//

import 'dart:async';

import 'package:flutter/material.dart';

import 'podpowiedzi.dart';

import '../baza/baza.dart';
import '../model/enumy.dart';
import '../model/zgloszenie.dart';
import 'kolory.dart';
import 'nowe_zgloszenie_view.dart';
import 'stan_aplikacji.dart';
import 'szczegoly_zgloszenia_view.dart';
import 'udostepnianie_zgloszenia.dart';
import 'wspolne.dart';
import '../model/filtr_zgloszen.dart';
import '../model/formatowanie_daty.dart';

class TablicaAlertowView extends StatefulWidget {
  const TablicaAlertowView({super.key});

  // Przykładowe dane – zostawione do testów bez bazy (np. w podglądzie).
  static final List<Zgloszenie> przyklady = [
    Zgloszenie(
        id: '1',
        linia: '52',
        typ: TypUtrudnienia.awaria,
        opis: 'Tramwaj stoi, zerwana sieć trakcyjna',
        adres: 'Rondo Mogilskie',
        szerokosc: 50.0654,
        dlugosc: 19.9604,
        zrodlo: ZrodloZgloszenia.spolecznosc),
    Zgloszenie(
        id: '2',
        linia: '4',
        typ: TypUtrudnienia.opoznienie,
        opis: 'Opóźnienie ok. 15 minut',
        adres: 'Dworzec Główny',
        szerokosc: 50.0677,
        dlugosc: 19.9474,
        zrodlo: ZrodloZgloszenia.ztp),
    Zgloszenie(
        id: '3',
        linia: '18',
        typ: TypUtrudnienia.objazd,
        opis: 'Remont torowiska, tramwaje jadą przez Basztową',
        adres: 'Rondo Grunwaldzkie',
        szerokosc: 50.0478,
        dlugosc: 19.9301,
        zrodlo: ZrodloZgloszenia.ztp),
    Zgloszenie(
        id: '4',
        linia: '139',
        typ: TypUtrudnienia.awaria,
        opis: 'Zepsuty autobus na przystanku',
        adres: 'Plac Centralny',
        szerokosc: 50.0717,
        dlugosc: 20.0378,
        zrodlo: ZrodloZgloszenia.spolecznosc),
    Zgloszenie(
        id: '5',
        linia: '8',
        typ: TypUtrudnienia.opoznienie,
        opis: 'Korek na moście, ok. 10 minut',
        adres: 'Most Grunwaldzki',
        szerokosc: 50.0498,
        dlugosc: 19.9357,
        zrodlo: ZrodloZgloszenia.spolecznosc),
    Zgloszenie(
        id: '6',
        linia: '50',
        typ: TypUtrudnienia.objazd,
        opis: 'Wypadek, objazd przez Lubicz',
        adres: 'Rondo Matecznego',
        szerokosc: 50.0365,
        dlugosc: 19.9406,
        zrodlo: ZrodloZgloszenia.ztp),
  ];

  @override
  State<TablicaAlertowView> createState() => _TablicaAlertowViewState();
}

class _TablicaAlertowViewState extends State<TablicaAlertowView> {
  // Zgłoszenia pobierane z bazy (Supabase) przy wejściu na ekran.
  List<Zgloszenie> _zgloszenia = [];
  bool _ladowanie = true;
  String? _blad;
  final _filtr = FiltrZgloszen(); // model: model/filtr_zgloszen.dart
  Timer? _zegar; // tyka co sekundę, żeby wygasłe znikały same

  List<Zgloszenie> get _widoczne => _filtr.zastosuj(_zgloszenia);

  @override
  void initState() {
    super.initState();
    _zegar = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _pobierz(); // przy wejściu na ekran
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  Future<void> _pobierz() async {
    if (!_ladowanie) setState(() => _ladowanie = true);
    try {
      final wynik = await BazaZgloszen.pobierzWszystkie();
      if (!mounted) return;
      setState(() {
        _zgloszenia = wynik;
        _blad = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _blad = komunikatBledu(error));
    } finally {
      if (mounted) setState(() => _ladowanie = false);
    }
  }

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'alerty', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    final stan = StanScope.of(context);
    final widoczne = _widoczne;

    Widget? nakladka;
    // Komunikaty zamiast pustej listy
    if (_ladowanie && _zgloszenia.isEmpty) {
      nakladka = const Ladowanie(tekst: 'Pobieranie zgłoszeń…');
    } else if (_blad != null) {
      nakladka = PustyWidok(tytul: 'Nie udało się pobrać', ikona: Icons.wifi_off, opis: _blad);
    } else if (widoczne.isEmpty && _filtr.liczbaKryteriow > 0) {
      nakladka = const PustyWidok(
          tytul: 'Brak pasujących zgłoszeń',
          ikona: Icons.filter_alt_off,
          opis: 'Żadne zgłoszenie nie spełnia wybranych kryteriów. Wyczyść filtry w menu „Filtry”.');
    } else if (widoczne.isEmpty) {
      nakladka = const PustyWidok(
          tytul: 'Brak zgłoszeń',
          ikona: Icons.check_circle_outline,
          opis: 'Na trasach jest spokojnie.');
    }

    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(
        context,
        tytul: 'Alerty',
        akcje: [
          if (stan.biezacy.mozeZglaszac())
            Podpowiedz(
              id: 'nowe_zgloszenie',
              child: IconButton(
                tooltip: 'Dodaj zgłoszenie',
                icon: Icon(Icons.add, color: Kolory.marka(context)),
                onPressed: () => pokazArkusz(context, (_) => NoweZgloszenieView(poDodaniu: _pobierz)),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          _filtry(context),
          Expanded(
            child: Stack(
              children: [
                RefreshIndicator(
                  onRefresh: _pobierz, // przeciągnij w dół = odśwież
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(top: 8),
                    children: [
                      if (widoczne.isNotEmpty)
                        SekcjaListy(
                          bezOdstepow: true,
                          children: [for (final z in widoczne) _wiersz(context, z)],
                        ),
                    ],
                  ),
                ),
                if (nakladka != null) IgnorePointer(child: nakladka),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filtry(BuildContext context) {
    final zalogowany = StanScope.of(context).zalogowany != null;
    final ile = _filtr.liczbaKryteriow;
    final linie = FiltrZgloszen.linie(_zgloszenia);
    return Container(
      color: Kolory.tloAplikacji(context),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        Expanded(
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: true, label: Text('Aktywne')),
              ButtonSegment(value: false, label: Text('Wszystkie')),
            ],
            selected: {_filtr.tylkoAktywne},
            onSelectionChanged: (w) => setState(() => _filtr.tylkoAktywne = w.first),
          ),
        ),
        const SizedBox(width: 14),
        MenuAnchor(
          builder: (context, kontroler, _) => TextButton.icon(
            onPressed: () => kontroler.isOpen ? kontroler.close() : kontroler.open(),
            icon: const Icon(Icons.tune),
            label: Text(ile == 0 ? 'Filtry' : 'Filtry · $ile', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          menuChildren: [
            SubmenuButton(menuChildren: [
              for (final s in SortowanieZgloszen.values)
                if (zalogowany || s != SortowanieZgloszen.najwiecejPotwierdzen)
                  _opcja(s.nazwa, _filtr.sortowanie == s, () => _filtr.sortowanie = s),
            ], child: Text('Sortowanie: ${_filtr.sortowanie.nazwa}')),
            SubmenuButton(menuChildren: [
              _opcja('Wszystkie rodzaje', _filtr.typ == null, () => _filtr.typ = null),
              for (final t in TypUtrudnienia.values) _opcja(t.nazwa, _filtr.typ == t, () => _filtr.typ = t),
            ], child: Text('Rodzaj: ${_filtr.typ?.nazwa ?? 'wszystkie'}')),
            SubmenuButton(menuChildren: [
              _opcja('Wszystkie linie', _filtr.linia == null, () => _filtr.linia = null),
              for (final l in linie) _opcja('Linia $l', _filtr.linia == l, () => _filtr.linia = l),
            ], child: Text('Linia: ${_filtr.linia ?? 'wszystkie'}')),
            SubmenuButton(menuChildren: [
              _opcja('Wszystkie źródła', _filtr.zrodlo == null, () => _filtr.zrodlo = null),
              for (final z in ZrodloZgloszenia.values) _opcja(z.nazwa, _filtr.zrodlo == z, () => _filtr.zrodlo = z),
            ], child: Text('Źródło: ${_filtr.zrodlo?.nazwa ?? 'wszystkie'}')),
            _opcja('Tylko zweryfikowane', _filtr.tylkoZweryfikowane,
                () => _filtr.tylkoZweryfikowane = !_filtr.tylkoZweryfikowane),
            if (ile > 0) MenuItemButton(onPressed: () => setState(_filtr.wyczysc), child: const Text('Wyczyść filtry')),
          ],
        ),
      ]),
    );
  }

  Widget _opcja(String tekst, bool wybrana, VoidCallback ustaw) => MenuItemButton(
        leadingIcon: Icon(wybrana ? Icons.check : null, size: 18),
        onPressed: () => setState(ustaw),
        child: Text(tekst),
      );

  Widget _wiersz(BuildContext context, Zgloszenie z) {
    final kolor = z.typ.kolor(context);
    final stan = StanScope.of(context);
    final drugorzedny = TextStyle(fontSize: 12, color: Kolory.drugorzedny(context));
    return InkWell(
      onTap: () => przejdz(context, (_) => SzczegolyZgloszeniaView(zgloszenie: z)),
      onLongPress: stan.zalogowany == null ? null : () => udostepnijZgloszenie(context, z),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: kolor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Icon(z.typ.ikona, color: kolor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(z.typ.nazwa, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Kolory.markaCiemny, borderRadius: BorderRadius.circular(7)),
                  child: Text(z.linia, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                if (z.jestZweryfikowane) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.verified, size: 18, color: Kolory.marka(context)),
                ],
              ]),
              const SizedBox(height: 5),
              Text(z.adres, maxLines: 2),
              const SizedBox(height: 5),
              Row(children: [
                Text(wzglednie(z.dataDodania), style: drugorzedny),
                if (stan.zalogowany != null && z.liczbaPotwierdzen > 0) ...[
                  const SizedBox(width: 10),
                  Icon(Icons.thumb_up, size: 12, color: Kolory.drugorzedny(context)),
                  const SizedBox(width: 3),
                  Text('${z.liczbaPotwierdzen}', style: drugorzedny),
                ],
                const Spacer(),
                if (z.jestAktywne)
                  LicznikCzasu(cel: z.wygasaO, styl: drugorzedny)
                else
                  Text('Wygasło', style: drugorzedny),
              ]),
            ]),
          ),
          if (stan.zalogowany != null)
            IconButton(
              tooltip: 'Udostępnij (kopiuj tekst)',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.ios_share, size: 18, color: Kolory.marka(context)),
              onPressed: () => udostepnijZgloszenie(context, z),
            ),
        ]),
      ),
    );
  }
}
