//
//  kolory.dart
//  Kraków na Trasie (Flutter) – przepisane z Kolory.swift (Krystian Długosz, 16/11/2026).
//
//  Paleta „Kraków” – kolory wzięte z Rynku:
//  granat (niebo o zmierzchu, barwy Krakowa), cegła (Kościół Mariacki),
//  tło zostaje systemowe (białe karty). Każdy kolor ma wersję jasną i ciemną (tryb ciemny).
//  Podgląd: https://realtimecolors.com/?colors=17213a-ffffff-15284f-f6e3de-b8432f
//

import 'package:flutter/material.dart';

import '../model/enumy.dart';
import '../model/osiagniecia.dart';
import '../model/rozklad_jazdy.dart';
import '../model/uzytkownicy.dart';

Color _hex(int hex) => Color(0xFF000000 | hex);

class Kolory {
  static bool ciemny(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  /// Kolor zależny od trybu jasny / ciemny (podajemy hex dla obu).
  static Color zalezny(BuildContext context, int jasny, int ciemnyHex) =>
      _hex(ciemny(context) ? ciemnyHex : jasny);

  // MARK: Marka

  /// Granat – główny kolor marki (ikony, zaznaczona zakładka, linki).
  static Color marka(BuildContext c) => zalezny(c, 0x1F3A68, 0x8FAEE0);
  static Color markaDla(Brightness b) => _hex(b == Brightness.dark ? 0x8FAEE0 : 0x1F3A68);

  /// Ciemny granat – tła kart i gradientów (taki sam w obu trybach).
  static final markaCiemny = _hex(0x15284F);

  /// Granat do gradientów na ciemnym tle karty (stały, nie zależy od trybu).
  static final markaGradient = _hex(0x24457A);

  /// Cegła Mariackiego – akcent: przycisk „+”, główne przyciski.
  static Color akcent(BuildContext c) => zalezny(c, 0xB8432F, 0xE0705A);

  /// Złoto – osiągnięcia.
  static Color zloto(BuildContext c) => zalezny(c, 0xC9962B, 0xE3B655);

  // MARK: Tła

  /// Tło systemowe (jasnoszare / czarne) z białymi kartami – jak w iOS.
  /// (Kremowe tło z palety „Kraków” odrzucone – wolimy białe.)
  static Color tloAplikacji(BuildContext c) => zalezny(c, 0xF2F2F7, 0x000000);
  static Color tloAplikacjiDla(Brightness b) => _hex(b == Brightness.dark ? 0x000000 : 0xF2F2F7);
  static Color tloKarty(BuildContext c) => zalezny(c, 0xFFFFFF, 0x1C1C1E);

  // MARK: Tekst (systemowe .primary / .secondary)

  static Color glowny(BuildContext c) => zalezny(c, 0x000000, 0xFFFFFF);
  static Color drugorzedny(BuildContext c) => zalezny(c, 0x8A8A8E, 0x8D8D93);

  // MARK: Statusy

  static Color statusAktywne(BuildContext c) => zalezny(c, 0x2E7D4F, 0x5CC48A);
  static Color statusWygasle(BuildContext c) => zalezny(c, 0x8C8578, 0xA39C8F);

  /// Systemowa zieleń (kropka „Na żywo”).
  static const zielony = Color(0xFF34C759);

  /// Systemowa czerwień (błędy, wylogowanie).
  static Color czerwony(BuildContext c) => zalezny(c, 0xFF3B30, 0xFF453A);
}

extension OsiagniecieUI on Osiagniecie {
  /// Ikona osiągnięcia – zależy od podklasy.
  IconData get ikona => switch (this) {
        PierwszeZgloszenie() => Icons.flag,
        PiecZgloszen() => Icons.flag_circle,
        Zaufany() => Icons.verified,
        AktywnyGlosujacy() => Icons.thumb_up,
        _ => Icons.military_tech,
      };
}

/// Rząd małych odznak zdobytych osiągnięć (przy loginie).
class OdznakiOsiagniec extends StatelessWidget {
  const OdznakiOsiagniec({super.key, required this.uzytkownik});

  final Uzytkownik uzytkownik;

  @override
  Widget build(BuildContext context) {
    final u = uzytkownik;
    final zdobyte = u is Zglaszajacy ? u.osiagniecia : <Osiagniecie>[];
    if (zdobyte.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final o in zdobyte)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Tooltip(
              message: o.nazwa,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(color: Kolory.zloto(context), shape: BoxShape.circle),
                child: Icon(o.ikona, size: 12, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}

extension TypUtrudnieniaUI on TypUtrudnienia {
  Color kolor(BuildContext c) => switch (this) {
        TypUtrudnienia.awaria => Kolory.zalezny(c, 0xC62828, 0xEF5350), // czerwień
        TypUtrudnienia.wypadek => Kolory.zalezny(c, 0x7B1E3A, 0xE0607E), // bordo
        TypUtrudnienia.opoznienie => Kolory.zalezny(c, 0xD98A00, 0xF2A93B), // bursztyn
        TypUtrudnienia.objazd => Kolory.zalezny(c, 0x6A4C93, 0xA88BD1), // fiolet
      };

  IconData get ikona => switch (this) {
        TypUtrudnienia.awaria => Icons.warning_rounded,
        TypUtrudnienia.wypadek => Icons.car_crash,
        TypUtrudnienia.opoznienie => Icons.access_time_filled,
        TypUtrudnienia.objazd => Icons.assistant_direction,
      };
}

// MARK: - Rozkład jazdy (ZTP)

extension KoloryZTP on Kolory {
  /// Tramwaje – granat marki.
  static Color tramwaj(BuildContext c) => Kolory.marka(c);

  /// Autobusy – morski błękit (odróżnia się od tramwajów).
  static Color autobus(BuildContext c) => Kolory.zalezny(c, 0x1E6F8C, 0x5FB3CF);

  /// Linie nocne – grafit.
  static Color liniaNocna(BuildContext c) => Kolory.zalezny(c, 0x2E3142, 0x7C80A0);

  /// Pojazd opóźniony (3–9 min) – bursztyn.
  static Color opoznienie(BuildContext c) => Kolory.zalezny(c, 0xD98A00, 0xF2A93B);

  /// Pojazd mocno opóźniony (≥ 10 min) – czerwień.
  static Color opoznienieDuze(BuildContext c) => Kolory.zalezny(c, 0xC62828, 0xEF5350);

  /// Przystanki na mapie – kolory, których nie mają pojazdy (granat, błękit, bursztyn, czerwień)
  /// ani utrudnienia (bordo, fiolet): tramwajowe – fuksja, autobusowe – zieleń.
  static Color przystanekTramwaj(BuildContext c) => Kolory.zalezny(c, 0xD81B7A, 0xF06FAE);
  static Color przystanekAutobus(BuildContext c) => Kolory.zalezny(c, 0x2E9E4F, 0x5CC48A);
}

extension RodzajPojazduUI on RodzajPojazdu {
  IconData get ikona => switch (this) {
        RodzajPojazdu.tramwaj => Icons.tram,
        RodzajPojazdu.autobus => Icons.directions_bus,
      };

  Color kolor(BuildContext c) =>
      this == RodzajPojazdu.tramwaj ? KoloryZTP.tramwaj(c) : KoloryZTP.autobus(c);
}

extension LiniaZTPUI on LiniaZTP {
  Color kolor(BuildContext c) {
    if (jestNocna) return KoloryZTP.liniaNocna(c);
    return rodzaj.kolor(c);
  }
}
