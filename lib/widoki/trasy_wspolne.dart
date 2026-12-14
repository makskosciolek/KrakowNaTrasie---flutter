// Elementy wspólne dla ekranów Start, Trasy i Połączenie (z UlubioneView.swift / PolaczenieView.swift):
// wczytane rozkłady, znaczek linii, „za X min”, wyznaczone podróże (planer), pasek odcinków,
// karta podróży i bieżąca sytuacja na trasie (opóźnienia z GPS i zgłoszenia).

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../baza/baza.dart';
import '../baza/planer_podrozy.dart';
import '../baza/ztp.dart';
import '../baza/ztp_na_zywo.dart';
import '../model/rozklad_jazdy.dart';
import '../model/ulubione.dart';
import '../model/zgloszenie.dart';
import 'kolory.dart';

// MARK: - Wczytane rozkłady

/// Tramwaje i autobusy wczytane w aplikacji – wspólne dla ekranów (powiadamia, gdy dojdzie kolejny).
class WczytaneRozklady extends ChangeNotifier {
  WczytaneRozklady._();

  static final wspolne = WczytaneRozklady._();

  final Map<RodzajPojazdu, RozkladZTP> _rozklady = {};
  bool _ladowanie = false;

  bool get ladowanie => _ladowanie;
  List<RozkladZTP> get lista => [
        for (final r in RodzajPojazdu.values)
          if (_rozklady[r] != null) _rozklady[r]!
      ];
  bool get gotowe => _rozklady.length == RodzajPojazdu.values.length;

  /// Zmienia się, gdy dojdzie albo podmieni się rozkład (klucz odświeżania obliczeń).
  String get wersja => lista.map((r) => '${r.rodzaj.literaPliku}${identityHashCode(r)}').join('|');

  Future<void> wczytaj() async {
    // rozkład mógł zostać podmieniony na nowszą wersję (BazaZTP.sprawdzWersje)
    for (final r in BazaZTP.gotowe()) {
      if (!identical(_rozklady[r.rodzaj], r)) {
        _rozklady[r.rodzaj] = r;
        notifyListeners();
      }
    }
    if (gotowe) return;
    _ladowanie = true;
    notifyListeners();
    try {
      await for (final r in BazaZTP.kolejno()) {
        if (!identical(_rozklady[r.rodzaj], r)) {
          _rozklady[r.rodzaj] = r;
          notifyListeners();
        }
      }
    } finally {
      _ladowanie = false;
      notifyListeners();
    }
  }

  /// Najbliższe odjazdy ulubionej linii z jej przystanku startowego.
  ({LiniaZTP linia, RozkladZTP rozklad, PrzystanekZTP przystanek, List<Odjazd> odjazdy})? odjazdyLinii(
      String numer, Set<String> preferowane, DateTime teraz, int ile) {
    final l = RozkladZTP.liniaW(numer, lista);
    final start = l?.linia.przystanekStartowy(preferowane);
    if (l == null || start == null) return null;
    return (
      linia: l.linia,
      rozklad: l.rozklad,
      przystanek: start.przystanek,
      odjazdy: l.rozklad.najblizsze(start.kierunek, start.przystanek, teraz, ile: ile),
    );
  }
}

// MARK: - Drobne elementy

/// Kolorowy znaczek z numerem linii (tramwaj – granat, autobus – błękit).
class ZnaczekLinii extends StatelessWidget {
  const ZnaczekLinii({super.key, required this.numer, required this.tramwaj, this.duzy = false});

  final String numer;
  final bool tramwaj;
  final bool duzy;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${tramwaj ? 'Tramwaj' : 'Autobus'} $numer',
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minWidth: duzy ? 44 : 30, minHeight: duzy ? 36 : 22),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tramwaj ? KoloryZTP.tramwaj(context) : KoloryZTP.autobus(context),
          borderRadius: BorderRadius.circular(duzy ? 10 : 6),
        ),
        child: Text(numer,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: duzy ? 17 : 12)),
      ),
    );
  }
}

/// „teraz” / „za 5 min” / „za 1 h 20 min”.
String opisZaIle(int minuty) {
  if (minuty <= 0) return 'teraz';
  if (minuty < 60) return 'za $minuty min';
  return 'za ${minuty ~/ 60} h ${minuty % 60} min';
}

