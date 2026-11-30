// Wspólne elementy widoków – odpowiedniki gotowych kontrolek SwiftUI
// (NavigationStack, List/Section, LabeledContent, Text(style: .timer),
// ContentUnavailableView, Marker na mapie).

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, PointerDeviceKind;

import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerPanZoomStartEvent,
        PointerPanZoomUpdateEvent,
        PointerScaleEvent,
        PointerSignalEvent;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../model/formatowanie_daty.dart';
import 'kolory.dart';

/// Przewijanie i „przeciągnij w dół = odśwież” także myszą (Windows).
class ZachowaniePrzewijania extends MaterialScrollBehavior {
  const ZachowaniePrzewijania();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

/// Odpowiednik `NavigationStack` – własny stos ekranów (np. w każdej zakładce).
class StosNawigacji extends StatelessWidget {
  const StosNawigacji({super.key, required this.ekran});

  /// Pierwszy ekran stosu.
  final WidgetBuilder ekran;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      onGenerateRoute: (ustawienia) => MaterialPageRoute<void>(
        settings: ustawienia,
        builder: ekran,
      ),
    );
  }
}

/// `NavigationLink` – przejście do kolejnego ekranu w bieżącym stosie.
Future<void> przejdz(BuildContext context, WidgetBuilder ekran) {
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: ekran));
}

/// `.sheet` – ekran wysuwany nad całą aplikacją (z własnym paskiem tytułu).
Future<void> pokazArkusz(BuildContext context, WidgetBuilder ekran) {
  return Navigator.of(context, rootNavigator: true)
      .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: ekran));
}

/// Styl tytułu w pasku nawigacji (`.navigationBarTitleDisplayMode(.inline)`).
AppBar pasekTytulu(
  BuildContext context, {
  String tytul = '',
  List<Widget>? akcje,
  Widget? leading,
  double? leadingWidth,
}) {
  return AppBar(
    title: Text(tytul, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
    centerTitle: true,
    backgroundColor: Kolory.tloAplikacji(context),
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0.5,
    actions: akcje,
    leading: leading,
    leadingWidth: leadingWidth,
  );
}

/// Sekcja listy w stylu iOS (inset grouped): nagłówek, karta z wierszami, stopka.
class SekcjaListy extends StatelessWidget {
  const SekcjaListy({
    super.key,
    this.naglowek,
    this.stopka,
    required this.children,
    this.przezroczysta = false,
    this.bezOdstepow = false,
  });

  final String? naglowek;
  final Widget? stopka;
  final List<Widget> children;

  /// `.listRowBackground(Color.clear)` – bez białej karty pod wierszami.
  final bool przezroczysta;

  /// `.listRowInsets(EdgeInsets())` – wiersze bez wewnętrznych marginesów.
  final bool bezOdstepow;

  @override
  Widget build(BuildContext context) {
    final wiersze = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0 && !przezroczysta) {
        wiersze.add(Divider(
          height: 1,
          thickness: 0.5,
          indent: bezOdstepow ? 0 : 16,
          color: Kolory.drugorzedny(context).withValues(alpha: 0.3),
        ));
      }
      wiersze.add(bezOdstepow || children[i] is WierszBezOdstepow
          ? children[i]
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: children[i],
            ));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (naglowek != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(
                naglowek!.toUpperCase(),
                style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context)),
              ),
            ),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: przezroczysta ? Colors.transparent : Kolory.tloKarty(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: wiersze),
          ),
          if (stopka != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: DefaultTextStyle.merge(
                style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context)),
                child: stopka!,
              ),
            ),
        ],
      ),
    );
  }
}

/// Wiersz sekcji bez wewnętrznych marginesów (`.listRowInsets(EdgeInsets())`).
class WierszBezOdstepow extends StatelessWidget {
  const WierszBezOdstepow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// `LabeledContent` / `Label` – etykieta (z ikoną) po lewej, wartość po prawej.
class WierszEtykiety extends StatelessWidget {
  const WierszEtykiety({
    super.key,
    required this.tytul,
    this.ikona,
    this.kolorIkony,
    this.wartosc,
    this.wartoscWidget,
  });

  final String tytul;
  final IconData? ikona;
  final Color? kolorIkony;
  final String? wartosc;
  final Widget? wartoscWidget;

