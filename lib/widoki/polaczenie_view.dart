// Połączenie „skąd → dokąd” jak w Jakdojade: trasy z przesiadkami (do 2) wyznaczone przez PlanerPodrozy
// z rozkładu planowego ZTP – karty z godziną odjazdu i przyjazdu, liniami i przejściami, a po stuknięciu
// szczegółowy plan podróży (przystanki pośrednie, przejścia, czekanie na przesiadkę).

import 'dart:async';

import 'package:flutter/material.dart';

import '../baza/planer_podrozy.dart';
import '../model/rozklad_jazdy.dart';
import '../model/ulubione.dart';
import 'kolory.dart';
import 'mapa_view.dart' show MapaView, KursNaMapie;
import 'trasy_wspolne.dart';
import 'ulubione_view.dart' show DodajPolaczenieView;
import 'wspolne.dart';

/// Odjazdy z każdego przystanku początkowego połączenia (dwa starty – dwa wiersze).
class OdjazdyPoczatkow extends StatelessWidget {
  const OdjazdyPoczatkow({
    super.key,
    required this.p,
    required this.teraz,
    this.kompakt = false,
    this.filtr,
    this.lokalizacja,
    this.jasny = false,
  });

  final UlubionePolaczenie p;
  final DateTime teraz;
  final bool kompakt;
  final RodzajPojazdu? filtr;
  final Wspolrzedna? lokalizacja;

  /// Biały tekst (na granatowej karcie Startu).
  final bool jasny;

  @override
  Widget build(BuildContext context) {
    final styl = TextStyle(color: jasny ? Colors.white : null);
    final wiersze = <Widget>[];
    for (final skad in p.poczatki) {
      final trasy = PlanowanePodroze.wspolne
          .podroze(skad, p.dokad, glownyStart: skad == p.skad ? null : p.skad, rodzaj: filtr, teraz: teraz)
          ?.where((x) => x.osiagalna(lokalizacja, teraz))
          .toList();
      if (skad != p.skad && (trasy == null || trasy.isEmpty)) continue;
      final kurs = trasy == null || trasy.isEmpty ? null : trasy.first;
      final linia = kurs == null || kurs.przejazdy.isEmpty ? null : kurs.przejazdy.first;
      final wiersz = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (kompakt && p.drugiStart != null) Text(skad, style: styl.copyWith(fontSize: 12), maxLines: 1),
        Row(children: [
          if (kurs != null && linia != null) ...[
            ZnaczekLinii(numer: kurs.opisLinii, tramwaj: linia.tramwaj),
            const SizedBox(width: 6),
            if (!kompakt) Expanded(child: Text(skad, style: styl, maxLines: 2)) else const Spacer(),
            Text(opisZaIle(kurs.zaIleMinut(teraz)),
                style: styl.copyWith(fontWeight: FontWeight.bold, fontSize: kompakt ? 12 : 15)),
          ] else ...[
            if (!kompakt) Expanded(child: Text(skad, style: styl)) else const Spacer(),
            Text(trasy == null ? 'Szukam…' : 'Brak kursów', style: styl.copyWith(fontSize: 12)),
          ],
        ]),
      ]);
      wiersze.add(kurs == null
          ? wiersz
          : InkWell(
              onTap: () => przejdz(context, (_) => SzczegolyPodrozyView(podroz: kurs, tytul: p.tytul)),
              child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Center(child: wiersz)),
            ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final w in wiersze) Padding(padding: const EdgeInsets.only(bottom: 8), child: w)],
    );
  }
}

// MARK: - Ekran połączenia

class PolaczenieView extends StatefulWidget {
  const PolaczenieView({super.key, required this.polaczenie, this.lokalizacja});

  final UlubionePolaczenie polaczenie;
  final Wspolrzedna? lokalizacja;

  /// Ile tras pokazać od razu.
  static const naStart = 3;

  @override
  State<PolaczenieView> createState() => _PolaczenieViewState();
}

class _PolaczenieViewState extends State<PolaczenieView> {
  final _dane = WczytaneRozklady.wspolne;
  final _planowane = PlanowanePodroze.wspolne;
  final _ulubione = Ulubione.wspolne;

  late UlubionePolaczenie _kopia = widget.polaczenie;
  bool _pokazWszystkie = false;
  DateTime? _odGodziny;
  List<PodrozZTP> _historia = [];
  bool _wczytuje = false;
  String _kluczHistorii = '';
  String _kluczOdswiezenia = '';