/// „07:42”.
String godzinaMinuta(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// „bez przesiadek” / „1 przesiadka” / „2 przesiadki”.
String opisPrzesiadek(int n) {
  if (n == 0) return 'bez przesiadek';
  if (n == 1) return '1 przesiadka';
  if (n >= 2 && n <= 4) return '$n przesiadki';
  return '$n przesiadek';
}

/// Odmiana po polsku: 1 utrudnienie, 2 utrudnienia, 5 utrudnień.
String odmiana(int n, String jeden, String kilka, String wiele) {
  if (n == 1) return jeden;
  final r10 = n % 10, r100 = n % 100;
  if (r10 >= 2 && r10 <= 4 && !(r100 >= 12 && r100 <= 14)) return kilka;
  return wiele;
}

/// „za 5 min ›” w kolorze marki.
class CzasZeStrzalka extends StatelessWidget {
  const CzasZeStrzalka({super.key, required this.tekst});

  final String tekst;

  @override
  Widget build(BuildContext context) {
    final kolor = Kolory.marka(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(tekst,
          style: TextStyle(fontWeight: FontWeight.bold, color: kolor, fontFeatures: const [FontFeature.tabularFigures()])),
      const SizedBox(width: 6),
      Icon(Icons.chevron_right, size: 16, color: kolor),
    ]);
  }
}

/// Mała plakietka („Najszybsza”, „Najmniej przesiadek”).
class PlakietkaPodrozy extends StatelessWidget {
  const PlakietkaPodrozy({super.key, required this.tekst, required this.ikona, required this.kolor});

  final String tekst;
  final IconData ikona;
  final Color kolor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: kolor.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ikona, size: 12, color: kolor),
        const SizedBox(width: 4),
        Text(tekst, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: kolor)),
      ]),
    );
  }
}

// MARK: - Podróże

extension PodrozNaMapie on PodrozZTP {
  /// Minuty dojścia z `punkt` do pierwszego przystanku (null – brak punktu).
  int? dojscie(Wspolrzedna? punkt) {
    final p = przejazdy;
    if (punkt == null || p.isEmpty) return null;
    return PlanerPodrozy.minutyPrzejscia(PlanerPodrozy.odleglosc(punkt, p.first.skad.polozenie));
  }

  /// Czy zdążymy dojść z `punkt` (do 600 m) przed odjazdem.
  bool osiagalna(Wspolrzedna? punkt, DateTime teraz) {
    final p = przejazdy;
    final minuty = dojscie(punkt);
    if (punkt == null || p.isEmpty || minuty == null) return true;
    return PlanerPodrozy.odleglosc(punkt, p.first.skad.polozenie) <= 600 &&
        odjazd.difference(teraz).inSeconds >= minuty * 60;
  }

  /// Czy zgłoszenie dotyczy tej podróży: ta sama linia i miejsce do 300 m od odcinka, którym jedziemy.
  bool dotyczy(Zgloszenie z) {
    for (final etap in przejazdy) {
      if (etap.numerLinii != z.linia) continue;
      if (z.szerokosc == 0 || z.dlugosc == 0) return true;
      final punkty = [etap.skad.polozenie, for (final p in etap.posrednie) if (p.polozenie != null) p.polozenie!, etap.dokad.polozenie];
      for (var i = 0; i + 1 < punkty.length; i++) {
        final a = punkty[i], b = punkty[i + 1];
        final x = (z.dlugosc - a.dlugosc) * 71500, y = (z.szerokosc - a.szerokosc) * 111000;
        final dx = (b.dlugosc - a.dlugosc) * 71500, dy = (b.szerokosc - a.szerokosc) * 111000;
        final t = math.min(1.0, math.max(0.0, (x * dx + y * dy) / math.max(1.0, dx * dx + dy * dy)));
        final ex = x - t * dx, ey = y - t * dy;
        if (math.sqrt(ex * ex + ey * ey) < 300) return true;
      }
    }
    return false;
  }
}

/// Podróże dla połączeń „skąd → dokąd” – wspólne dla ekranu połączenia, listy „Trasy” i karty na Starcie.
/// Wynik jest ważny 30 s, potem liczymy od nowa (okno odjazdów przesuwa się razem z zegarem).
class PlanowanePodroze extends ChangeNotifier {
  PlanowanePodroze._();

  static final wspolne = PlanowanePodroze._();
  static const waznoscSekund = 30;

  final Map<String, ({List<PodrozZTP> podroze, DateTime policzono, String rozklady})> _wyniki = {};
  final Set<String> _wTrakcie = {};

