import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import 'podpowiedzi.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../baza/baza.dart';
import '../model/enumy.dart';
import '../model/formatowanie_daty.dart';
import '../model/zgloszenie.dart';
import 'kolory.dart';
import 'stan_aplikacji.dart';
import 'udostepnianie_zgloszenia.dart';
import 'wspolne.dart';
import '../model/os_czasu_zgloszenia.dart';

/// Szczegóły jednego zgłoszenia – po kliknięciu w wiersz na tablicy alertów.
class SzczegolyZgloszeniaView extends StatefulWidget {
  const SzczegolyZgloszeniaView({super.key, required this.zgloszenie, this.przewijanie});

  final Zgloszenie zgloszenie;

  /// Kontroler przewijania arkusza (gdy ekran jest pokazany w arkuszu na mapie).
  final ScrollController? przewijanie;

  @override
  State<SzczegolyZgloszeniaView> createState() => _SzczegolyZgloszeniaViewState();
}

class _SzczegolyZgloszeniaViewState extends State<SzczegolyZgloszeniaView> {
  // świeża wersja z bazy (po wejściu i po oddaniu głosu)
  Zgloszenie? _odswiezone;
  bool _glosowanie = false;
  String? _bladGlosu;

  Zgloszenie get _aktualne => _odswiezone ?? widget.zgloszenie;

  LatLng get _wspolrzedne => LatLng(widget.zgloszenie.szerokosc, widget.zgloszenie.dlugosc);