  /// null = tramwaje i autobusy.
  RodzajPojazdu? _filtr;
  SytuacjaTrasy _sytuacja = SytuacjaTrasy();
  Timer? _zegar;
  DateTime _teraz = DateTime.now();

  UlubionePolaczenie get _polaczenie {
    for (final p in _ulubione.trasyNaTeraz) {
      if (p.id == _kopia.id) return p;
    }
    return _kopia;
  }

  bool get _zapisane => _ulubione.polaczenia.any((p) => p.id == _polaczenie.id);

  String _opis(UlubionePolaczenie p) => '${p.poczatki.join('/')}→${p.dokad}';

  @override
  void initState() {
    super.initState();
    _dane.addListener(_zmiana);
    _planowane.addListener(_zmiana);
    _ulubione.addListener(_zmiana);
    _dane.wczytaj();
    _sytuacjaTeraz();
    // co 30 s odświeżamy „za X min” i liczymy trasy od nowa (okno odjazdów się przesuwa)
    _zegar = Timer.periodic(const Duration(seconds: 30), (_) {
      _teraz = DateTime.now();
      _sytuacjaTeraz();
      _zmiana();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _zmiana());
  }

  @override
  void dispose() {
    _zegar?.cancel();
    _dane.removeListener(_zmiana);
    _planowane.removeListener(_zmiana);
    _ulubione.removeListener(_zmiana);
    super.dispose();
  }

  Future<void> _sytuacjaTeraz() async {
    final s = await SytuacjaTrasy.aktualna();
    if (mounted) setState(() => _sytuacja = s);
  }

  void _zmiana() {
    if (!mounted) return;
    final k = '${_teraz.millisecondsSinceEpoch}|${_dane.wersja}|${_opis(_polaczenie)}';
    if (k != _kluczOdswiezenia) {
      _kluczOdswiezenia = k;
      _odswiez(_teraz);
    }
    final kh = '${_teraz.millisecondsSinceEpoch ~/ 900000}|${_dane.wersja}|${_opis(_polaczenie)}|'
        '${_filtr?.literaPliku ?? '*'}|${_odGodziny?.millisecondsSinceEpoch ?? 0}';
    if (kh != _kluczHistorii) {
      _kluczHistorii = kh;
      _poprzednie(_teraz);
    }
    setState(() {});
  }

  /// Osobne zapytania o wcześniejsze kursy – nie przesuwają wyników na Starcie i w ulubionych.
  Future<void> _poprzednie(DateTime teraz) async {
    final rozklady = _dane.lista;
    if (rozklady.isEmpty) return;
    final trasa = _polaczenie;
    final klucz = _kluczHistorii;
    // zachowaj też kursy, które wypadną z bieżącej listy przed następnym odświeżeniem
    final kwadrans = DateTime.fromMillisecondsSinceEpoch(teraz.millisecondsSinceEpoch ~/ 900000 * 900000);
    var koniec = kwadrans.add(const Duration(minutes: 15));
    final prog = _odGodziny ?? kwadrans.subtract(const Duration(minutes: 30));
    final wynik = <PodrozZTP>[];
    setState(() => _wczytuje = true);
    while (koniec.isAfter(prog)) {
      final start0 = koniec.subtract(const Duration(minutes: 90));
      final start = start0.isBefore(prog) ? prog : start0;
      for (final skad in trasa.poczatki) {
        if (klucz != _kluczHistorii || !mounted) return;
        final kursy = await PlanerPodrozy.podrozeAsync(rozklady, skad, trasa.dokad, start,
            rodzaje: _filtr == null ? null : {_filtr!}, glownyStart: skad == trasa.skad ? null : trasa.skad);
        wynik.addAll(kursy.where((p) => !p.odjazd.isBefore(start) && p.odjazd.isBefore(koniec)));
      }
      koniec = start;
    }
    if (klucz == _kluczHistorii && mounted) {
      setState(() {
        _historia = wynik;
        _wczytuje = false;
      });
    }
  }

  /// Trasy dla wszystkich filtrów (liczniki w menu) i linie do powiadomień o utrudnieniach.
  Future<void> _odswiez(DateTime teraz) async {
    final polaczenie = _polaczenie;
    final rozklady = _dane.lista;
    if (rozklady.isEmpty) return;
    await _planowane.odswiezPolaczenie(polaczenie, rozklady: rozklady, teraz: teraz);
    for (final r in RodzajPojazdu.values) {
      await _planowane.odswiezPolaczenie(polaczenie, rodzaj: r, rozklady: rozklady, teraz: teraz);
    }
    if (!mounted || !_zapisane) return;
    final podroze = _planowane.podrozePolaczenia(polaczenie, teraz: teraz);
    if (podroze == null) return;
    final numery = <String>{
      for (final s in polaczenie.poczatki) ...numeryLiniiPolaczenia(podroze, rozklady, s, polaczenie.dokad)
    }.toList()
      ..sort();
    _ulubione.ustawLiniePolaczen(polaczenie.id, numery);
  }

  void _gwiazdka() {
    if (_zapisane) {
      _kopia = _ulubione.polaczenia.firstWhere((p) => p.id == _kopia.id, orElse: () => _kopia);
      _ulubione.usunPolaczenie(_kopia.id);
    } else {
      _ulubione.dodaj(_polaczenie.kopia());
    }
  }

  String _opisBraku(DateTime teraz) {
    final wszystkie = _planowane.podrozePolaczenia(_polaczenie, teraz: teraz);
    if (_filtr != null && wszystkie != null && wszystkie.isNotEmpty) {
      return 'Nie da się tam dojechać samymi ${_filtr == RodzajPojazdu.tramwaj ? 'tramwajami' : 'autobusami'} – zmień filtr.';
    }
    if (!_dane.gotowe) return 'Wczytuję jeszcze rozkład – za chwilę może się coś pojawić.';
    return 'W najbliższych godzinach nie ma połączenia (nawet z 2 przesiadkami).';
  }

  @override
  Widget build(BuildContext context) {
    final teraz = _teraz;
    final polaczenie = _polaczenie;
    final prog = teraz.subtract(const Duration(seconds: 30));
    final aktualne = _planowane.podrozePolaczenia(polaczenie, rodzaj: _filtr, teraz: teraz);
    List<PodrozZTP>? podroze;
    if (aktualne != null) {
      final widziane = <String>{};
      podroze = [
        for (final p in [...aktualne, ..._historia])
          if (widziane.add(p.id) &&
              (_odGodziny != null
                  ? !_sytuacja.odjazd(p).isBefore(_odGodziny!)
                  : !_sytuacja.odjazd(p).isBefore(prog) &&
                      p.osiagalna(widget.lokalizacja, teraz.add(p.odjazd.difference(_sytuacja.odjazd(p))))))
            p
      ]..sort((a, b) => _sytuacja.odjazd(a).compareTo(_sytuacja.odjazd(b)));
    }
    final przyszle = podroze?.where((p) => !_sytuacja.odjazd(p).isBefore(prog)).toList() ?? <PodrozZTP>[];
    PodrozZTP? polecana;
    for (final p in przyszle) {
      if (_sytuacja.alert(p) != null) continue;
      if (polecana == null || _sytuacja.przyjazd(p).isBefore(_sytuacja.przyjazd(polecana))) polecana = p;
    }
    final tytul = polaczenie.nazwa.isEmpty ? 'Połączenia' : polaczenie.nazwa;
    final marka = Kolory.marka(context);

    final widoczne = podroze == null
        ? <PodrozZTP>[]
        : _pokazWszystkie
            ? podroze
            : podroze.take(podroze.length - przyszle.length + PolaczenieView.naStart).toList();

    return Scaffold(
      appBar: pasekTytulu(context, tytul: tytul, akcje: [
        if (_zapisane)
          TextButton(
            onPressed: () => pokazArkusz(
                context,
                (_) => DodajPolaczenieView(
                    edycja: _ulubione.polaczenia.firstWhere((p) => p.id == _kopia.id, orElse: () => _kopia))),
            child: const Text('Edytuj'),
          ),
        IconButton(
          tooltip: _zapisane ? 'Usuń z ulubionych' : 'Dodaj do ulubionych',
          onPressed: _gwiazdka,
          icon: Icon(_zapisane ? Icons.star : Icons.star_border,
              color: _zapisane ? Kolory.zloto(context) : marka),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        if (polaczenie.drugiStart != null) ...[
          Row(children: [
            Icon(Icons.place, color: marka),
            const SizedBox(width: 6),
            Text(polaczenie.dokad, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ]),
          const SizedBox(height: 8),
          OdjazdyPoczatkow(p: polaczenie, teraz: teraz, filtr: _filtr, lokalizacja: widget.lokalizacja),
        ] else
          BlokTrasy(
            przezroczystosc: 0.07,
            padding: 18,
            child: Row(children: [
              Column(children: [
                Icon(Icons.circle, size: 9, color: marka),
                Container(width: 2, height: 18, color: marka),
                Icon(Icons.place, size: 16, color: marka),
              ]),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(polaczenie.skad, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                const SizedBox(height: 8),
                Text(polaczenie.dokad, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              ]),
            ]),
          ),
        SizedBox(
          height: 48,
          child: Row(children: [
            Text('Rozkład ZTP',
                style: TextStyle(fontWeight: FontWeight.bold, color: Kolory.drugorzedny(context))),
            const Spacer(),
            _menuFiltru(teraz),
            if (_odGodziny != null)
              TextButton(
                  onPressed: () => setState(() {
                        _odGodziny = null;
                        _pokazWszystkie = false;
                        _zmiana();
                      }),
                  child: const Text('Teraz'))
            else if (przyszle.isNotEmpty)
              InkWell(
                onTap: () => przejdz(context, (_) => SzczegolyPodrozyView(podroz: przyszle.first, tytul: polaczenie.tytul)),
                child: Text(opisZaIle(_sytuacja.prognoza(przyszle.first).zaIleMinut(teraz)),
                    style: TextStyle(fontWeight: FontWeight.bold, color: marka)),
              ),
          ]),
        ),
        if (podroze == null)
          Row(children: [
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text(_dane.lista.isEmpty ? 'Pobieram rozkład z ZTP…' : 'Wyznaczam trasy…',
                style: TextStyle(color: Kolory.drugorzedny(context))),
          ])
        else ...[
          SizedBox(
            height: 48,
            child: Row(children: [
              TextButton.icon(
                onPressed: () => setState(() {
                  _odGodziny = (_odGodziny ?? DateTime.now()).subtract(const Duration(minutes: 30));
                  _zmiana();
                }),
                icon: const Icon(Icons.keyboard_arrow_up),
                label: const Text('Wcześniejsze odjazdy', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const Spacer(),
              if (_odGodziny != null) ...[
                if (_wczytuje) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 6),
                Text('od ${godzinaMinuta(_odGodziny!)}', style: TextStyle(color: Kolory.drugorzedny(context))),
              ],
            ]),
          ),
          const Divider(height: 1),
          if (_odGodziny != null && !_wczytuje && podroze.length == przyszle.length)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('Brak wcześniejszych kursów w tym przedziale.',
                  style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context))),
            ),
          if (podroze.isEmpty)
            PustyWidok(ikona: Icons.schedule, tytul: 'Brak połączeń', opis: _opisBraku(teraz)),
          for (final p in widoczne)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Material(
                color: marka.withValues(alpha: przyszle.isNotEmpty && p.id == przyszle.first.id ? 0.14 : 0.05),
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => przejdz(
                      context, (_) => SzczegolyPodrozyView(podroz: p, tytul: polaczenie.tytul, poczatkowa: _sytuacja)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (polaczenie.drugiStart != null && p.przejazdy.isNotEmpty)
                        Text(p.przejazdy.first.skad.nazwa,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: marka)),
                      if (!_tenSamDzien(_sytuacja.odjazd(p), teraz))
                        Text('${_sytuacja.odjazd(p).day}.${_sytuacja.odjazd(p).month.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 12)),
                      KartaPodrozy(podroz: _sytuacja.prognoza(p)),
                      InformacjeTrasy(
                          p: p,
                          lokalizacja: widget.lokalizacja,
                          sytuacja: _sytuacja,
                          polecana: p.id == polecana?.id && _sytuacja.zgloszenia != null),
                    ]),
                  ),
                ),
              ),
            ),
          if (!_pokazWszystkie && przyszle.length > PolaczenieView.naStart)
            TextButton(
              onPressed: () => setState(() => _pokazWszystkie = true),
              child: const SizedBox(height: 56, child: Center(child: Text('Kolejne odjazdy'))),
            ),
        ],
      ]),
    );
  }

  static bool _tenSamDzien(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _menuFiltru(DateTime teraz) {
    return PopupMenuButton<RodzajPojazdu?>(
      tooltip: 'Filtr linii',
      onSelected: (r) => setState(() {
        _filtr = r;
        _historia = [];
        _pokazWszystkie = false;
        _zmiana();
      }),
      itemBuilder: (_) => [
        const PopupMenuItem<RodzajPojazdu?>(value: null, child: Text('Wszystkie')),
        for (final r in RodzajPojazdu.values)
          PopupMenuItem<RodzajPojazdu?>(
            value: r,
            child: Text(() {
              final liczba = _odGodziny == null
                  ? _planowane
                      .podrozePolaczenia(_polaczenie, rodzaj: r, teraz: teraz)
                      ?.where((p) => p.osiagalna(widget.lokalizacja, teraz))
                      .length
                  : null;
              return liczba == null ? r.nazwa : '${r.nazwa} · $liczba';
            }()),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_filtr != null) Text(_filtr!.nazwa),
          const SizedBox(width: 6),
          Icon(Icons.filter_list, color: Kolory.marka(context)),
        ]),
      ),
    );
  }
}

