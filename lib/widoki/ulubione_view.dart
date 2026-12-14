// Zakładka „Trasy”: ulubione połączenia „skąd → dokąd” (najbliższe podróże z planera) i ulubione linie
// (kolumny kierunków z najbliższymi odjazdami), wyszukiwarka „Dokąd jedziesz?” oraz dodawanie
// połączeń i linii (z UlubioneView.swift).

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../baza/planer_podrozy.dart';
import '../baza/ztp.dart';
import '../model/rozklad_jazdy.dart';
import '../model/ulubione.dart';
import 'kolory.dart';
import 'polaczenie_view.dart';
import 'rozklad_view.dart' show LiniaRozkladView;
import 'trasy_wspolne.dart';
import 'wspolne.dart';

/// Ikona rodzaju pojazdu.
IconData ikonaRodzaju(RodzajPojazdu r) => r == RodzajPojazdu.tramwaj ? Icons.tram : Icons.directions_bus;

/// „Dokąd jedziesz?” – wyszukiwarka połączeń; po wyborze otwiera ekran połączenia w bieżącym stosie.
Future<void> wyszukajPolaczenie(BuildContext context) async {
  ({UlubionePolaczenie polaczenie, Wspolrzedna? lokalizacja})? wynik;
  await pokazArkusz(context, (_) => DodajPolaczenieView(szukaj: (p, l) => wynik = (polaczenie: p, lokalizacja: l)));
  final w = wynik;
  if (w != null && context.mounted) {
    await przejdz(context, (_) => PolaczenieView(polaczenie: w.polaczenie, lokalizacja: w.lokalizacja));
  }
}

/// Pole „Dokąd jedziesz?” na Starcie i w zakładce Trasy.
class PoleSzukaniaPolaczenia extends StatelessWidget {
  const PoleSzukaniaPolaczenia({super.key, required this.akcja});

  final VoidCallback akcja;

  @override
  Widget build(BuildContext context) {
    final marka = Kolory.marka(context);
    return Semantics(
      label: 'Dokąd jedziesz? Wyszukaj połączenie',
      button: true,
      excludeSemantics: true,
      child: Material(
        color: marka.withValues(alpha: 0.13),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18), side: BorderSide(color: marka.withValues(alpha: 0.3))),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: akcja,
          child: SizedBox(
            height: 64,
            child: Row(children: [
              const SizedBox(width: 15),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: Kolory.markaGradient, shape: BoxShape.circle),
                child: const Icon(Icons.search, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 13),
              const Expanded(child: Text('Dokąd jedziesz?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
              Icon(Icons.chevron_right, color: marka),
              const SizedBox(width: 12),
            ]),
          ),
        ),
      ),
    );
  }
}

// MARK: - Zakładka „Trasy”

class UlubioneView extends StatefulWidget {
  const UlubioneView({super.key, this.trasy = false});

  /// true – zakładka „Trasy” (z wyszukiwarką), false – „Moje linie”.
  final bool trasy;

  @override
  State<UlubioneView> createState() => _UlubioneViewState();
}

class _UlubioneViewState extends State<UlubioneView> {
  final _dane = WczytaneRozklady.wspolne;
  final _planowane = PlanowanePodroze.wspolne;
  final _ulubione = Ulubione.wspolne;
  final _klucze = <String, String>{};
  bool _edycja = false;

  @override
  void initState() {
    super.initState();
    _dane.addListener(_zmiana);
    _planowane.addListener(_zmiana);
    _ulubione.addListener(_zmiana);
    _dane.wczytaj();
  }

  @override
  void dispose() {
    _dane.removeListener(_zmiana);
    _planowane.removeListener(_zmiana);
    _ulubione.removeListener(_zmiana);
    super.dispose();
  }

  void _zmiana() {
    if (mounted) setState(() {});
  }