  @override
  void initState() {
    super.initState();
    _odswiez();
  }

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'glosowanie', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    final z = _aktualne;
    final kolor = z.typ.kolor(context);
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context, tytul: 'Linia ${z.linia}', akcje: [
        if (StanScope.of(context).zalogowany != null) PrzyciskUdostepnijZgloszenie(zgloszenie: z),
      ]),
      body: RefreshIndicator(
        onRefresh: _odswiez,
        child: ListView(
          controller: widget.przewijanie,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 16),
          children: [
            // Nagłówek: typ + linia + status
            SekcjaListy(children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(z.typ.ikona, size: 44, color: kolor),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(z.typ.nazwa,
                              style:
                                  TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: kolor)),
                          const SizedBox(height: 4),
                          Text('Linia ${z.linia}', style: const TextStyle(fontSize: 20)),
                        ],
                      ),
                    ),
                    _status(context, z),
                  ],
                ),
              ),
            ]),

            // Mapa (podgląd punktu)
            SekcjaListy(naglowek: 'Miejsce', children: [
              WierszBezOdstepow(child: _mapa(context, z)),
              WierszEtykiety(tytul: z.adres, ikona: Icons.place),
            ]),

            SekcjaListy(naglowek: 'Opis', children: [
              if (z.opis.isEmpty)
                Text('Brak opisu',
                    style: TextStyle(fontSize: 17, color: Kolory.drugorzedny(context)))
              else
                Text(z.opis, style: const TextStyle(fontSize: 17)),
            ]),

            SekcjaListy(naglowek: 'Informacje', children: [
              WierszEtykiety(
                tytul: 'Źródło',
                wartoscWidget: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(z.zrodlo.nazwa),
                    if (z.jestZweryfikowane) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.verified, size: 18, color: Kolory.marka(context)),
                    ],
                  ],
                ),
              ),
              WierszEtykiety(tytul: 'Dodano', wartosc: dataSkroconaICzas(z.dataDodania)),
              WierszEtykiety(
                tytul: z.jestAktywne ? 'Wygasa za' : 'Wygasło',
                wartoscWidget: z.jestAktywne
                    ? LicznikCzasu(
                        cel: z.wygasaO,
                        styl: TextStyle(fontSize: 17, color: Kolory.drugorzedny(context)))
                    : Text(godzina(z.wygasaO)),
              ),
              WierszEtykiety(tytul: 'Potwierdzenia', wartosc: '${z.liczbaPotwierdzen}'),
              WierszEtykiety(tytul: 'Podważenia', wartosc: '${z.liczbaPodwazen}'),
            ]),

            if (StanScope.of(context).mozeGlosowac) _sekcjaGlosowania(context, z),
            if (StanScope.of(context).zalogowany != null) _sekcjaPrzebiegu(context, z),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _mapa(BuildContext context, Zgloszenie z) {
    return SizedBox(
      height: 200,
      child: IgnorePointer(
        // .allowsHitTesting(false)
        child: FlutterMap(
          options: MapOptions(
            initialCenter: _wspolrzedne,
            initialZoom: 16,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
          ),
          children: [
            podkladMapy(),
            MarkerLayer(markers: [
              znacznik(
                punkt: _wspolrzedne,
                ikona: z.typ.ikona,
                kolor: z.typ.kolor(context),
                tytul: z.adres,
              ),
            ]),
            const PodpisMapy(),
          ],
        ),
      ),
    );
  }

  // MARK: - Głosowanie

  /// Historia zgłoszenia: oś czasu (dodanie, głosy, komentarze, wygaśnięcie / odrzucenie).
  Widget _sekcjaPrzebiegu(BuildContext context, Zgloszenie z) {
    final zdarzenia = OsCzasuZgloszenia.zdarzenia(z);
    Color kolorZdarzenia(RodzajZdarzenia r) => switch (r) {
          RodzajZdarzenia.dodano => Kolory.marka(context),
          RodzajZdarzenia.potwierdzono => Kolory.statusAktywne(context),
          RodzajZdarzenia.podwazono => TypUtrudnienia.awaria.kolor(context),
          RodzajZdarzenia.komentarz => Kolory.marka(context),
          RodzajZdarzenia.wygasa || RodzajZdarzenia.wygaslo => Kolory.statusWygasle(context),
          RodzajZdarzenia.odrzucono => Kolory.czerwony(context),
        };
    IconData ikonaZdarzenia(RodzajZdarzenia r) => switch (r) {
          RodzajZdarzenia.dodano => Icons.add,
          RodzajZdarzenia.potwierdzono => Icons.thumb_up,
          RodzajZdarzenia.podwazono => Icons.thumb_down,
          RodzajZdarzenia.komentarz => Icons.chat_bubble,
          RodzajZdarzenia.wygasa => Icons.hourglass_bottom,
          RodzajZdarzenia.wygaslo => Icons.timer_off,
          RodzajZdarzenia.odrzucono => Icons.close,
        };
    return SekcjaListy(children: [
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Historia zgłoszenia'),
        children: [
          for (var i = 0; i < zdarzenia.length; i++)
            Builder(builder: (context) {
              final e = zdarzenia[i];
              final kolor = kolorZdarzenia(e.rodzaj);
              final planowane = e.jestPlanowane();
              return Opacity(
                opacity: planowane ? 0.7 : 1,
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Column(children: [
                      Container(width: 2, height: 8, color: i == 0 ? Colors.transparent : Colors.grey.withValues(alpha: 0.3)),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                            color: planowane ? kolor.withValues(alpha: 0.15) : kolor, shape: BoxShape.circle),
                        child: Icon(ikonaZdarzenia(e.rodzaj), size: 14, color: planowane ? kolor : Colors.white),
                      ),
                      Expanded(
                          child: Container(
                              width: 2,
                              color: i == zdarzenia.length - 1 ? Colors.transparent : Colors.grey.withValues(alpha: 0.3))),
                    ]),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: 8, bottom: i == zdarzenia.length - 1 ? 0 : 14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.rodzaj.nazwa, style: TextStyle(fontWeight: FontWeight.bold, color: kolor)),
                          Text(e.opis),
                          Text('${godzina(e.data)} · ${wzglednie(e.data)}',
                              style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
                        ]),
                      ),
                    ),
                  ]),
                ),
              );
            }),
          const SizedBox(height: 8),
        ],
      ),
    ]);
  }

  Widget _sekcjaGlosowania(BuildContext context, Zgloszenie z) {
    final stan = StanScope.of(context);
    final ja = stan.biezacy;
    final mojGlos = z.glosOd(ja);
    final wylaczone = !_mozeGlosowac(z) || mojGlos != null || _glosowanie;

    final String stopka;
    Color? kolorStopki;
    if (_bladGlosu != null) {
      stopka = _bladGlosu!;
      kolorStopki = Kolory.czerwony(context);
    } else if (mojGlos != null) {
      stopka = 'Twój głos: ${mojGlos.typ.nazwa.toLowerCase()} (waga ×${mojGlos.waga}).';
    } else if (!ja.mozeGlosowac()) {
      stopka = 'Zaloguj się, aby potwierdzać lub podważać zgłoszenia.';
    } else if (z.czyAutorem(ja)) {
      stopka = 'To Twoje zgłoszenie – nie możesz na nie głosować.';
    } else if (!z.jestAktywne) {
      stopka = 'Zgłoszenie wygasło – głosowanie zamknięte.';
    } else {
      stopka = 'Twój głos ma wagę ×${ja.wagaGlosu()}. Każdy może zagłosować raz.';
    }

    return SekcjaListy(
      naglowek: 'Czy to prawda?',
      przezroczysta: true,
      bezOdstepow: true,
      stopka: Text(stopka, style: kolorStopki == null ? null : TextStyle(color: kolorStopki)),
      children: [
        Row(
          children: [
            Expanded(
              child: _przyciskGlosu(context, TypGlosu.potwierdzenie, mojGlos?.typ, wylaczone,
                  Icons.thumb_up, Kolory.statusAktywne(context), z.liczbaPotwierdzen),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _przyciskGlosu(context, TypGlosu.podwazenie, mojGlos?.typ, wylaczone,
                  Icons.thumb_down, TypUtrudnienia.awaria.kolor(context), z.liczbaPodwazen),
            ),
          ],
        ),
      ],
    );
  }

  Widget _przyciskGlosu(BuildContext context, TypGlosu typ, TypGlosu? mojTyp, bool wylaczone,
      IconData ikona, Color kolor, int liczba) {
    final wybrany = mojTyp == typ;
    final naKolorze = wybrany ? Colors.white : kolor;
    return Opacity(
      opacity: wylaczone && !wybrany ? 0.6 : 1,
      child: Material(
        color: wybrany ? kolor : kolor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: wylaczone ? null : () => _glosuj(typ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                SizedBox(
                  height: 28,
                  child: _glosowanie
                      ? Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: naKolorze),
                          ),
                        )
                      : Icon(ikona, size: 26, color: naKolorze),
                ),
                const SizedBox(height: 6),
                Text(typ == TypGlosu.potwierdzenie ? 'Potwierdzam' : 'Podważam',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: naKolorze)),
                const SizedBox(height: 6),
                Opacity(
                  opacity: 0.8,
                  child: Text('$liczba',
                      style: TextStyle(
                          fontSize: 12,
                          color: naKolorze,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _mozeGlosowac(Zgloszenie z) {
    final ja = StanScope.read(context).biezacy;
    return ja.mozeGlosowac() && z.jestAktywne && !z.czyAutorem(ja);
  }

  Future<void> _glosuj(TypGlosu typ) async {
    final z = _aktualne;
    final stan = StanScope.read(context);
    final ja = stan.biezacy;
    if (!_mozeGlosowac(z) || z.czyGlosowal(ja)) return;
    setState(() => _glosowanie = true);
    try {
      await BazaGlosow.oddaj(Glos(autor: ja, typ: typ), z.id);
      if (mounted) setState(() => _bladGlosu = null);
      await _odswiez();
      await stan.odswiezProfil(); // liczba głosów → „Aktywny głosujący”
    } catch (error) {
      if (mounted) setState(() => _bladGlosu = komunikatBledu(error));
    } finally {
      if (mounted) setState(() => _glosowanie = false);
    }
  }

  Future<void> _odswiez() async {
    if (widget.zgloszenie.id.isEmpty) return;
    try {
      final nowe = await BazaZgloszen.pobierz(widget.zgloszenie.id);
      if (nowe == null || !mounted) return;
      setState(() => _odswiezone = nowe);
    } catch (_) {}
  }

  Widget _status(BuildContext context, Zgloszenie z) {
    final aktywne = z.jestAktywne;
    final kolor = aktywne ? Kolory.statusAktywne(context) : Kolory.statusWygasle(context);
    final tekst =
        aktywne ? 'Aktywne' : (z.status == StatusZgloszenia.aktywne ? 'Wygasłe' : z.status.nazwa);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: kolor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(tekst, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: kolor)),
    );
  }
}