  static String _klucz(String skad, String dokad, RodzajPojazdu? rodzaj, Set<String> pomijane, String? glownyStart) {
    final bez = pomijane.isEmpty ? '' : '|bez ${(pomijane.toList()..sort()).join(',')}';
    return '$skad→$dokad|${rodzaj?.literaPliku ?? '*'}$bez|${glownyStart ?? ''}';
  }

  static String _idRozkladow(List<RozkladZTP> r) => r.map(identityHashCode).join(',');

  /// Policzone podróże bez tych, które już odjechały; null – jeszcze nie policzone.
  List<PodrozZTP>? podroze(String skad, String dokad,
      {String? glownyStart, RodzajPojazdu? rodzaj, Set<String> pomijaneLinie = const {}, required DateTime teraz}) {
    final w = _wyniki[_klucz(skad, dokad, rodzaj, pomijaneLinie, glownyStart)];
    if (w == null) return null;
    final prog = teraz.subtract(const Duration(seconds: 30));
    return w.podroze.where((p) => !p.odjazd.isBefore(prog)).toList();
  }

  /// Przelicza, jeśli wynik jest starszy niż 30 s albo zmieniły się rozkłady (np. doszły autobusy).
  Future<void> odswiez(String skad, String dokad,
      {String? glownyStart,
      RodzajPojazdu? rodzaj,
      Set<String> pomijaneLinie = const {},
      required List<RozkladZTP> rozklady,
      required DateTime teraz}) async {
    if (rozklady.isEmpty) return;
    final k = _klucz(skad, dokad, rodzaj, pomijaneLinie, glownyStart);
    final id = _idRozkladow(rozklady);
    final w = _wyniki[k];
    if (w != null &&
        w.rozklady == id &&
        !w.policzono.isAfter(teraz) &&
        teraz.difference(w.policzono).inSeconds < waznoscSekund) {
      return;
    }
    if (!_wTrakcie.add(k)) return;
    try {
      final podroze = await PlanerPodrozy.podrozeAsync(rozklady, skad, dokad, teraz,
          rodzaje: rodzaj == null ? null : {rodzaj}, pomijaneLinie: pomijaneLinie, glownyStart: glownyStart);
      _wyniki[k] = (podroze: podroze, policzono: teraz, rozklady: id);
      notifyListeners();
    } finally {
      _wTrakcie.remove(k);
    }
  }

  Future<void> odswiezPolaczenie(UlubionePolaczenie p,
      {RodzajPojazdu? rodzaj,
      Set<String> pomijaneLinie = const {},
      required List<RozkladZTP> rozklady,
      required DateTime teraz}) async {
    for (final skad in p.poczatki) {
      await odswiez(skad, p.dokad,
          glownyStart: skad == p.skad ? null : p.skad,
          rodzaj: rodzaj,
          pomijaneLinie: pomijaneLinie,
          rozklady: rozklady,
          teraz: teraz);
    }
  }

  List<PodrozZTP>? podrozePolaczenia(UlubionePolaczenie p,
      {RodzajPojazdu? rodzaj, Set<String> pomijaneLinie = const {}, required DateTime teraz}) {
    final grupy = <List<PodrozZTP>>[];
    for (final s in p.poczatki) {
      final g = podroze(s, p.dokad,
          glownyStart: s == p.skad ? null : p.skad, rodzaj: rodzaj, pomijaneLinie: pomijaneLinie, teraz: teraz);
      if (g != null) grupy.add(g);
    }
    if (grupy.length != p.poczatki.length) return null;
    if (grupy.length == 1) return grupy[0];
    final wszystkie = [for (final g in grupy) ...g]..sort((a, b) => a.odjazd.compareTo(b.odjazd));
    if (wszystkie.isEmpty) return wszystkie;
    final czas = wszystkie.map((p) => p.minutyCalkowite).reduce(math.min);
    final zmiany = wszystkie.map((p) => p.liczbaPrzesiadek).toList();
    final minimum = zmiany.reduce(math.min);
    final rozne = minimum != zmiany.reduce(math.max);
    for (final x in wszystkie) {
      x.najszybsza = x.minutyCalkowite == czas;
      x.najmniejPrzesiadek = rozne && x.liczbaPrzesiadek == minimum;
    }
    return wszystkie;
  }
}

/// Bieżąca sytuacja na trasie: opóźnienia kursów z pojazdów na żywo i aktywne zgłoszenia.
class SytuacjaTrasy {
  SytuacjaTrasy({this.zgloszenia, Map<String, int>? opoznienia})
      : chwila = DateTime.now(),
        opoznienia = opoznienia ?? {};