  /// Liczy podróże połączenia, gdy zmieni się czas (co 30 s), rozkład albo połączenie.
  void _policz(UlubionePolaczenie p, DateTime teraz) {
    final k = '${teraz.millisecondsSinceEpoch}|${_dane.wersja}|${p.poczatki.join('/')}→${p.dokad}';
    if (_klucze[p.id] == k) return;
    _klucze[p.id] = k;
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => _planowane.odswiezPolaczenie(p, rozklady: _dane.lista, teraz: teraz));
  }

  void _menuDodaj() {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.alt_route),
            title: const Text('Dodaj połączenie'),
            onTap: () {
              Navigator.pop(c);
              pokazArkusz(context, (_) => const DodajPolaczenieView());
            },
          ),
          ListTile(
            leading: const Icon(Icons.tram),
            title: const Text('Dodaj linię'),
            onTap: () {
              Navigator.pop(c);
              pokazArkusz(context, (_) => const DodajLinieView());
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pusto = _ulubione.polaczenia.isEmpty && _ulubione.linie.isEmpty;
    return Scaffold(
      appBar: pasekTytulu(
        context,
        tytul: widget.trasy ? 'Trasy' : 'Moje linie',
        leading: pusto
            ? null
            : TextButton(
                onPressed: () => setState(() => _edycja = !_edycja), child: Text(_edycja ? 'Gotowe' : 'Edytuj')),
        leadingWidth: 90,
        akcje: [IconButton(tooltip: 'Dodaj', icon: const Icon(Icons.add), onPressed: _menuDodaj)],
      ),
      body: OdswiezanieCo(builder: (context, teraz) => _lista(teraz)),
    );
  }

  Widget _lista(DateTime teraz) {
    final ul = _ulubione;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
      if (widget.trasy) ...[
        PoleSzukaniaPolaczenia(akcja: () => wyszukajPolaczenie(context)),
        const SizedBox(height: 16),
      ],
      _naglowek('Połączenia'),
      if (_edycja)
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: true,
          onReorder: ul.przeniesPolaczenie,
          children: [
            for (final p in ul.polaczenia)
              ListTile(
                key: ValueKey(p.id),
                title: Text(p.tytul),
                leading: IconButton(
                  tooltip: 'Usuń',
                  icon: Icon(Icons.remove_circle, color: Kolory.czerwony(context)),
                  onPressed: () => ul.usunPolaczenie(p.id),
                ),
                trailing: const Icon(Icons.drag_handle),
              ),
          ],
        )
      else
        for (final zapisane in ul.polaczenia)
          () {
            final p = ul.powroty.contains(zapisane.id) ? zapisane.powrot : zapisane;
            _policz(p, teraz);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: WierszPolaczenia(
                polaczenie: p,
                podroze: _planowane.podrozePolaczenia(p, teraz: teraz),
                teraz: teraz,
                ladowanie: !_dane.gotowe,
                otworz: () => przejdz(context, (_) => PolaczenieView(polaczenie: p)),
                wybierz: (kurs) => przejdz(context, (_) => SzczegolyPodrozyView(podroz: kurs, tytul: p.tytul)),
                edytuj: () => pokazArkusz(context, (_) => DodajPolaczenieView(edycja: zapisane)),
              ),
            );
          }(),
      TextButton.icon(
        onPressed: () => pokazArkusz(context, (_) => const DodajPolaczenieView()),
        icon: const Icon(Icons.add_circle),
        label: const Text('Dodaj połączenie'),
      ),
      const SizedBox(height: 12),
      _naglowek('Linie'),
      if (_edycja)
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          onReorder: ul.przeniesLinie,
          children: [
            for (final u in ul.linie)
              ListTile(
                key: ValueKey('l${u.numer}'),
                title: Row(children: [ZnaczekLinii(numer: u.numer, tramwaj: u.tramwaj)]),
                leading: IconButton(
                  tooltip: 'Usuń',
                  icon: Icon(Icons.remove_circle, color: Kolory.czerwony(context)),
                  onPressed: () => ul.przelacz(u),
                ),
                trailing: const Icon(Icons.drag_handle),
              ),
          ],
        )
      else
        for (final u in ul.linie)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: BlokTrasy(child: _wierszLinii(u, teraz))),
      TextButton.icon(
        onPressed: () => pokazArkusz(context, (_) => const DodajLinieView()),
        icon: const Icon(Icons.add_circle),
        label: const Text('Dodaj linię'),
      ),
    ]);
  }

  Widget _naglowek(String tekst) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(tekst.toUpperCase(),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Kolory.drugorzedny(context))),
      );

  Widget _wierszLinii(UlubionaLinia u, DateTime teraz) {
    final skady = {for (final p in _ulubione.polaczenia) ...p.poczatki};
    final l = RozkladZTP.liniaW(u.numer, _dane.lista);
    if (l == null) {
      return Row(children: [
        ZnaczekLinii(numer: u.numer, tramwaj: u.tramwaj, duzy: true),
        const SizedBox(width: 12),
        Expanded(
          child: Text(_dane.gotowe ? 'Linia nie kursuje w obecnym rozkładzie' : 'Wczytuję rozkład…',
              style: TextStyle(color: Kolory.drugorzedny(context))),
        ),
      ]);
    }
    final kolumny = KolumnaLinii.przygotuj(u, l.linia, skady).where((k) => k.widoczna).toList();
    return Column(children: [
      Row(children: [
        InkWell(
          onTap: () => przejdz(context, (_) => LiniaRozkladView(linia: l.linia, rozklad: l.rozklad)),
          child: SizedBox(
            height: 44,
            child: Row(children: [
              ZnaczekLinii(numer: u.numer, tramwaj: u.tramwaj, duzy: true),
              const SizedBox(width: 8),
              const Text('Rozkład', style: TextStyle(fontWeight: FontWeight.bold)),
              const Icon(Icons.chevron_right, size: 16),
            ]),
          ),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: kolumny.isEmpty
              ? null
              : () => pokazArkusz(
                  context, (_) => EdycjaKolumn(numer: u.numer, kolumny: KolumnaLinii.przygotuj(u, l.linia, skady))),
          icon: const Icon(Icons.edit, size: 16),
          label: const Text('Edytuj', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ]),
      const Divider(),
      if (kolumny.isEmpty) const Text('Brak kierunków w rozkładzie', style: TextStyle(fontSize: 12)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < kolumny.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _kolumna(kolumny[i], l.rozklad, teraz)),
        ],
      ]),
    ]);
  }

  Widget _kolumna(KolumnaLinii k, RozkladZTP rozklad, DateTime teraz) {
    final odjazdy = rozklad.odjazdyKolumny(k, teraz);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Z: ${k.start.nazwa}', style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context)), maxLines: 2),
      Text('→ ${k.cel.nazwa}', style: const TextStyle(fontWeight: FontWeight.bold), maxLines: 2),
      const SizedBox(height: 7),
      if (odjazdy.isEmpty)
        Text('Brak odjazdów', style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
      for (final o in odjazdy)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: PoleOdjazdu(
            onTap: () {
              final kurs = rozklad.podrozLinii(o, k.start, k.cel);
              if (kurs != null) {
                przejdz(context, (_) => SzczegolyPodrozyView(podroz: kurs, tytul: '${k.start.nazwa} → ${k.cel.nazwa}'));
              }
            },
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(o.tekst, style: const TextStyle(fontWeight: FontWeight.bold)),
                CzasZeStrzalka(tekst: opisZaIle(o.zaIleMinut(teraz))),
              ],
            ),
          ),
        ),
    ]);
  }
}

