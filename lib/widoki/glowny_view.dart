import 'package:flutter/material.dart';

import 'podpowiedzi.dart';

import '../model/uzytkownicy.dart';
import 'konto_view.dart';
import 'kolory.dart';
import 'mapa_view.dart';
import 'nowe_zgloszenie_view.dart';
import 'stan_aplikacji.dart';
import 'tablica_alertow_view.dart';
import 'wspolne.dart';
import 'zalogowany_view.dart';

/// Zakładki dolnego paska.
enum Zakladka {
  start,
  mapa,
  alerty,
  konto;

  String get tytul => switch (this) {
        Zakladka.start => 'Start',
        Zakladka.mapa => 'Mapa',
        Zakladka.alerty => 'Alerty',
        Zakladka.konto => 'Konto',
      };

  IconData get ikona => switch (this) {
        Zakladka.start => Icons.home,
        Zakladka.mapa => Icons.map,
        Zakladka.alerty => Icons.view_list,
        Zakladka.konto => Icons.person,
      };
}

/// Wysokość dolnego paska (bez wystającego przycisku „+”).
const _wysokoscPaska = 58.0;

/// O ile przycisk „+” wystaje ponad pasek.
const _wystawanie = 18.0;

/// Ekran po zalogowaniu: zawartość wybranej zakładki + dolny pasek
/// (4 zakładki i środkowy przycisk „+” do dodawania zgłoszenia).
class GlownyView extends StatefulWidget {
  const GlownyView({super.key, required this.uzytkownik});

  final Uzytkownik uzytkownik;

  @override
  State<GlownyView> createState() => _GlownyViewState();
}

class _GlownyViewState extends State<GlownyView> {
  Zakladka _zakladka = Zakladka.start;
  int _odswiezenie = 0; // zmiana = ekrany pobierają dane od nowa

  /// Aktualny użytkownik (świeży profil po odświeżeniu w StanAplikacji).
  Uzytkownik _uzytkownik(BuildContext context) =>
      StanScope.of(context).zalogowany ?? widget.uzytkownik;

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
        return StosNawigacji(ekran: (c) => ZalogowanyView(uzytkownik: _uzytkownik(c)));
      case Zakladka.mapa:
        return StosNawigacji(ekran: (_) => const MapaView());
      case Zakladka.alerty:
        return StosNawigacji(ekran: (_) => const TablicaAlertowView());
      case Zakladka.konto:
        return StosNawigacji(ekran: (c) => KontoView(uzytkownik: _uzytkownik(c)));
    }
  }

  // MARK: - Pasek

  Widget _pasek(BuildContext context, double bottom) {
    final ciemny = Kolory.ciemny(context);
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
                const Expanded(child: SizedBox()), // miejsce na „+”
                Expanded(child: Podpowiedz(id: 'pasek_alerty', child: _przycisk(context, Zakladka.alerty))),
                Expanded(child: Podpowiedz(id: 'pasek_konto', child: _przycisk(context, Zakladka.konto))),
              ],
            ),
          ),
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
              Text(z.tytul,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: kolor)),
            ],
          ),
        ),
      ),
    );
  }

  /// Środkowy, wyróżniony przycisk – nowe zgłoszenie.
  Widget _plus(BuildContext context) {
    final akcent = Kolory.akcent(context);
    final moze = _uzytkownik(context).mozeZglaszac();
    return Opacity(
      opacity: moze ? 1 : 0.4,
      child: Tooltip(
        message: 'Nowe zgłoszenie',
        child: GestureDetector(
          onTap: moze
              ? () => pokazArkusz(
                    context,
                    (_) => NoweZgloszenieView(
                      poDodaniu: () async {
                        if (mounted) setState(() => _odswiezenie += 1);
                      },
                    ),
                  )
              : null,
          child: MouseRegion(
            cursor: moze ? SystemMouseCursors.click : SystemMouseCursors.basic,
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
      ),
    );
  }
}