  final DateTime chwila;
  final List<Zgloszenie>? zgloszenia;
  final Map<String, int> opoznienia; // litera paczki + kurs → sekundy

  static Future<SytuacjaTrasy> aktualna() async {
    final lista = BazaZgloszen.pobierzWszystkie().then<List<Zgloszenie>?>((z) => z, onError: (_) => null);
    final opoznienia = <String, int>{};
    for (final r in RodzajPojazdu.values) {
      try {
        for (final p in await BazaZTPNaZywo.pojazdy(r)) {
          final kurs = p.kurs, sek = p.opoznienieSekundy;
          if (kurs != null && sek != null) opoznienia['${r.literaPliku}$kurs'] = sek;
        }
      } catch (_) {}
    }
    return SytuacjaTrasy(zgloszenia: await lista, opoznienia: opoznienia);
  }

  Zgloszenie? alert(PodrozZTP p) {
    for (final z in zgloszenia ?? const <Zgloszenie>[]) {
      if (z.jestAktywne && p.dotyczy(z)) return z;
    }
    return null;
  }

  int opoznienie(PrzejazdOdcinek etap) {
    if (etap.odjazd.difference(chwila).inSeconds.abs() >= 6 * 3600) return 0;
    final k = etap.kurs;
    return k == null ? 0 : opoznienia['${etap.rodzaj.literaPliku}$k'] ?? 0;
  }

  DateTime odjazd(PodrozZTP p) {
    final pierwszy = p.przejazdy.isEmpty ? null : p.przejazdy.first;
    return p.odjazd.add(Duration(seconds: pierwszy == null ? 0 : opoznienie(pierwszy)));
  }

  /// Podróż z godzinami przesuniętymi o bieżące opóźnienia kursów.
  PodrozZTP prognoza(PodrozZTP plan) {
    final wynik = PodrozZTP([
      for (final o in plan.odcinki)
        if (o is OdcinekPrzejazd && opoznienie(o.przejazd) != 0)
          () {
            final p = o.przejazd;
            final d = Duration(seconds: opoznienie(p));
            return OdcinekPrzejazd(PrzejazdOdcinek(
              kurs: p.kurs,
              numerLinii: p.numerLinii,
              rodzaj: p.rodzaj,
              cel: p.cel,
              kierunekId: p.kierunekId,
              skad: p.skad,
              dokad: p.dokad,
              odjazd: p.odjazd.add(d),
              przyjazd: p.przyjazd.add(d),
              posrednie: [
                for (final x in p.posrednie)
                  PostojPosredni(polozenie: x.polozenie, nazwa: x.nazwa, numerSlupka: x.numerSlupka, czas: x.czas.add(d))
              ],
            ));
          }()
        else
          o
    ]);
    wynik.najszybsza = plan.najszybsza;
    wynik.najmniejPrzesiadek = plan.najmniejPrzesiadek;
    return wynik;
  }

  static final niezdazy = DateTime(9999);

  /// Przewidywany przyjazd; `niezdazy`, gdy opóźnienie zjada przesiadkę.
  DateTime przyjazd(PodrozZTP p) {
    final pr = p.przejazdy;
    if (pr.isEmpty) return p.przyjazd;
    for (var i = 0; i + 1 < pr.length; i++) {
      if (opoznienie(pr[i]) - opoznienie(pr[i + 1]) > p.oczekiwanie(i + 1) * 60) return niezdazy;
    }
    return p.przyjazd.add(Duration(seconds: opoznienie(pr.last)));
  }
}

// MARK: - Karty podróży

/// Linie podróży jako znaczki ze strzałkami, przejścia piesze z minutami.
class PasekOdcinkow extends StatelessWidget {
  const PasekOdcinkow({super.key, required this.podroz, this.duzy = false});

  final PodrozZTP podroz;
  final bool duzy;