/// Edycja kolumn ulubionej linii: które kierunki pokazać i od którego do którego przystanku.
class EdycjaKolumn extends StatefulWidget {
  const EdycjaKolumn({super.key, required this.numer, required this.kolumny});

  final String numer;
  final List<KolumnaLinii> kolumny;

  @override
  State<EdycjaKolumn> createState() => _EdycjaKolumnState();
}

class _EdycjaKolumnState extends State<EdycjaKolumn> {
  @override
  Widget build(BuildContext context) {
    final kolumny = widget.kolumny;
    return Scaffold(
      appBar: pasekTytulu(context,
          tytul: 'Linia ${widget.numer}',
          leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anuluj')),
          leadingWidth: 90,
          akcje: [
            TextButton(
              onPressed: () {
                Ulubione.wspolne.ustawKolumny(kolumny, widget.numer);
                Navigator.pop(context);
              },
              child: const Text('Zapisz', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final k in kolumny)
          SekcjaListy(children: [
            SwitchListTile(
              title: Text('Kierunek ${k.kierunek.cel}', style: const TextStyle(fontWeight: FontWeight.w600)),
              value: k.widoczna,
              onChanged: k.widoczna && kolumny.where((x) => x.widoczna).length == 1
                  ? null
                  : (v) => setState(() => k.widoczna = v),
            ),
            if (k.widoczna) ...[
              _wybor('Skąd', k.od, [for (var j = 0; j < k.kierunek.przystanki.length - 1; j++) j], k, (j) {
                k.od = j;
                if (k.doIndeksu <= j) k.doIndeksu = k.kierunek.przystanki.length - 1;
              }),
              _wybor('Dokąd', k.doIndeksu, [for (var j = k.od + 1; j < k.kierunek.przystanki.length; j++) j], k,
                  (j) => k.doIndeksu = j),
            ],
          ]),
      ]),
    );
  }

  Widget _wybor(String etykieta, int wartosc, List<int> opcje, KolumnaLinii k, void Function(int) ustaw) {
    return ListTile(
      title: Text(etykieta),
      trailing: DropdownButton<int>(
        value: opcje.contains(wartosc) ? wartosc : null,
        underline: const SizedBox.shrink(),
        onChanged: (j) {
          if (j != null) setState(() => ustaw(j));
        },
        items: [
          for (final j in opcje)
            DropdownMenuItem(value: j, child: Text(k.kierunek.przystanki[j].toString(), overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

/// Wiersz ulubionego połączenia: nazwa, trzy najbliższe podróże (dwa starty – po jednej z każdego).
class WierszPolaczenia extends StatelessWidget {
  const WierszPolaczenia({
    super.key,
    required this.polaczenie,
    required this.podroze,
    required this.teraz,
    required this.ladowanie,
    required this.otworz,
    required this.wybierz,
    this.edytuj,
  });

  final UlubionePolaczenie polaczenie;
  final List<PodrozZTP>? podroze;
  final DateTime teraz;
  final bool ladowanie;
  final VoidCallback otworz;
  final void Function(PodrozZTP) wybierz;
  final VoidCallback? edytuj;

  List<PodrozZTP> get _kursy {
    final p = podroze;
    if (p == null) return const [];
    if (polaczenie.drugiStart != null) {
      return [
        for (final start in polaczenie.poczatki)
          for (final x in p.where((x) => x.przejazdy.isNotEmpty && x.przejazdy.first.skad.nazwa == start).take(1)) x
      ];
    }
    return p.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final kursy = _kursy;
    return BlokTrasy(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: otworz,
          onLongPress: edytuj,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(polaczenie.tytul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  if (polaczenie.nazwa.isNotEmpty)
                    Text('${polaczenie.opisStartu} → ${polaczenie.dokad}',
                        style: TextStyle(color: Kolory.drugorzedny(context))),
                ]),
              ),
              if (edytuj != null)
                IconButton(tooltip: 'Edytuj', onPressed: edytuj, icon: const Icon(Icons.edit, size: 18)),
              Text('Wszystkie',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Kolory.marka(context))),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        if (kursy.isEmpty)
          Text(podroze == null || ladowanie ? 'Wyznaczam trasy…' : 'Brak połączeń w najbliższym czasie',
              style: TextStyle(color: Kolory.drugorzedny(context))),
        for (final p in kursy)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PoleOdjazdu(
              onTap: () => wybierz(p),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (polaczenie.drugiStart != null && p.przejazdy.isNotEmpty)
                  Text(p.przejazdy.first.skad.nazwa, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                WierszPodrozyKrotki(podroz: p, teraz: teraz),
              ]),
            ),
          ),
      ]),
    );
  }
}

// MARK: - Nowe połączenie / wyszukiwanie

class DodajPolaczenieView extends StatefulWidget {
  const DodajPolaczenieView({super.key, this.edycja, this.szukaj});