/// Dojście, utrudnienie w pobliżu trasy, „Polecane”, ryzyko przesiadki i opóźnienia linii.
class InformacjeTrasy extends StatelessWidget {
  const InformacjeTrasy({super.key, required this.p, this.lokalizacja, required this.sytuacja, required this.polecana});

  final PodrozZTP p;
  final Wspolrzedna? lokalizacja;
  final SytuacjaTrasy sytuacja;
  final bool polecana;

  @override
  Widget build(BuildContext context) {
    final akcent = Kolory.akcent(context);
    Widget etykieta(IconData ikona, String tekst, [Color? kolor]) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Icon(ikona, size: 14, color: kolor),
            const SizedBox(width: 6),
            Expanded(
                child: Text(tekst, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kolor))),
          ]),
        );
    final minuty = p.dojscie(lokalizacja);
    final z = sytuacja.alert(p);
    final niezdazy = sytuacja.przyjazd(p) == SytuacjaTrasy.niezdazy;
    final przejazdy = p.przejazdy;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (minuty != null) etykieta(Icons.directions_walk, 'Dojście ok. $minuty min'),
      if (z != null)
        etykieta(Icons.warning_amber_rounded, 'Linia ${z.linia} · ${z.typ.nazwa} w pobliżu trasy', akcent)
      else if (polecana && !niezdazy)
        etykieta(Icons.check_circle, 'Polecane', Kolory.statusAktywne(context)),
      if (niezdazy) etykieta(Icons.warning_amber, 'Możesz nie zdążyć na przesiadkę', akcent),
      for (final etap in przejazdy)
        if (sytuacja.opoznienie(etap) ~/ 60 != 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'Linia ${etap.numerLinii} · ${sytuacja.opoznienie(etap) > 0 ? '+' : ''}${sytuacja.opoznienie(etap) ~/ 60} min',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: akcent)),
          ),
    ]);
  }
}

