import 'dart:async';

import 'package:flutter/material.dart';

import '../baza/powiadomienia_utrudnien.dart';
import 'bilety.dart';
import 'kolory.dart';
import 'mapa_view.dart';
import 'nowe_zgloszenie_view.dart';
import 'podpowiedzi.dart';
import 'stan_aplikacji.dart';
import 'start_view.dart';
import 'strefy_parkowania_view.dart';
import 'szczegoly_zgloszenia_view.dart';
import 'tablica_alertow_view.dart';
import 'ulubione_view.dart';
import 'wspolne.dart';

/// Zakładki dolnego paska (konto i powiadomienia są w nagłówku Startu).
enum Zakladka {
  start,
  trasy,
  mapa,
  alerty;

  String get tytul => switch (this) {
        Zakladka.start => 'Start',
        Zakladka.trasy => 'Trasy',
        Zakladka.mapa => 'Mapa',
        Zakladka.alerty => 'Alerty',
      };

  IconData get ikona => switch (this) {
        Zakladka.start => Icons.home,
        Zakladka.trasy => Icons.alt_route,
        Zakladka.mapa => Icons.map,
        Zakladka.alerty => Icons.view_list,
      };
}

/// Wysokość dolnego paska (bez wystającego przycisku „+”).
const _wysokoscPaska = 58.0;

/// O ile przycisk „+” wystaje ponad pasek.
const _wystawanie = 18.0;

/// Główny układ aplikacji – dla zalogowanego i dla gościa: zawartość wybranej zakładki + dolny pasek
/// (Start, Mapa, środkowy „+” do dodawania zgłoszenia, Trasy, Alerty).
/// Gość widzi ten sam pasek bez „+” (zgłaszać można dopiero z kontem).
class GlownyView extends StatefulWidget {
  const GlownyView({super.key});

  @override
  State<GlownyView> createState() => _GlownyViewState();
}

class _GlownyViewState extends State<GlownyView> {
  Zakladka _zakladka = Zakladka.start;
  int _odswiezenie = 0; // zmiana = ekrany pobierają dane od nowa
  StreamSubscription<PowiadomienieUtrudnienia>? _powiadomienia;
  Timer? _zegarBiletow;

  @override
  void initState() {
    super.initState();
    // nowe utrudnienia na obserwowanych liniach → baner u dołu ekranu
    _powiadomienia = PowiadomieniaUtrudnien.wspolne.nowe.listen(_pokazPowiadomienie);
    PowiadomieniaUtrudnien.wspolne.uruchom();
    // przypomnienia o biletach (KMK raz dziennie, parking przed końcem i po końcu)
    _zegarBiletow = Timer.periodic(const Duration(seconds: 30), (_) => _przypomnieniaBiletow());
    WidgetsBinding.instance.addPostFrameCallback((_) => _przypomnieniaBiletow());
  }

  @override
  void dispose() {
    _powiadomienia?.cancel();
    _zegarBiletow?.cancel();
    super.dispose();
  }