  final UlubionePolaczenie? edycja;

  /// Tryb wyszukiwania („Dokąd jedziesz?”): po „Szukaj połączeń” oddaje połączenie i położenie startu.
  final void Function(UlubionePolaczenie polaczenie, Wspolrzedna? lokalizacja)? szukaj;

  @override
  State<DodajPolaczenieView> createState() => _DodajPolaczenieViewState();
}

class _DodajPolaczenieViewState extends State<DodajPolaczenieView> {
  final _dane = WczytaneRozklady.wspolne;
  late final _skad = TextEditingController(text: widget.edycja?.skad ?? '');
  late final _dokad = TextEditingController(text: widget.edycja?.dokad ?? '');
  late final _nazwa = TextEditingController(text: widget.edycja?.nazwa ?? '');
  late final _drugi = TextEditingController(text: widget.edycja?.drugiStart ?? '');
  late bool _dwa = widget.edycja?.drugiStart != null;
  final _fSkad = FocusNode(), _fDokad = FocusNode(), _fDrugi = FocusNode();

  bool _zGPS = false;
  Position? _pomiar;
  bool _brakZgody = false;
  bool _szukanie = false;
  String? _informacja;
  bool _zapiszWUlubionych = false;
  List<String> _nazwy = [];
  Map<String, Set<RodzajPojazdu>> _rodzaje = {};
  int _liczbaRozkladow = -1;

  bool get _trybSzukania => widget.szukaj != null;

  @override
  void initState() {
    super.initState();
    _dane.addListener(_noweDane);
    for (final f in [_fSkad, _fDokad, _fDrugi]) {
      f.addListener(() => setState(() {}));
    }
    _dane.wczytaj();
    _noweDane();
    if (_trybSzukania) _sprawdzZgode();
    if (!_trybSzukania && widget.edycja == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fSkad.requestFocus());
    }
  }

