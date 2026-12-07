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
import 'wspolne.dart';

/// Filtr tablicy.
enum FiltrZgloszen {
  aktywne('Aktywne'),
  wszystkie('Wszystkie');

  const FiltrZgloszen(this.rawValue);
  final String rawValue;
}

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
  FiltrZgloszen _filtr = FiltrZgloszen.aktywne;
  TypUtrudnienia? _typFiltr; // null = wszystkie typy
  Timer? _zegar; // tyka co sekundę, żeby wygasłe znikały same

  List<Zgloszenie> get _widoczne => _zgloszenia
      .where((z) =>
          (_filtr == FiltrZgloszen.wszystkie || z.jestAktywne) &&
          (_typFiltr == null || z.typ == _typFiltr))
      .toList();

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
        tytul: 'Tablica alertów',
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
    return Container(
      color: Kolory.tloAplikacji(context),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<FiltrZgloszen>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final f in FiltrZgloszen.values)
                  ButtonSegment(value: f, label: Text(f.rawValue)),
              ],
              selected: {_filtr},
              onSelectionChanged: (wybrane) => setState(() => _filtr = wybrane.first),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _przyciskTypu(context, null, 'Wszystkie typy'),
                for (final t in TypUtrudnienia.values) _przyciskTypu(context, t, t.nazwa),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wiersz(BuildContext context, Zgloszenie z) {
    final kolor = z.typ.kolor(context);
    return InkWell(
      onTap: () => przejdz(context, (_) => SzczegolyZgloszeniaView(zgloszenie: z)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(z.typ.ikona, size: 35, color: kolor),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(z.typ.nazwa,
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: kolor)),
                  const SizedBox(height: 4),
                  Text('Linia ${z.linia}', style: const TextStyle(fontSize: 17)),
                  const SizedBox(height: 4),
                  Text(z.adres,
                      style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
                ],
              ),
            ),
            if (z.jestAktywne)
              LicznikCzasu(
                cel: z.wygasaO,
                styl: TextStyle(fontSize: 17, color: Kolory.drugorzedny(context)),
              )
            else
              Text('Wygasło',
                  style: TextStyle(fontSize: 12, color: Kolory.statusWygasle(context))),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: Kolory.drugorzedny(context).withValues(alpha: 0.6)),
          ],
        ),
      ),
    );
  }

  Widget _przyciskTypu(BuildContext context, TypUtrudnienia? t, String nazwa) {
    final wybrany = _typFiltr == t;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: wybrany
            ? (t?.kolor(context) ?? Kolory.marka(context))
            : Kolory.drugorzedny(context).withValues(alpha: 0.15),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => setState(() => _typFiltr = t),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(nazwa,
                style: TextStyle(
                    fontSize: 15, color: wybrany ? Colors.white : Kolory.glowny(context))),
          ),
        ),
      ),
    );
  }
}