  @override
  Widget build(BuildContext context) {
    final maWartosc = wartosc != null || wartoscWidget != null;
    final styl = TextStyle(fontSize: 17, color: Kolory.drugorzedny(context));
    return Row(
      children: [
        if (ikona != null) ...[
          SizedBox(width: 26, child: Icon(ikona, size: 20, color: kolorIkony ?? Kolory.marka(context))),
          const SizedBox(width: 12),
        ],
        // etykieta po lewej, wartość dosunięta do prawej krawędzi
        if (maWartosc)
          Text(tytul, style: const TextStyle(fontSize: 17))
        else
          Expanded(child: Text(tytul, style: const TextStyle(fontSize: 17))),
        if (maWartosc) ...[
          const SizedBox(width: 12),
          Expanded(
            child: wartoscWidget != null
                ? Align(
                    alignment: Alignment.centerRight,
                    child: DefaultTextStyle.merge(style: styl, child: wartoscWidget!),
                  )
                : Text(wartosc!, textAlign: TextAlign.right, style: styl),
          ),
        ],
      ],
    );
  }
}

/// `Text(data, style: .timer)` – licznik odświeżany co sekundę.
class LicznikCzasu extends StatefulWidget {
  const LicznikCzasu({super.key, required this.cel, this.styl});

  final DateTime cel;
  final TextStyle? styl;

  @override
  State<LicznikCzasu> createState() => _LicznikCzasuState();
}

class _LicznikCzasuState extends State<LicznikCzasu> {
  Timer? _zegar;

  @override
  void initState() {
    super.initState();
    _zegar = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      licznik(widget.cel),
      style: (widget.styl ?? const TextStyle())
          .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}

/// `ContentUnavailableView` – ikona, tytuł i opis na środku pustego ekranu.
class PustyWidok extends StatelessWidget {
  const PustyWidok({super.key, required this.tytul, required this.ikona, this.opis});

  final String tytul;
  final IconData ikona;
  final String? opis;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikona, size: 52, color: Kolory.drugorzedny(context)),
            const SizedBox(height: 12),
            Text(tytul,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            if (opis != null) ...[
              const SizedBox(height: 6),
              Text(opis!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: Kolory.drugorzedny(context))),
            ],
          ],
        ),
      ),
    );
  }
}

/// `ProgressView("…")` – kółko ładowania z podpisem.
class Ladowanie extends StatelessWidget {
  const Ladowanie({super.key, this.tekst});

  final String? tekst;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (tekst != null) ...[
            const SizedBox(height: 10),
            Text(tekst!, style: TextStyle(color: Kolory.drugorzedny(context))),
          ],
        ],
      ),
    );
  }
}

// MARK: - Mapa

/// Rynek Główny – środek Krakowa.
const rynekGlowny = LatLng(50.0617, 19.9373);

/// Podkład mapy (OpenStreetMap – działa na Windowsie, w miejsce Apple Maps).
Widget podkladMapy() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'pl.krakownatrasie.krakow_na_trasie',
    );

/// Wymagany podpis danych mapy OpenStreetMap.
class PodpisMapy extends StatelessWidget {
  const PodpisMapy({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomLeft,
      child: Container(
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        color: Colors.white.withValues(alpha: 0.7),
        child: const Text('© OpenStreetMap',
            style: TextStyle(fontSize: 9, color: Colors.black87)),
      ),
    );
  }
}