  @override
  void dispose() {
    _dane.removeListener(_noweDane);
    for (final c in [_skad, _dokad, _nazwa, _drugi]) {
      c.dispose();
    }
    for (final f in [_fSkad, _fDokad, _fDrugi]) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _sprawdzZgode() async {
    try {
      final z = await Geolocator.checkPermission();
      if (z == LocationPermission.always || z == LocationPermission.whileInUse) {
        setState(() => _zGPS = true);
        _pobierzPolozenie();
      }
    } catch (_) {}
  }

  Future<void> _pobierzPolozenie() async {
    try {
      var z = await Geolocator.checkPermission();
      if (z == LocationPermission.denied) z = await Geolocator.requestPermission();
      if (z != LocationPermission.always && z != LocationPermission.whileInUse) {
        if (mounted) setState(() => _brakZgody = true);
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      if (mounted) setState(() => _pomiar = p);
    } catch (_) {
      if (mounted) setState(() => _brakZgody = true);
    }
  }

  void _noweDane() {
    if (!mounted) return;
    final lista = _dane.lista;
    if (lista.length != _liczbaRozkladow) {
      _liczbaRozkladow = lista.length;
      _nazwy = RozkladZTP.nazwyPrzystankowW(lista);
      final mapa = <String, Set<RodzajPojazdu>>{};
      for (final r in lista) {
        for (final p in r.przystanki) {
          mapa.putIfAbsent(p.nazwa, () => {}).add(r.rodzaj);
        }
      }
      _rodzaje = mapa;
    }
    setState(() {});
  }

  static String _bezOgonkow(String s) {
    const z = 'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ', na = 'acelnoszzACELNOSZZ';
    final b = StringBuffer();
    for (final r in s.runes) {
      final c = String.fromCharCode(r);
      final i = z.indexOf(c);
      b.write(i >= 0 ? na[i] : c);
    }
    return b.toString().toLowerCase();
  }

  String? _kanoniczna(String tekst) {
    final t = tekst.trim();
    if (t.isEmpty) return null;
    final k = _bezOgonkow(t);
    for (final n in _nazwy) {
      if (_bezOgonkow(n) == k) return n;
    }
    return null;
  }

  bool get _mozna {
    if (_szukanie) return false;
    if (_zGPS) return (_pomiar?.accuracy ?? 1000) <= 100 && _kanoniczna(_dokad.text) != null;
    final a = _kanoniczna(_skad.text), b = _kanoniczna(_dokad.text);
    if (a == null || b == null) return false;
    if (_dwa) {
      final c = _kanoniczna(_drugi.text);
      if (c == null || c == a || c == b) return false;
    }
    return a != b;
  }

  List<String> _dopasuj(String fraza) {
    final f = _bezOgonkow(fraza);
    final poczatek = _nazwy.where((n) => _bezOgonkow(n).startsWith(f)).toList();
    final srodek = _nazwy.where((n) => _bezOgonkow(n).contains(f) && !poczatek.contains(n));
    return [...poczatek, ...srodek].take(8).toList();
  }

  Widget _transport(String n) => Wrap(spacing: 10, children: [
        for (final r in RodzajPojazdu.values)
          if (_rodzaje[n]?.contains(r) ?? false)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(ikonaRodzaju(r),
                  size: 14, color: r == RodzajPojazdu.tramwaj ? KoloryZTP.tramwaj(context) : KoloryZTP.autobus(context)),
              const SizedBox(width: 3),
              Text(r.nazwa,
                  style: TextStyle(
                      fontSize: 12,
                      color: r == RodzajPojazdu.tramwaj ? KoloryZTP.tramwaj(context) : KoloryZTP.autobus(context))),
            ]),
      ]);