  @override
  Widget build(BuildContext context) {
    final drugorzedny = Kolory.drugorzedny(context);
    final elementy = <Widget>[];
    for (var i = 0; i < podroz.odcinki.length; i++) {
      if (i > 0) elementy.add(Icon(Icons.chevron_right, size: 14, color: drugorzedny));
      final o = podroz.odcinki[i];
      switch (o) {
        case OdcinekPrzejazd(:final przejazd):
          elementy.add(ZnaczekLinii(numer: przejazd.numerLinii, tramwaj: przejazd.tramwaj, duzy: duzy));
        case OdcinekPrzejscie(:final przejscie):
          elementy.add(Semantics(
            label: 'przejście ${przejscie.minuty} min',
            excludeSemantics: true,
            child: Container(
              constraints: BoxConstraints(minHeight: duzy ? 36 : 22),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                  color: drugorzedny.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(duzy ? 10 : 6)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.directions_walk, size: 14, color: drugorzedny),
                Text('${przejscie.minuty}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: drugorzedny)),
              ]),
            ),
          ));
      }
    }
    return Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: elementy);
  }
}

/// Karta podróży: godziny odjazdu i przyjazdu, czas, odcinki i liczba przesiadek.
class KartaPodrozy extends StatelessWidget {
  const KartaPodrozy({super.key, required this.podroz});

  final PodrozZTP podroz;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text('${godzinaMinuta(podroz.odjazd)} – ${godzinaMinuta(podroz.przyjazd)}',
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, fontFeatures: [FontFeature.tabularFigures()])),
          const Spacer(),
          Text('${podroz.minutyCalkowite} min', style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              PasekOdcinkow(podroz: podroz),
              Text(opisPrzesiadek(podroz.liczbaPrzesiadek), style: TextStyle(color: Kolory.drugorzedny(context))),
            ]),
          ),
          Icon(Icons.chevron_right, size: 18, color: Kolory.marka(context)),
        ]),
      ]),
    );
  }
}

/// Krótki wiersz podróży: linie i „za X min”.
class WierszPodrozyKrotki extends StatelessWidget {
  const WierszPodrozyKrotki({super.key, required this.podroz, required this.teraz});

  final PodrozZTP podroz;
  final DateTime teraz;

  @override
  Widget build(BuildContext context) {
    final linie = <Widget>[];
    final p = podroz.przejazdy;
    for (var i = 0; i < p.length; i++) {
      if (i > 0) linie.add(Icon(Icons.chevron_right, size: 12, color: Kolory.drugorzedny(context)));
      linie.add(ZnaczekLinii(numer: p[i].numerLinii, tramwaj: p[i].tramwaj));
    }
    return Row(children: [
      Expanded(
        child: Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ...linie,
          const SizedBox(width: 6),
          Text('${podroz.minutyCalkowite} min', style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
        ]),
      ),
      CzasZeStrzalka(tekst: opisZaIle(podroz.zaIleMinut(teraz))),
    ]);
  }
}

/// Zegar dla ekranów z „za X min”: przebudowa co `co` (domyślnie 30 s).
class OdswiezanieCo extends StatefulWidget {
  const OdswiezanieCo({super.key, this.co = const Duration(seconds: 30), required this.builder});

  final Duration co;
  final Widget Function(BuildContext context, DateTime teraz) builder;

  @override
  State<OdswiezanieCo> createState() => _OdswiezanieCoState();
}

class _OdswiezanieCoState extends State<OdswiezanieCo> {
  late DateTime _teraz;
  Timer? _zegar;

  @override
  void initState() {
    super.initState();
    _teraz = DateTime.now();
    _zegar = Timer.periodic(widget.co, (_) {
      if (mounted) setState(() => _teraz = DateTime.now());
    });
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _teraz);
}

/// Karta w stylu ekranu (zaokrąglone tło w kolorze marki).
class BlokTrasy extends StatelessWidget {
  const BlokTrasy({super.key, required this.child, this.przezroczystosc = 0.09, this.padding = 14});

  final Widget child;
  final double przezroczystosc;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Kolory.marka(context).withValues(alpha: przezroczystosc),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Kolory.drugorzedny(context).withValues(alpha: 0.18)),
      ),
      child: child,
    );
  }
}

/// Pole odjazdu (jasne tło, zaokrąglone) z akcją.
class PoleOdjazdu extends StatelessWidget {
  const PoleOdjazdu({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Kolory.tloKarty(context),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ),
    );
  }
}

/// Linie podróży i linie bezpośrednie (bez powtórzeń) – do powiadomień o utrudnieniach.
List<String> numeryLiniiPolaczenia(List<PodrozZTP> podroze, List<RozkladZTP> rozklady, String skad, String dokad) {
  final widziane = <String>{};
  return [
    for (final n in [
      ...RozkladZTP.liniePolaczeniaW(rozklady, skad, dokad).map((l) => l.numer),
      for (final p in podroze) ...p.numeryLinii,
    ])
      if (widziane.add(n)) n
  ];
}