/// `Marker(tytuł, systemImage:, coordinate:).tint(kolor)` – kolorowa pinezka z ikoną i podpisem.
Marker znacznik({
  required LatLng punkt,
  required IconData ikona,
  required Color kolor,
  String? tytul,
  bool wybrany = false,
  VoidCallback? naStukniecie,
}) {
  final rozmiar = wybrany ? 44.0 : 36.0;
  return Marker(
    point: punkt,
    width: 140,
    height: 84,
    child: GestureDetector(
      onTap: naStukniecie,
      child: MouseRegion(
        cursor: naStukniecie == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: Column(
        children: [
          SizedBox(height: 42 - rozmiar / 2),
          Container(
            width: rozmiar,
            height: rozmiar,
            decoration: BoxDecoration(
              color: kolor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
            ),
            child: Icon(ikona, size: rozmiar / 2, color: Colors.white),
          ),
          if (tytul != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                tytul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: kolor,
                  shadows: const [
                    Shadow(color: Colors.white, blurRadius: 3),
                    Shadow(color: Colors.white, blurRadius: 3),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// `UserAnnotation()` – niebieska kropka w miejscu, gdzie jest użytkownik.
Marker znacznikUzytkownika(LatLng punkt) => Marker(
      point: punkt,
      width: 22,
      height: 22,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF007AFF),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
        ),
      ),
    );

/// `.mapControls { MapUserLocationButton(); MapCompass() }`
/// Granice przybliżenia map (OpenStreetMap ma kafelki do poziomu 19).
const minPrzyblizenie = 10.0;
const maxPrzyblizenie = 19.0;

class KontrolkiMapy extends StatelessWidget {
  const KontrolkiMapy({
    super.key,
    required this.kamera,
    required this.mojaLokalizacja,
    required this.obrot,
    required this.naPolnoc,
  });

  /// Kamera mapy – do przycisków przybliżania i oddalania.
  final MapController kamera;
  final VoidCallback mojaLokalizacja;
  final double obrot;
  final VoidCallback naPolnoc;

  void _powieksz(double o) {
    try {
      final c = kamera.camera;
      kamera.move(c.center, (c.zoom + o).clamp(minPrzyblizenie, maxPrzyblizenie));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    Widget przycisk(Widget ikona, VoidCallback akcja, String podpowiedz) => Material(
          color: Kolory.tloKarty(context),
          elevation: 2,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: akcja,
            child: Tooltip(
              message: podpowiedz,
              child: SizedBox(width: 40, height: 40, child: Center(child: ikona)),
            ),
          ),
        );

    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            przycisk(Icon(Icons.near_me, size: 20, color: Kolory.marka(context)), mojaLokalizacja,
                'Moja lokalizacja'),
            const SizedBox(height: 8),
            przycisk(Icon(Icons.add, size: 22, color: Kolory.marka(context)), () => _powieksz(1),
                'Przybliż'),
            const SizedBox(height: 4),
            przycisk(Icon(Icons.remove, size: 22, color: Kolory.marka(context)), () => _powieksz(-1),
                'Oddal'),
            if (obrot != 0) ...[
              const SizedBox(height: 8),
              przycisk(
                Transform.rotate(
                  angle: obrot * 3.141592653589793 / 180,
                  child: const Icon(Icons.navigation, size: 20, color: Colors.red),
                ),
                naPolnoc,
                'Kompas',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Szczypanie na touchpadzie (w przeglądarce: Ctrl + przewijanie albo gest touchpada)
/// → przybliżanie mapy. Przewijanie dwoma palcami i kółko myszy obsługuje sama mapa.
class PrzyblizanieGestem extends StatefulWidget {
  const PrzyblizanieGestem({super.key, required this.kamera, required this.child});

  final MapController kamera;
  final Widget child;

  @override
  State<PrzyblizanieGestem> createState() => _PrzyblizanieGestemState();
}

class _PrzyblizanieGestemState extends State<PrzyblizanieGestem> {
  double? _zoomNaStarcie; // przybliżenie w chwili rozpoczęcia gestu touchpada

  void _ustaw(double zoom) {
    try {
      final c = widget.kamera.camera;
      final nowy = zoom.clamp(minPrzyblizenie, maxPrzyblizenie);
      if ((nowy - c.zoom).abs() > 0.001) widget.kamera.move(c.center, nowy);
    } catch (_) {}
  }

  double get _zoom {
    try {
      return widget.kamera.camera.zoom;
    } catch (_) {
      return 13;
    }
  }

  void _sygnal(PointerSignalEvent zdarzenie) {
    if (zdarzenie is! PointerScaleEvent) return;
    // zgłoszenie obsługi = przeglądarka nie powiększa całej strony
    GestureBinding.instance.pointerSignalResolver.register(zdarzenie, (e) {
      final skala = (e as PointerScaleEvent).scale;
      if (skala > 0) _ustaw(_zoom + math.log(skala) / math.ln2);
    });
  }

  void _start(PointerPanZoomStartEvent _) => _zoomNaStarcie = _zoom;

  void _zmiana(PointerPanZoomUpdateEvent e) {
    final start = _zoomNaStarcie;
    if (start == null || e.scale <= 0 || (e.scale - 1).abs() < 0.001) return;
    _ustaw(start + math.log(e.scale) / math.ln2);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerSignal: _sygnal,
        onPointerPanZoomStart: _start,
        onPointerPanZoomUpdate: _zmiana,
        onPointerPanZoomEnd: (_) => _zoomNaStarcie = null,
        child: widget.child,
      );
}