  List<Widget> _podpowiedzi(TextEditingController tekst, bool aktywne, VoidCallback dalej) {
    final fraza = tekst.text.trim();
    if (aktywne && fraza.isNotEmpty && !_nazwy.contains(fraza)) {
      final pasujace = _dopasuj(fraza);
      return [
        if (pasujace.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_nazwy.isEmpty ? 'Wczytuję listę przystanków…' : 'Nie ma takiego przystanku.',
                style: TextStyle(color: Kolory.drugorzedny(context))),
          ),
        for (final n in pasujace)
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(n),
            subtitle: _transport(n),
            onTap: () => setState(() {
              tekst.text = n;
              dalej();
            }),
          ),
      ];
    }
    if (!aktywne && fraza.isNotEmpty && _kanoniczna(fraza) == null && _nazwy.isNotEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Icon(Icons.error_outline, size: 14, color: Kolory.akcent(context)),
            const SizedBox(width: 6),
            Text('Wybierz przystanek z podpowiedzi', style: TextStyle(fontSize: 12, color: Kolory.akcent(context))),
          ]),
        ),
      ];
    }
    return const [];
  }

  Widget _pole(TextEditingController c, FocusNode f, String podpowiedz, IconData ikona, {VoidCallback? dalej}) {
    final marka = Kolory.marka(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      constraints: const BoxConstraints(minHeight: 54),
      decoration: BoxDecoration(color: marka.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(ikona, color: marka),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: c,
            focusNode: f,
            decoration: InputDecoration(hintText: podpowiedz, border: InputBorder.none),
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _informacja = null),
            onSubmitted: (_) => dalej?.call(),
          ),
        ),
      ]),
    );
  }

  /// „Szukaj na mapie”: adres → najbliższy przystanek (OpenStreetMap Nominatim, w miejsce MKLocalSearch).
  Future<void> _szukajAdresu() async {
    setState(() => _szukanie = true);
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'q': '${_dokad.text}, Kraków',
        'limit': '1',
        'viewbox': '19.79,50.13,20.10,49.97',
        'accept-language': 'pl',
      });
      final odp = await http.get(uri, headers: {if (!kIsWeb) 'User-Agent': 'KrakowNaTrasie/1.0 (projekt studencki)'});
      final lista = odp.statusCode == 200 ? jsonDecode(utf8.decode(odp.bodyBytes)) as List : const [];
      if (lista.isEmpty) {
        setState(() => _informacja = 'Nie znaleziono miejsca. Wpisz nazwę przystanku.');
        return;
      }
      final m = lista.first as Map<String, dynamic>;
      final cel = Wspolrzedna(szerokosc: double.parse('${m['lat']}'), dlugosc: double.parse('${m['lon']}'));
      final p = _pobliskie(cel, 1500);
      if (p.isEmpty) {
        setState(() => _informacja = 'Brak przystanku w pobliżu miejsca.');
        return;
      }
      final nazwa = (m['name'] as String?)?.isNotEmpty == true ? m['name'] as String : _dokad.text;
      setState(() {
        _informacja = '$nazwa · ok. ${p.first.metry.round()} m w linii prostej od przystanku ${p.first.nazwa}';
        _dokad.text = p.first.nazwa;
      });
      FocusManager.instance.primaryFocus?.unfocus();
    } catch (_) {
      setState(() => _informacja = 'Nie znaleziono miejsca. Wpisz nazwę przystanku.');
    } finally {
      if (mounted) setState(() => _szukanie = false);
    }
  }

  List<({String nazwa, double metry})> _pobliskie(Wspolrzedna tu, double promien) {
    final wyniki = <String, double>{};
    for (final r in _dane.lista) {
      for (final p in r.przystanki) {
        final d = PlanerPodrozy.odleglosc(tu, p.polozenie);
        if (d <= promien && d < (wyniki[p.nazwa] ?? double.infinity)) wyniki[p.nazwa] = d;
      }
    }
    final l = [for (final e in wyniki.entries) (nazwa: e.key, metry: e.value)]
      ..sort((a, b) => a.metry.compareTo(b.metry));
    return l;
  }

  /// Najlepsze przystanki startowe w promieniu 600 m (najwcześniejszy przyjazd; drugi – innym rodzajem pojazdu).
  Future<List<String>> _najlepszeStarty(Wspolrzedna tu, String cel) async {
    final teraz = DateTime.now();
    final wyniki = <({String nazwa, DateTime przyjazd, bool tramwaj})>[];
    for (final p in _pobliskie(tu, 600)) {
      if (p.nazwa == cel) continue;
      final kursy = await PlanerPodrozy.podrozeAsync(_dane.lista, p.nazwa, cel, teraz);
      final mozliwe = kursy.where((k) => k.osiagalna(tu, teraz)).toList();
      if (mozliwe.isEmpty) continue;
      mozliwe.sort((a, b) => a.przyjazd.compareTo(b.przyjazd));
      final najlepszy = mozliwe.first;
      wyniki.add((nazwa: p.nazwa, przyjazd: najlepszy.przyjazd, tramwaj: najlepszy.przejazdy.first.tramwaj));
    }
    wyniki.sort((a, b) => a.przyjazd.compareTo(b.przyjazd));
    if (wyniki.isEmpty) return const [];
    final pierwszy = wyniki.first;
    final reszta = wyniki.skip(1);
    final drugi = reszta
            .where((w) => w.tramwaj != pierwszy.tramwaj && w.przyjazd.difference(pierwszy.przyjazd).inSeconds <= 900)
            .firstOrNull ??
        reszta.firstOrNull;
    return [pierwszy.nazwa, if (drugi != null) drugi.nazwa];
  }

  Future<void> _zapisz() async {
    final b = _kanoniczna(_dokad.text);
    if (!_mozna || b == null) return;
    Wspolrzedna? lokalizacja;
    var starty = [
      if (_kanoniczna(_skad.text) != null) _kanoniczna(_skad.text)!,
      if (_dwa && _kanoniczna(_drugi.text) != null) _kanoniczna(_drugi.text)!,
    ];
    final p = _pomiar;
    if (_zGPS && p != null) {
      setState(() => _szukanie = true);
      final tu = Wspolrzedna(szerokosc: p.latitude, dlugosc: p.longitude);
      lokalizacja = tu;
      starty = await _najlepszeStarty(tu, b);
      if (mounted) setState(() => _szukanie = false);
    }
    if (starty.isEmpty) {
      setState(() =>
          _informacja = 'Brak osiągalnego odjazdu w promieniu 600 m. Wybierz inny przystanek początkowy.');
      return;
    }
    final polaczenie = UlubionePolaczenie(
      id: widget.edycja?.id,
      nazwa: _nazwa.text.trim(),
      skad: starty.first,
      dokad: b,
      drugiStart: starty.length > 1 ? starty[1] : null,
    );
    if (widget.edycja != null) {
      Ulubione.wspolne.zmien(polaczenie);
    } else if (!_trybSzukania || _zapiszWUlubionych) {
      Ulubione.wspolne.dodaj(polaczenie);
    }
    widget.szukaj?.call(polaczenie, lokalizacja);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final drugorzedny = TextStyle(fontSize: 12, color: Kolory.drugorzedny(context));
    final a = _kanoniczna(_skad.text), b = _kanoniczna(_dokad.text);
    final tytul = _trybSzukania
        ? 'Dokąd jedziesz?'
        : widget.edycja == null
            ? 'Nowe połączenie'
            : 'Edytuj połączenie';
    final pokazLinie = !_zGPS && a != null && b != null && a != b;
    final linie = <LiniaZTP>[];
    if (pokazLinie) {
      final numery = <String>{};
      final poczatki = [a, if (_dwa && _kanoniczna(_drugi.text) != null) _kanoniczna(_drugi.text)!];
      for (final s in poczatki) {
        for (final l in RozkladZTP.liniePolaczeniaW(_dane.lista, s, b)) {
          if (numery.add(l.numer)) linie.add(l);
        }
      }
    }
    return Scaffold(
      appBar: pasekTytulu(context,
          tytul: tytul,
          leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anuluj')),
          leadingWidth: 90),
      body: AbsorbPointer(
        absorbing: _szukanie,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
          SekcjaListy(naglowek: 'Skąd', children: [
            if (_trybSzukania)
              ListTile(
                leading: Icon(_zGPS ? Icons.my_location : Icons.location_searching, color: Kolory.marka(context)),
                title: const Text('Twoja lokalizacja'),
                trailing: _zGPS ? const Text('Zmień') : null,
                onTap: () => setState(() {
                  _zGPS = !_zGPS;
                  _informacja = null;
                  if (_zGPS) {
                    _pobierzPolozenie();
                    _fDokad.requestFocus();
                  } else {
                    _fSkad.requestFocus();
                  }
                }),
              ),
            if (_zGPS) ...[
              if ((_pomiar?.accuracy ?? 0) > 100)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'Lokalizacja jest zbyt przybliżona. Włącz dokładne położenie lub wybierz przystanek ręcznie.',
                      style: TextStyle(fontSize: 12)),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                    _brakZgody
                        ? 'Zezwól na lokalizację lub wybierz Zmień i wpisz przystanek.'
                        : _pomiar == null
                            ? 'Ustalam położenie…'
                            : 'Przystanki do 600 m',
                    style: drugorzedny),
              ),
            ] else ...[
              Padding(
                padding: const EdgeInsets.all(8),
                child: _pole(_skad, _fSkad, 'Przystanek początkowy', Icons.trip_origin,
                    dalej: () => _fDokad.requestFocus()),
              ),
              ..._podpowiedzi(_skad, _fSkad.hasFocus, () => _fDokad.requestFocus()),
              if (_dwa) ...[
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(children: [
                    Expanded(
                        child: _pole(_drugi, _fDrugi, 'Drugi przystanek początkowy', Icons.trip_origin,
                            dalej: () => _fDokad.requestFocus())),
                    IconButton(
                      tooltip: 'Usuń drugi przystanek',
                      icon: Icon(Icons.remove_circle, color: Kolory.akcent(context)),
                      onPressed: () => setState(() {
                        _drugi.clear();
                        _dwa = false;
                      }),
                    ),
                  ]),
                ),
                ..._podpowiedzi(_drugi, _fDrugi.hasFocus, () => _fDokad.requestFocus()),
                if (_kanoniczna(_drugi.text) != null &&
                    (_kanoniczna(_drugi.text) == a || _kanoniczna(_drugi.text) == b))
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('Wybierz trzy różne przystanki.',
                        style: TextStyle(fontSize: 12, color: Kolory.akcent(context))),
                  ),
              ] else
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('Drugi punkt startowy'),
                  onTap: () => setState(() {
                    _dwa = true;
                    _fDrugi.requestFocus();
                  }),
                ),
            ],
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text('DOKĄD',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Kolory.drugorzedny(context))),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _zGPS
                  ? null
                  : () => setState(() {
                        final t = _skad.text;
                        _skad.text = _dokad.text;
                        _dokad.text = t;
                      }),
              icon: const Icon(Icons.swap_vert, size: 16),
              label: const Text('Zamień', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ]),
          SekcjaListy(children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: _pole(_dokad, _fDokad, 'Przystanek, adres lub miejsce', Icons.place,
                  dalej: () => FocusManager.instance.primaryFocus?.unfocus()),
            ),
            ..._podpowiedzi(_dokad, _fDokad.hasFocus, () => FocusManager.instance.primaryFocus?.unfocus()),
            if (b != null)
              Padding(padding: const EdgeInsets.all(12), child: _transport(b))
            else if (_dokad.text.length >= 3)
              ListTile(
                  leading: const Icon(Icons.map_outlined), title: const Text('Szukaj na mapie'), onTap: _szukajAdresu),
            if (_informacja != null)
              Padding(padding: const EdgeInsets.all(12), child: Text(_informacja!, style: drugorzedny)),
            if (_szukanie)
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Row(children: [
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 8),
                    Text('Szukam…'),
                  ])),
          ]),
          if (_trybSzukania) ...[
            const SizedBox(height: 16),
            SekcjaListy(children: [
              SwitchListTile(
                title: const Text('Zapisz w Moich połączeniach'),
                value: _zapiszWUlubionych,
                onChanged: (v) => setState(() => _zapiszWUlubionych = v),
              ),
            ]),
          ],
          if (!_trybSzukania || _zapiszWUlubionych) ...[
            const SizedBox(height: 16),
            SekcjaListy(naglowek: 'Nazwa (opcjonalnie)', children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                    controller: _nazwa, decoration: const InputDecoration(hintText: 'np. Do pracy', border: InputBorder.none)),
              ),
            ]),
          ],
          if (pokazLinie) ...[
            const SizedBox(height: 16),
            SekcjaListy(naglowek: 'Linie bez przesiadki', children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: linie.isEmpty
                    ? Text(_dane.gotowe ? 'Tylko z przesiadką' : 'Wczytuję rozkład…',
                        style: TextStyle(color: Kolory.drugorzedny(context)))
                    : Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final l in linie)
                          ZnaczekLinii(numer: l.numer, tramwaj: l.rodzaj == RodzajPojazdu.tramwaj, duzy: true),
                      ]),
              ),
            ]),
          ],
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _mozna ? _zapisz : null,
            child: Text(_trybSzukania ? 'Szukaj połączeń' : 'Zapisz połączenie'),
          ),
        ),
      ),
    );
  }
}