// MARK: - Szczegóły podróży

class SzczegolyPodrozyView extends StatefulWidget {
  const SzczegolyPodrozyView({super.key, required this.podroz, required this.tytul, this.poczatkowa});

  final PodrozZTP podroz;
  final String tytul;
  final SytuacjaTrasy? poczatkowa;

  @override
  State<SzczegolyPodrozyView> createState() => _SzczegolyPodrozyViewState();
}

class _SzczegolyPodrozyViewState extends State<SzczegolyPodrozyView> {
  late SytuacjaTrasy _sytuacja = widget.poczatkowa ?? SytuacjaTrasy();
  Timer? _zegar;
  DateTime _teraz = DateTime.now();

  @override
  void initState() {
    super.initState();
    _odswiez();
    _zegar = Timer.periodic(const Duration(seconds: 30), (_) => _odswiez());
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  Future<void> _odswiez() async {
    final s = await SytuacjaTrasy.aktualna();
    if (mounted) {
      setState(() {
        _sytuacja = s;
        _teraz = DateTime.now();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.podroz;
    final podroz = _sytuacja.prognoza(plan);
    final drugorzedny = TextStyle(fontSize: 12, color: Kolory.drugorzedny(context));
    return Scaffold(
      appBar: pasekTytulu(context, tytul: '${godzinaMinuta(podroz.odjazd)} – ${godzinaMinuta(podroz.przyjazd)}'),
      bottomNavigationBar: () {
        final cel = KursNaMapie.zEtapu(podroz.przejazdy.isEmpty ? null : podroz.przejazdy.first);
        if (cel == null) return null;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), backgroundColor: Kolory.markaCiemny),
                  onPressed: () => przejdz(context, (_) => MapaView(szukany: cel)),
                  icon: Icon(cel.tramwaj ? Icons.tram : Icons.directions_bus),
                  label: Text(cel.tramwaj ? 'Tramwaj' : 'Autobus'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => przejdz(context, (_) => MapaView(szukany: cel.celPrzystanku)),
                  icon: const Icon(Icons.place_outlined),
                  label: const Text('Przystanek'),
                ),
              ),
            ]),
          ),
        );
      }(),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 100), children: [
        // podsumowanie
        if (podroz.odjazd.isBefore(_teraz.subtract(const Duration(seconds: 30))))
          Text('Planowy odjazd ${godzinaMinuta(plan.odjazd)}', style: TextStyle(color: Kolory.drugorzedny(context)))
        else
          Text(opisZaIle(podroz.zaIleMinut(_teraz)),
              style: TextStyle(color: Kolory.marka(context), fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 6, children: [
          _etykieta(Icons.schedule, '${podroz.minutyCalkowite} min', drugorzedny),
          _etykieta(Icons.swap_horiz, opisPrzesiadek(podroz.liczbaPrzesiadek), drugorzedny),
          if (podroz.minutyPieszo > 0) _etykieta(Icons.directions_walk, '${podroz.minutyPieszo} min', drugorzedny),
        ]),
        if (podroz.najszybsza || podroz.najmniejPrzesiadek) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, children: [
            if (podroz.najszybsza)
              PlakietkaPodrozy(tekst: 'Najszybsza', ikona: Icons.bolt, kolor: Kolory.statusAktywne(context)),
            if (podroz.najmniejPrzesiadek)
              PlakietkaPodrozy(tekst: 'Najmniej przesiadek', ikona: Icons.swap_horiz, kolor: Kolory.marka(context)),
          ]),
        ],
        const SizedBox(height: 24),
        InformacjeTrasy(p: plan, sytuacja: _sytuacja, polecana: false),
        const SizedBox(height: 8),
        PlanPodrozy(podroz: podroz),
        const SizedBox(height: 16),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Rozkład ZTP'),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.tytul, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
                'Planowo ${godzinaMinuta(plan.odjazd)} – ${godzinaMinuta(plan.przyjazd)}. '
                'Godziny uwzględniają dostępne prognozy ZTP.',
                style: drugorzedny.copyWith(fontSize: 13)),
            const SizedBox(height: 8),
          ],
        ),
      ]),
    );
  }

  Widget _etykieta(IconData ikona, String tekst, TextStyle styl) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ikona, size: 14, color: styl.color),
        const SizedBox(width: 4),
        Text(tekst, style: styl),
      ]);
}