  void _pokazPowiadomienie(PowiadomienieUtrudnienia p) {
    if (!mounted) return;
    final z = p.zgloszenie;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, _wysokoscPaska + _wystawanie + 8),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p.tytul, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(p.tresc),
      ]),
      action: z == null
          ? null
          : SnackBarAction(
              label: 'Pokaż',
              onPressed: () => pokazArkusz(
                  context,
                  (c) => Scaffold(
                        appBar: pasekTytulu(c,
                            leading: TextButton(onPressed: () => Navigator.pop(c), child: const Text('Zamknij')),
                            leadingWidth: 90),
                        body: StosNawigacji(ekran: (_) => SzczegolyZgloszeniaView(zgloszenie: z)),
                      )),
            ),
    ));
  }

  void _przypomnieniaBiletow() {
    if (!mounted) return;
    final teraz = DateTime.now();
    for (final tekst in [...BiletKMK.przypomnieniaNaDzis(teraz), ...BiletParkingowy.przypomnieniaTeraz(teraz)]) {
      _pokazPowiadomienie(PowiadomienieUtrudnienia(tytul: 'Przypomnienie', tresc: tekst, linia: ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      body: Stack(
        clipBehavior: Clip.none,
        children: [
          // ekrany kończą się nad paskiem (odpowiednik .miejsceNaPasek())
          Positioned.fill(
            bottom: _wysokoscPaska + bottom,
            child: KeyedSubtree(
              key: ValueKey('${_zakladka.name}-$_odswiezenie'),
              child: _zawartosc(),
            ),
          ),
          Positioned(left: 0, right: 0, bottom: 0, child: _pasek(context, bottom)),
        ],
      ),
    );
  }

  /// Ekran wybranej zakładki.
  Widget _zawartosc() {
    switch (_zakladka) {
      case Zakladka.start:
        // ma własny stos nawigacji
        return StosNawigacji(
            ekran: (_) => StartView(
                  pokazTrasy: () => setState(() => _zakladka = Zakladka.trasy),
                  pokazAlerty: () => setState(() => _zakladka = Zakladka.alerty),
                ));
      case Zakladka.trasy:
        return StosNawigacji(ekran: (_) => const UlubioneView(trasy: true));
      case Zakladka.mapa:
        return StosNawigacji(ekran: (_) => const TrybyMapy());
      case Zakladka.alerty:
        return StosNawigacji(ekran: (_) => const TablicaAlertowView());
    }
  }

  // MARK: - Pasek

  Widget _pasek(BuildContext context, double bottom) {
    final ciemny = Kolory.ciemny(context);
    final moze = StanScope.of(context).zalogowany?.mozeZglaszac() ?? false;
    return SizedBox(
      height: _wysokoscPaska + _wystawanie + bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: _wysokoscPaska + bottom,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: (ciemny ? const Color(0xFF161618) : Colors.white).withValues(alpha: 0.96),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: bottom,
            height: _wysokoscPaska,
            child: Row(
              children: [
                Expanded(child: Podpowiedz(id: 'pasek_start', child: _przycisk(context, Zakladka.start))),
                Expanded(child: Podpowiedz(id: 'pasek_mapa', child: _przycisk(context, Zakladka.mapa))),
                if (moze) const Expanded(child: SizedBox()), // miejsce na „+”
                Expanded(child: Podpowiedz(id: 'pasek_trasy', child: _przycisk(context, Zakladka.trasy))),
                Expanded(child: Podpowiedz(id: 'pasek_alerty', child: _przycisk(context, Zakladka.alerty))),
              ],
            ),
          ),
          if (moze)
            Positioned(top: 0, left: 0, right: 0, child: Center(child: Podpowiedz(id: 'plus', child: _plus(context)))),
        ],
      ),
    );
  }

  Widget _przycisk(BuildContext context, Zakladka z) {
    final kolor = _zakladka == z ? Kolory.marka(context) : Kolory.drugorzedny(context);
    return SizedBox.expand(
      child: InkWell(
        onTap: () => setState(() => _zakladka = z),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(z.ikona, size: 24, color: kolor),
              const SizedBox(height: 4),
              Text(z.tytul, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: kolor)),
            ],
          ),
        ),
      ),
    );
  }

  /// Środkowy, wyróżniony przycisk – nowe zgłoszenie.
  Widget _plus(BuildContext context) {
    final akcent = Kolory.akcent(context);
    return Tooltip(
      message: 'Nowe zgłoszenie',
      child: GestureDetector(
        onTap: () => pokazArkusz(
          context,
          (_) => NoweZgloszenieView(
            poDodaniu: () async {
              if (mounted) setState(() => _odswiezenie += 1);
            },
          ),
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [akcent, akcent.withValues(alpha: 0.85)],
              ),
              boxShadow: [
                BoxShadow(
                  color: akcent.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(Icons.add, size: 32, color: Colors.white, weight: 700),
          ),
        ),
      ),
    );
  }
}

/// Zakładka Mapa: „Komunikacja” (utrudnienia i pojazdy na żywo) albo „Parkowanie” (strefy płatnego parkowania).
class TrybyMapy extends StatefulWidget {
  const TrybyMapy({super.key});

  @override
  State<TrybyMapy> createState() => _TrybyMapyState();
}

class _TrybyMapyState extends State<TrybyMapy> {
  bool _parking = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Komunikacja')),
                  ButtonSegment(value: true, label: Text('Parkowanie')),
                ],
                selected: {_parking},
                onSelectionChanged: (w) => setState(() => _parking = w.first),
              ),
            ),
          ),
          Expanded(child: _parking ? const StrefyParkowaniaView(wbudowany: true) : const MapaView()),
        ]),
      ),
    );
  }
}