// MARK: - Dodawanie linii

class DodajLinieView extends StatefulWidget {
  const DodajLinieView({super.key, this.obserwacja = false});

  /// true – „Obserwuj linie” (alerty o utrudnieniach), false – ulubione linie.
  final bool obserwacja;

  @override
  State<DodajLinieView> createState() => _DodajLinieViewState();
}

class _DodajLinieViewState extends State<DodajLinieView> {
  final _dane = WczytaneRozklady.wspolne;
  final _ulubione = Ulubione.wspolne;
  String _numer = '';

  @override
  void initState() {
    super.initState();
    _dane.addListener(_zmiana);
    _ulubione.addListener(_zmiana);
    _dane.wczytaj();
  }

  @override
  void dispose() {
    _dane.removeListener(_zmiana);
    _ulubione.removeListener(_zmiana);
    super.dispose();
  }

  void _zmiana() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final fraza = _numer.trim().toLowerCase();
    final linie = [
      for (final r in _dane.lista)
        for (final l in r.linie)
          if (fraza.isEmpty || l.numer.toLowerCase().startsWith(fraza)) l
    ]..sort(LiniaZTP.porownaj);
    final obserwacja = widget.obserwacja;
    return Scaffold(
      appBar: pasekTytulu(context, tytul: obserwacja ? 'Obserwuj linie' : 'Dodaj linię', akcje: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Gotowe', style: TextStyle(fontWeight: FontWeight.bold))),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SekcjaListy(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(hintText: 'Numer linii, np. 52', border: InputBorder.none),
              keyboardType: TextInputType.number,
              onChanged: (t) => setState(() => _numer = t),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        SekcjaListy(
          naglowek: _numer.isEmpty ? 'Wszystkie linie' : 'Podpowiedzi',
          stopka: Text(
              obserwacja
                  ? 'Dotknij linii, żeby włączyć lub wyłączyć alerty.'
                  : 'Stuknij, żeby dodać lub usunąć linię z ulubionych.',
              style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
          children: [
            if (_dane.lista.isEmpty)
              const ListTile(
                  leading: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  title: Text('Wczytuję rozkład…'))
            else if (linie.isEmpty)
              const ListTile(title: Text('Nie ma linii o takim numerze.')),
            for (final l in linie.take(80))
              () {
                final ulubiona =
                    obserwacja ? _ulubione.linieDoPowiadomien.contains(l.numer) : _ulubione.czyUlubiona(l.numer);
                final tramwaj = l.rodzaj == RodzajPojazdu.tramwaj;
                return ListTile(
                  onTap: () {
                    if (obserwacja) {
                      _ulubione.obserwuj(l.numer, !ulubiona);
                    } else {
                      _ulubione.przelacz(UlubionaLinia(numer: l.numer, tramwaj: tramwaj));
                    }
                  },
                  leading: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(ikonaRodzaju(l.rodzaj),
                        color: tramwaj ? KoloryZTP.tramwaj(context) : KoloryZTP.autobus(context)),
                    const SizedBox(width: 8),
                    ZnaczekLinii(numer: l.numer, tramwaj: tramwaj, duzy: true),
                  ]),
                  title: Text(l.kierunki.map((k) => k.cel).join(' ↔ '), maxLines: 2, style: const TextStyle(fontSize: 14)),
                  trailing: Icon(
                    obserwacja
                        ? (ulubiona ? Icons.notifications : Icons.notifications_none)
                        : (ulubiona ? Icons.star : Icons.star_border),
                    color: ulubiona ? Kolory.zloto(context) : Kolory.drugorzedny(context),
                  ),
                );
              }(),
          ],
        ),
      ]),
    );
  }
}