/// Plan podróży: wsiadanie, przystanki po drodze (zwijane), wysiadanie, przejścia i czekanie na przesiadkę.
class PlanPodrozy extends StatefulWidget {
  const PlanPodrozy({super.key, required this.podroz});

  final PodrozZTP podroz;

  @override
  State<PlanPodrozy> createState() => _PlanPodrozyState();
}

class _PlanPodrozyState extends State<PlanPodrozy> {
  final _zwiniete = <int>{};
  static const _kolumnaCzasu = 46.0, _odstep = 8.0, _znacznik = 12.0;

  @override
  Widget build(BuildContext context) {
    final podroz = widget.podroz;
    final przejazdy = podroz.przejazdy;
    final bloki = <Widget>[];
    for (var i = 0; i < podroz.odcinki.length; i++) {
      final o = podroz.odcinki[i];
      switch (o) {
        case OdcinekPrzejazd(:final przejazd):
          final nr = przejazdy.indexOf(przejazd);
          final czekanie = podroz.oczekiwanie(nr);
          if (nr > 0 && czekanie > 0) {
            bloki.add(_wierszPomocniczy(Icons.hourglass_bottom, 'Czekasz $czekanie min na przesiadkę'));
          }
          bloki.add(_blokPrzejazdu(przejazd, i));
        case OdcinekPrzejscie(:final przejscie):
          PrzejazdOdcinek? nastepny;
          for (final x in podroz.odcinki.skip(i + 1)) {
            if (x is OdcinekPrzejazd) {
              nastepny = x.przejazd;
              break;
            }
          }
          final ktory = przejscie.skad.nazwa == przejscie.dokad.nazwa
              ? (nastepny == null ? '' : (nastepny.tramwaj ? ' (tramwajowy)' : ' (autobusowy)'))
              : '';
          bloki.add(_wierszPomocniczy(Icons.directions_walk,
              'Przejdź na przystanek ${przejscie.dokad.nazwa} ${przejscie.dokad.numerSlupka}$ktory',
              '${przejscie.metry} m · ok. ${przejscie.minuty} min'));
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final b in bloki) Padding(padding: const EdgeInsets.only(bottom: 14), child: b),
      ]),
    );
  }

  Widget _blokPrzejazdu(PrzejazdOdcinek p, int indeks) {
    final kolor = p.tramwaj ? KoloryZTP.tramwaj(context) : KoloryZTP.autobus(context);
    final otwarty = !_zwiniete.contains(indeks);
    return Stack(children: [
      Positioned(
        left: _kolumnaCzasu + _odstep + (_znacznik - 4) / 2,
        top: 10,
        bottom: 10,
        child: Container(width: 4, decoration: BoxDecoration(color: kolor, borderRadius: BorderRadius.circular(2))),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _postoj(p.odjazd, p.skad.nazwa, p.skad.numerSlupka, kolor, 'Wsiadasz'),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: _kolumnaCzasu + 2 * _odstep + _znacznik),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(children: [
                ZnaczekLinii(numer: p.numerLinii, tramwaj: p.tramwaj, duzy: true),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p.tramwaj ? 'Tramwaj' : 'Autobus'} ${p.numerLinii}',
                        style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
                    Text('→ ${p.cel}', style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 2),
                  ]),
                ),
              ]),
            ),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
              onPressed: p.posrednie.isEmpty
                  ? null
                  : () => setState(() => otwarty ? _zwiniete.add(indeks) : _zwiniete.remove(indeks)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${_opisPrzystankow(p.liczbaPrzystankow)} · ${p.minuty} min',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kolor)),
                if (p.posrednie.isNotEmpty)
                  Icon(otwarty ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 16, color: kolor),
              ]),
            ),
          ]),
        ),
        if (otwarty)
          for (final s in p.posrednie)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                SizedBox(
                    width: _kolumnaCzasu,
                    child: Text(godzinaMinuta(s.czas),
                        style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context)))),
                const SizedBox(width: _odstep),
                SizedBox(
                    width: _znacznik,
                    child: Center(
                        child: Container(
                            width: 6, height: 6, decoration: BoxDecoration(color: kolor, shape: BoxShape.circle)))),
                const SizedBox(width: _odstep),
                Expanded(child: Text(s.nazwa, style: const TextStyle(fontSize: 12))),
              ]),
            ),
        _postoj(p.przyjazd, p.dokad.nazwa, p.dokad.numerSlupka, kolor, 'Wysiadasz'),
      ]),
    ]);
  }

  Widget _postoj(DateTime czas, String nazwa, String slupek, Color kolor, String opis) {
    return Row(children: [
      SizedBox(
          width: _kolumnaCzasu,
          child: Text(godzinaMinuta(czas), style: const TextStyle(fontWeight: FontWeight.bold))),
      const SizedBox(width: _odstep),
      Container(
        width: _znacznik,
        height: _znacznik,
        decoration: BoxDecoration(
            color: Kolory.tloKarty(context), shape: BoxShape.circle, border: Border.all(color: kolor, width: 3)),
      ),
      const SizedBox(width: _odstep),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(nazwa, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('$opis · przystanek $slupek', style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
        ]),
      ),
    ]);
  }

  Widget _wierszPomocniczy(IconData ikona, String tekst, [String? podpis]) {
    return Row(children: [
      const SizedBox(width: _kolumnaCzasu + _odstep),
      SizedBox(width: _znacznik, child: Icon(ikona, size: 14, color: Kolory.drugorzedny(context))),
      const SizedBox(width: _odstep),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tekst, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          if (podpis != null) Text(podpis, style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
        ]),
      ),
    ]);
  }

  static String _opisPrzystankow(int n) {
    if (n == 1) return '1 przystanek';
    final r10 = n % 10, r100 = n % 100;
    if (r10 >= 2 && r10 <= 4 && !(r100 >= 12 && r100 <= 14)) return '$n przystanki';
    return '$n przystanków';
  }
}
