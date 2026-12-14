// Rozkład jazdy (dane GTFS ZTP Kraków), układ podobny do Jak Dojadę:
// 1) tramwaj / autobus → numer linii,
// 2) linia: trasa na mapie + lista przystanków, zmiana kierunku,
// 3) przystanek: podświetlona kropka na mapie, najbliższe odjazdy i rozkład na cały dzień.

import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import 'podpowiedzi.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../baza/baza.dart';
import '../baza/ztp.dart';
import '../model/formatowanie_daty.dart';
import '../model/rozklad_jazdy.dart';
import 'kolory.dart';
import 'wspolne.dart';
import '../model/ulubione.dart';

// MARK: - 1. Wybór linii

class RozkladView extends StatefulWidget {
  const RozkladView({super.key});

  @override
  State<RozkladView> createState() => _RozkladViewState();
}

class _RozkladViewState extends State<RozkladView> {
  RodzajPojazdu _rodzaj = RodzajPojazdu.tramwaj;
  final Map<RodzajPojazdu, RozkladZTP> _rozklady = {};
  String? _blad;
  final _szukaj = TextEditingController();

  RozkladZTP? get _rozklad => _rozklady[_rodzaj];

  List<LiniaZTP> _linie(bool nocne) {
    final fraza = _szukaj.text.trim();
    return (_rozklad?.linie ?? const <LiniaZTP>[])
        .where((l) => l.jestNocna == nocne && (fraza.isEmpty || l.numer.startsWith(fraza)))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _wczytaj();
  }

  @override
  void dispose() {
    _szukaj.dispose();
    super.dispose();
  }

  Future<void> _wczytaj() async {
    final r = _rodzaj;
    // zawsze pytamy BazaZTP (z pamięci – natychmiast): mogła już podmienić rozkład na nową wersję ZTP
    final gotowy = BazaZTP.gotowy(r);
    if (gotowy != null) {
      if (!identical(_rozklady[r], gotowy)) setState(() => _rozklady[r] = gotowy);
      return;
    }
    if (_blad != null) setState(() => _blad = null);
    try {
      final rozklad = await BazaZTP.rozklad(r);
      if (mounted && !identical(_rozklady[r], rozklad)) setState(() => _rozklady[r] = rozklad);
    } catch (error) {
      if (mounted && r == _rodzaj) setState(() => _blad = komunikatBledu(error));
    }
  }

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'rozklad', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    final rozklad = _rozklad;
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context, tytul: 'Rozkład jazdy'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // .searchable(prompt: "Numer linii")
          TextField(
            controller: _szukaj,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Numer linii',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              filled: true,
              fillColor: Kolory.drugorzedny(context).withValues(alpha: 0.12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              suffixIcon: _szukaj.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.cancel, size: 18),
                      onPressed: () => setState(() => _szukaj.clear()),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<RodzajPojazdu>(
            showSelectedIcon: false,
            segments: [
              for (final r in RodzajPojazdu.values)
                ButtonSegment(value: r, label: Text(r.nazwa), icon: Icon(r.ikona, size: 18)),
            ],
            selected: {_rodzaj},
            onSelectionChanged: (s) {
              setState(() => _rodzaj = s.first);
              _wczytaj();
            },
          ),
          const SizedBox(height: 20),
          if (rozklad != null) ...[
            _sekcja(context, 'Linie dzienne', _linie(false), rozklad),
            _sekcja(context, 'Linie nocne', _linie(true), rozklad),
            if (_linie(false).isEmpty && _linie(true).isEmpty)
              PustyWidok(
                tytul: 'Brak wyników dla „${_szukaj.text}”',
                ikona: Icons.search,
                opis: 'Sprawdź pisownię lub spróbuj innego numeru.',
              ),
            Text('Rozkład planowy ZTP Kraków (GTFS, CC BY 4.0), wersja ${rozklad.wersja}.',
                style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
          ] else if (_blad != null)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  PustyWidok(tytul: 'Nie udało się pobrać rozkładu', ikona: Icons.wifi_off, opis: _blad),
                  OutlinedButton(onPressed: _wczytaj, child: const Text('Spróbuj ponownie')),
                ],
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 60),
              child: Ladowanie(tekst: 'Pobieram rozkład z ZTP…'),
            ),
        ],
      ),
    );
  }

  Widget _sekcja(BuildContext context, String tytul, List<LiniaZTP> linie, RozkladZTP rozklad) {
    if (linie.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tytul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          // LazyVGrid(.adaptive(minimum: 62))
          LayoutBuilder(builder: (context, ograniczenia) {
            final kolumny = ((ograniczenia.maxWidth + 10) / 72).floor().clamp(1, 20);
            final szer = (ograniczenia.maxWidth - 10 * (kolumny - 1)) / kolumny;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final linia in linie)
                  SizedBox(
                    width: szer,
                    height: 52,
                    child: Material(
                      color: linia.kolor(context),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => przejdz(context, (_) => LiniaRozkladView(linia: linia, rozklad: rozklad)),
                        child: Semantics(
                          label: linia.toString(),
                          child: Center(
                            child: Text(linia.numer,
                                style: const TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

// MARK: - 2. Linia: trasa i przystanki

class LiniaRozkladView extends StatefulWidget {
  const LiniaRozkladView({super.key, required this.linia, required this.rozklad});

  final LiniaZTP linia;
  final RozkladZTP rozklad;

  @override
  State<LiniaRozkladView> createState() => _LiniaRozkladViewState();
}

class _LiniaRozkladViewState extends State<LiniaRozkladView> {
  int _nrKierunku = 0;

  KierunekLinii get _kierunek => widget.linia.kierunki[_nrKierunku];

  void _otworz(PrzystanekZTP p) => przejdz(
      context,
      (_) => PrzystanekRozkladView(
          linia: widget.linia, rozklad: widget.rozklad, nrKierunku: _nrKierunku, przystanek: p));

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'rozklad', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    final linia = widget.linia;
    final kierunek = _kierunek;
    final kolor = linia.kolor(context);
    final n = kierunek.przystanki.length;
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context, tytul: linia.toString(), akcje: [
        ListenableBuilder(
          listenable: Ulubione.wspolne,
          builder: (context, _) {
            final u = Ulubione.wspolne;
            final obserwowana = u.linieDoPowiadomien.contains(linia.numer);
            final ulubiona = u.czyUlubiona(linia.numer);
            return Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: obserwowana ? 'Wycisz linię' : 'Obserwuj linię',
                icon: Icon(obserwowana ? Icons.notifications : Icons.notifications_none),
                onPressed: () => u.obserwuj(linia.numer, !obserwowana),
              ),
              IconButton(
                tooltip: ulubiona ? 'Usuń z Moich linii' : 'Dodaj do Moich linii',
                icon: Icon(ulubiona ? Icons.star : Icons.star_border,
                    color: ulubiona ? Kolory.zloto(context) : Kolory.marka(context)),
                onPressed: () =>
                    u.przelacz(UlubionaLinia(numer: linia.numer, tramwaj: linia.rodzaj == RodzajPojazdu.tramwaj)),
              ),
            ]);
          },
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.only(top: 16),
        children: [
          SekcjaListy(children: [
            WierszBezOdstepow(
              child: SizedBox(
                height: 260,
                child: MapaTrasy(kierunek: kierunek, kolor: kolor, wybrany: null, wybierz: _otworz),
              ),
            ),
          ]),
          SekcjaListy(children: [
            NaglowekKierunku(
              linia: linia,
              kierunek: kierunek,
              zmien: () => setState(() => _nrKierunku = (_nrKierunku + 1) % linia.kierunki.length),
            ),
          ]),
          SekcjaListy(
            naglowek: 'Przystanki',
            bezOdstepow: true,
            children: [
              Column(
                children: [
                  for (var i = 0; i < n; i++)
                    InkWell(
                      onTap: () => _otworz(kierunek.przystanki[i]),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            OsPrzystankow(kolor: kolor, pierwszy: i == 0, ostatni: i == n - 1),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                kierunek.przystanki[i].nazwa,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: i == 0 || i == n - 1 ? FontWeight.w600 : FontWeight.normal,
                                ),
                              ),
                            ),
                            Icon(Icons.chevron_right,
                                size: 20, color: Kolory.drugorzedny(context).withValues(alpha: 0.6)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pionowa linia z kropką – „oś” trasy przy liście przystanków.
class OsPrzystankow extends StatelessWidget {
  const OsPrzystankow({super.key, required this.kolor, required this.pierwszy, required this.ostatni});

  final Color kolor;
  final bool pierwszy;
  final bool ostatni;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 46,
      child: Column(
        children: [
          Expanded(child: Container(width: 4, color: pierwszy ? Colors.transparent : kolor)),
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: pierwszy || ostatni ? kolor : Kolory.tloKarty(context),
              shape: BoxShape.circle,
              border: Border.all(color: kolor, width: 3),
            ),
          ),
          Expanded(child: Container(width: 4, color: ostatni ? Colors.transparent : kolor)),
        ],
      ),
    );
  }
}

/// Kafelek z numerem linii, kierunkiem i przyciskiem zmiany kierunku.
class NaglowekKierunku extends StatelessWidget {
  const NaglowekKierunku({super.key, required this.linia, required this.kierunek, required this.zmien});

  final LiniaZTP linia;
  final KierunekLinii kierunek;
  final VoidCallback zmien;

  @override
  Widget build(BuildContext context) {
    final szary = Kolory.drugorzedny(context);
    return Row(
      children: [
        Container(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: linia.kolor(context), borderRadius: BorderRadius.circular(10)),
          child: Text(linia.numer,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Kierunek', style: TextStyle(fontSize: 12, color: szary)),
              Text(kierunek.cel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              Text('z: ${kierunek.poczatek}', style: TextStyle(fontSize: 12, color: szary)),
            ],
          ),
        ),
        if (linia.kierunki.length > 1)
          Tooltip(
            message: 'Zmień kierunek',
            child: Material(
              color: Kolory.marka(context).withValues(alpha: 0.12),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: zmien,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.swap_vert, color: Kolory.marka(context)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// MARK: - 3. Przystanek: odjazdy

class PrzystanekRozkladView extends StatefulWidget {
  const PrzystanekRozkladView({
    super.key,
    required this.linia,
    required this.rozklad,
    required this.nrKierunku,
    required this.przystanek,
  });

  final LiniaZTP linia;
  final RozkladZTP rozklad;
  final int nrKierunku;
  final PrzystanekZTP przystanek;

  @override
  State<PrzystanekRozkladView> createState() => _PrzystanekRozkladViewState();
}

class _PrzystanekRozkladViewState extends State<PrzystanekRozkladView> {
  late int _nrKierunku = widget.nrKierunku;
  late PrzystanekZTP _przystanek = widget.przystanek;

  /// Wybrana data i godzina; null = „teraz” (na żywo).
  DateTime? _wybranaChwila;
  Timer? _zegar;

  KierunekLinii get _kierunek => widget.linia.kierunki[_nrKierunku];

  @override
  void initState() {
    super.initState();
    // co 30 s odświeżamy „za X min” i to, który odjazd jest najbliższy
    _zegar = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  /// Po zmianie kierunku przechodzimy na słupek o tej samej nazwie po drugiej stronie ulicy.
  void _zmienKierunek() {
    setState(() {
      _nrKierunku = (_nrKierunku + 1) % widget.linia.kierunki.length;
      _przystanek = _kierunek.odpowiednik(_przystanek);
    });
  }

  @override
  Widget build(BuildContext context) {
    final linia = widget.linia;
    final kolor = linia.kolor(context);
    final teraz = DateTime.now();
    final chwila = _wybranaChwila ?? teraz;
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context, tytul: '${linia.numer} · ${_przystanek.nazwa}'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 260,
              child: MapaTrasy(
                kierunek: _kierunek,
                kolor: kolor,
                wybrany: _przystanek,
                wybierz: (p) => setState(() => _przystanek = p),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _karta(Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.location_on, color: kolor),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(_przystanek.nazwa, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Kolory.drugorzedny(context).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(_przystanek.numerSlupka,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const Divider(height: 24),
              NaglowekKierunku(linia: linia, kierunek: _kierunek, zmien: _zmienKierunek),
            ],
          )),
          const SizedBox(height: 16),
          _wyborDaty(context, teraz),
          const SizedBox(height: 16),
          _najblizsze(context, chwila, teraz),
          const SizedBox(height: 16),
          _rozkladDnia(context, chwila, _wybranaChwila == null),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: kolor,
                backgroundColor: kolor.withValues(alpha: 0.1),
                side: BorderSide.none,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => pokazArkusz(
                context,
                (_) => TabliczkaView(
                  linia: linia,
                  rozklad: widget.rozklad,
                  kierunek: _kierunek,
                  przystanek: _przystanek,
                  od: _wybranaChwila ?? DateTime.now(),
                ),
              ),
              icon: const Icon(Icons.table_chart),
              label: const Text('Pełna tabliczka przystankowa', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  // MARK: Wybór daty i godziny

  Widget _wyborDaty(BuildContext context, DateTime teraz) {
    final dzisiaj = RozkladZTP.poczatekDnia(teraz);
    final wybranyDzien = RozkladZTP.poczatekDnia(_wybranaChwila ?? teraz);
    final kolor = widget.linia.kolor(context);
    final chwila = _wybranaChwila ?? teraz;
    return _karta(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Kiedy jedziesz?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
            if (_wybranaChwila != null)
              TextButton(
                onPressed: () => setState(() => _wybranaChwila = null),
                child: const Text('Teraz', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // szybki wybór dnia: dziś + 6 kolejnych
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Builder(builder: (context) {
                  final dzien = RozkladZTP.dodajDni(dzisiaj, i);
                  final zaznaczony = dzien == wybranyDzien;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Material(
                      color: zaznaczony ? kolor : Kolory.drugorzedny(context).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _wybierzDzien(dzien, teraz),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 54),
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                          child: DefaultTextStyle.merge(
                            style: TextStyle(color: zaznaczony ? Colors.white : Kolory.glowny(context)),
                            child: Column(
                              children: [
                                Text(i == 0 ? 'Dziś' : (i == 1 ? 'Jutro' : dzienTygodniaSkrot(dzien)),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text(dzienIMiesiacSkrot(dzien), style: const TextStyle(fontSize: 11)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // DatePicker("Data i godzina", [.date, .hourAndMinute])
        Row(
          children: [
            const Expanded(child: Text('Data i godzina', style: TextStyle(fontSize: 15))),
            _przyciskWyboru(context, dataSkrocona(chwila), () => _wybierzDate(teraz)),
            const SizedBox(width: 6),
            _przyciskWyboru(context, godzina(chwila), () => _wybierzGodzine(teraz)),
          ],
        ),
      ],
    ));
  }

  Widget _przyciskWyboru(BuildContext context, String tekst, VoidCallback akcja) => Material(
        color: Kolory.drugorzedny(context).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: akcja,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(tekst, style: const TextStyle(fontSize: 15)),
          ),
        ),
      );

  Future<void> _wybierzDate(DateTime teraz) async {
    final chwila = _wybranaChwila ?? teraz;
    final data = await showDatePicker(
      context: context,
      initialDate: chwila,
      firstDate: RozkladZTP.dodajDni(RozkladZTP.poczatekDnia(teraz), -30),
      lastDate: RozkladZTP.dodajDni(RozkladZTP.poczatekDnia(teraz), 365),
      locale: const Locale('pl', 'PL'),
    );
    if (data == null || !mounted) return;
    setState(() => _wybranaChwila = DateTime(data.year, data.month, data.day, chwila.hour, chwila.minute));
  }

  Future<void> _wybierzGodzine(DateTime teraz) async {
    final chwila = _wybranaChwila ?? teraz;
    final czas = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(chwila),
      builder: (context, dziecko) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: dziecko!),
    );
    if (czas == null || !mounted) return;
    setState(() => _wybranaChwila = DateTime(chwila.year, chwila.month, chwila.day, czas.hour, czas.minute));
  }

  /// Dzień z paska: dziś = „teraz”, inny dzień = ta sama godzina co wybrana (domyślnie obecna).
  void _wybierzDzien(DateTime dzien, DateTime teraz) {
    if (dzien == RozkladZTP.poczatekDnia(teraz)) {
      setState(() => _wybranaChwila = null);
      return;
    }
    final g = _wybranaChwila ?? teraz;
    setState(() => _wybranaChwila = DateTime(dzien.year, dzien.month, dzien.day, g.hour, g.minute));
  }

  // MARK: Najbliższe odjazdy

  Widget _najblizsze(BuildContext context, DateTime chwila, DateTime teraz) {
    final naZywo = _wybranaChwila == null;
    final lista = widget.rozklad.najblizsze(_kierunek, _przystanek, chwila);
    final kolor = widget.linia.kolor(context);
    final szary = Kolory.drugorzedny(context);
    return _karta(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(naZywo ? 'Najbliższe odjazdy' : 'Odjazdy od ${krotkaDataIGodzina(chwila)}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        if (lista.isEmpty)
          Text('Brak odjazdów w najbliższym czasie.', style: TextStyle(fontSize: 17, color: szary))
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(lista.first.tekst,
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: kolor, height: 1.1)),
              if (naZywo) ...[
                const SizedBox(width: 8),
                Text(_zaIle(lista.first, teraz),
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: szary)),
              ],
            ],
          ),
          if (lista.first.cel != _kierunek.cel)
            Text('Kurs do: ${lista.first.cel}', style: TextStyle(fontSize: 12, color: szary)),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final o in lista.skip(1))
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                        color: kolor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        Text(o.tekst,
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()])),
                        if (naZywo) Text(_zaIle(o, teraz), style: TextStyle(fontSize: 11, color: szary)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    ));
  }

  String _zaIle(Odjazd o, DateTime teraz) {
    final m = o.zaIleMinut(teraz);
    if (m == 0) return 'teraz';
    if (m < 60) return 'za $m min';
    return 'za ${m ~/ 60} h ${m % 60} min';
  }

  // MARK: Rozkład dnia (godzina | minuty)

  Widget _rozkladDnia(BuildContext context, DateTime chwila, bool naZywo) {
    final rozklad = widget.rozklad;
    // na żywo: po ostatnim kursie dnia pokazujemy od razu rozkład na jutro
    final tegoDnia = rozklad.odjazdy(_kierunek, _przystanek, chwila);
    final przeskok = naZywo && tegoDnia.isNotEmpty && tegoDnia.every((o) => o.czas.isBefore(chwila));
    final dzien = przeskok ? RozkladZTP.dodajDni(chwila, 1) : chwila;
    final odjazdy = przeskok ? rozklad.odjazdy(_kierunek, _przystanek, dzien) : tegoDnia;
    final nastepne = rozklad.najblizsze(_kierunek, _przystanek, chwila, ile: 1);
    final godzina = przeskok ? -1 : chwila.hour;
    final dzisiaj = RozkladZTP.poczatekDnia(DateTime.now());
    final dzienP = RozkladZTP.poczatekDnia(dzien);
    final tytul = dzienP == dzisiaj
        ? 'Rozkład na dziś'
        : (dzienP == RozkladZTP.dodajDni(dzisiaj, 1) ? 'Rozkład na jutro' : 'Rozkład dnia');
    final szary = Kolory.drugorzedny(context);

    return _karta(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(tytul, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
            Text(dzienTygodniaIData(dzien), style: TextStyle(fontSize: 12, color: szary)),
          ],
        ),
        const SizedBox(height: 10),
        if (odjazdy.isEmpty)
          Text('Tego dnia linia nie odjeżdża z tego przystanku w tym kierunku.',
              style: TextStyle(fontSize: 17, color: szary)),
        TabelaGodzin(
          odjazdy: odjazdy,
          kierunek: _kierunek,
          kolor: widget.linia.kolor(context),
          chwila: chwila,
          nastepny: nastepne.isEmpty ? null : nastepne.first,
          biezacaGodzina: godzina,
        ),
      ],
    ));
  }

  Widget _karta(Widget tresc) => Builder(
        builder: (context) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Kolory.tloKarty(context),
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: tresc,
        ),
      );
}

String _litera(int i) => String.fromCharCode(97 + i % 26);

/// Wiersze „godzina | minuty” jednego dnia: minione wyszarzone, następny odjazd wyróżniony,
/// kursy do innego celu oznaczone literą (a, b…) z legendą pod spodem.
class TabelaGodzin extends StatelessWidget {
  const TabelaGodzin({
    super.key,
    required this.odjazdy,
    required this.kierunek,
    required this.kolor,
    required this.chwila,
    required this.nastepny,
    required this.biezacaGodzina,
  });

  final List<Odjazd> odjazdy;
  final KierunekLinii kierunek;
  final Color kolor;
  final DateTime chwila;
  final Odjazd? nastepny;
  final int biezacaGodzina;

  @override
  Widget build(BuildContext context) {
    final inneCele = (odjazdy.map((o) => o.cel).toSet()..remove(kierunek.cel)).toList()..sort();
    final szary = Kolory.drugorzedny(context);
    final granica = chwila.subtract(const Duration(seconds: 30));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final g in wedlugGodzin(odjazdy))
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            decoration: BoxDecoration(
              color: g.godzina % 24 == biezacaGodzina ? kolor.withValues(alpha: 0.08) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text('${g.godzina % 24}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final o in g.odjazdy)
                        Builder(builder: (context) {
                          final minal = o.czas.isBefore(granica);
                          final jestNastepny = o.id == nastepny?.id;
                          final idx = inneCele.indexOf(o.cel);
                          return Opacity(
                            opacity: minal ? 0.5 : 1,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(
                                color: jestNastepny ? kolor : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: MinutaOdjazdu(
                                odjazd: o,
                                litera: idx >= 0 ? _litera(idx) : null,
                                kolor: jestNastepny ? Colors.white : (minal ? szary : Kolory.glowny(context)),
                                pogrubiona: jestNastepny,
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        for (var i = 0; i < inneCele.length; i++)
          Text('${_litera(i)} – kurs do: ${inneCele[i]}', style: TextStyle(fontSize: 12, color: szary)),
      ],
    );
  }
}

class MinutaOdjazdu extends StatelessWidget {
  const MinutaOdjazdu({super.key, required this.odjazd, this.litera, this.kolor, this.pogrubiona = false});

  final Odjazd odjazd;
  final String? litera;
  final Color? kolor;
  final bool pogrubiona;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(odjazd.minuta.toString().padLeft(2, '0'),
            style: TextStyle(
              fontSize: 15,
              color: kolor,
              fontWeight: pogrubiona ? FontWeight.bold : FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
        if (litera != null)
          Text(litera!, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: kolor)),
      ],
    );
  }
}

// MARK: - Pełna tabliczka przystankowa

/// Tabliczka jak na słupku: kolumny „Dni robocze / Soboty / Niedziele i święta”.
/// Każdą kolumnę liczymy z najbliższego takiego dnia od wybranej daty.
class TabliczkaView extends StatelessWidget {
  const TabliczkaView({
    super.key,
    required this.linia,
    required this.rozklad,
    required this.kierunek,
    required this.przystanek,
    required this.od,
  });

  final LiniaZTP linia;
  final RozkladZTP rozklad;
  final KierunekLinii kierunek;
  final PrzystanekZTP przystanek;
  final DateTime od;

  List<({String tytul, DateTime dzien, List<Odjazd> odjazdy})> get _kolumny {
    final start = RozkladZTP.poczatekDnia(od);
    DateTime najblizszy(bool Function(int dzienTygodnia) pasuje) {
      for (var i = 0; i < 14; i++) {
        final d = RozkladZTP.dodajDni(start, i);
        if (pasuje(d.weekday)) return d;
      }
      return start;
    }

    final dni = [
      ('Dni robocze', najblizszy((d) => d >= DateTime.monday && d <= DateTime.friday)),
      ('Soboty', najblizszy((d) => d == DateTime.saturday)),
      ('Niedziele i święta', najblizszy((d) => d == DateTime.sunday)),
    ];
    return [
      for (final (tytul, dzien) in dni)
        (tytul: tytul, dzien: dzien, odjazdy: rozklad.odjazdy(kierunek, przystanek, dzien)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final kolumny = _kolumny;
    final kolor = linia.kolor(context);
    final szary = Kolory.drugorzedny(context);
    // wspólne godziny dla wszystkich kolumn (w kolejności rozkładowej)
    final godziny = {for (final k in kolumny) for (final o in k.odjazdy) o.minuty ~/ 60}.toList()..sort();
    final inneCele = ({for (final k in kolumny) for (final o in k.odjazdy) o.cel}..remove(kierunek.cel)).toList()
      ..sort();

    return Scaffold(
      backgroundColor: Kolory.tloKarty(context),
      appBar: AppBar(
        title: const Text('Tabliczka przystankowa', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        automaticallyImplyLeading: false,
        backgroundColor: Kolory.tloKarty(context),
        surfaceTintColor: Colors.transparent,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Gotowe', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // nagłówek jak na tabliczce
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 60, minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: kolor, borderRadius: BorderRadius.circular(12)),
                child: Text(linia.numer,
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${przystanek.nazwa} ${przystanek.numerSlupka}',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('Kierunek: ${kierunek.cel}', style: const TextStyle(fontSize: 15)),
                    Text('Rozkład ZTP, wersja ${rozklad.wersja}', style: TextStyle(fontSize: 12, color: szary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Table(
            columnWidths: const {0: FixedColumnWidth(30)},
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            children: [
              TableRow(children: [
                const SizedBox.shrink(),
                for (final k in kolumny)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                        color: kolor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(k.tytul, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        Text('wg ${dzienIMiesiacSkrot(k.dzien)}', style: TextStyle(fontSize: 11, color: szary)),
                      ],
                    ),
                  ),
              ]),
              for (final g in godziny)
                TableRow(
                  decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: szary.withValues(alpha: 0.3), width: 0.5))),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text('${g % 24}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold, fontFeatures: [FontFeature.tabularFigures()])),
                    ),
                    for (final k in kolumny)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 7),
                        child: Wrap(
                          spacing: 2,
                          runSpacing: 2,
                          children: [
                            for (final o in k.odjazdy.where((o) => o.minuty ~/ 60 == g))
                              SizedBox(
                                width: 26,
                                child: MinutaOdjazdu(
                                  odjazd: o,
                                  litera: inneCele.contains(o.cel) ? _litera(inneCele.indexOf(o.cel)) : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
          if (godziny.isEmpty)
            Text('Brak odjazdów z tego przystanku w tym kierunku.', style: TextStyle(fontSize: 17, color: szary)),
          const SizedBox(height: 16),
          for (var i = 0; i < inneCele.length; i++)
            Text('${_litera(i)} – kurs do: ${inneCele[i]}', style: TextStyle(fontSize: 12, color: szary)),
          const SizedBox(height: 8),
          Text(
            'Kolumny liczone z najbliższego dnia danego typu od wybranej daty. Święta w tygodniu mogą mieć '
            'rozkład niedzielny – sprawdź wybierając konkretną datę.',
            style: TextStyle(fontSize: 11, color: szary),
          ),
        ],
      ),
    );
  }
}

// MARK: - Mapa trasy

/// Trasa kierunku na mapie: linia w kolorze linii, kropki przystanków,
/// wybrany przystanek powiększony i delikatnie pulsujący.
class MapaTrasy extends StatefulWidget {
  const MapaTrasy({
    super.key,
    required this.kierunek,
    required this.kolor,
    required this.wybrany,
    required this.wybierz,
  });

  final KierunekLinii kierunek;
  final Color kolor;
  final PrzystanekZTP? wybrany;
  final void Function(PrzystanekZTP) wybierz;

  @override
  State<MapaTrasy> createState() => _MapaTrasyState();
}

class _MapaTrasyState extends State<MapaTrasy> {
  final _kamera = MapController();
  bool _gotowa = false;

  LatLng _punkt(Wspolrzedna w) => LatLng(w.szerokosc, w.dlugosc);

  @override
  void didUpdateWidget(covariant MapaTrasy stary) {
    super.didUpdateWidget(stary);
    if (stary.kierunek.id != widget.kierunek.id || stary.wybrany?.id != widget.wybrany?.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ustawKamere());
    }
  }

  @override
  void dispose() {
    _kamera.dispose();
    super.dispose();
  }

  /// Bez wybranego przystanku – cała trasa; z wybranym – zbliżenie na niego.
  void _ustawKamere() {
    if (!_gotowa || !mounted) return;
    try {
      final wybrany = widget.wybrany;
      if (wybrany != null) {
        _kamera.move(_punkt(wybrany.polozenie), 15);
        return;
      }
      final k = widget.kierunek;
      final punkty = (k.trasa.isEmpty ? [for (final p in k.przystanki) p.polozenie] : k.trasa).map(_punkt).toList();
      if (punkty.isEmpty) return;
      _kamera.fitCamera(CameraFit.coordinates(coordinates: punkty, padding: const EdgeInsets.all(24)));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kierunek;
    return Stack(
      children: [
        PrzyblizanieGestem(
          kamera: _kamera,
          child: FlutterMap(
            mapController: _kamera,
            options: MapOptions(
              initialCenter: rynekGlowny,
              initialZoom: 13,
              minZoom: minPrzyblizenie,
              maxZoom: maxPrzyblizenie,
              onMapReady: () {
                _gotowa = true;
                _ustawKamere();
              },
            ),
            children: [
              podkladMapy(),
              PolylineLayer(polylines: [
                Polyline(
                  points: k.trasa.map(_punkt).toList(),
                  color: widget.kolor.withValues(alpha: 0.85),
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                ),
              ]),
              MarkerLayer(markers: [
                for (final p in k.przystanki)
                  Marker(
                    point: _punkt(p.polozenie),
                    width: p.id == widget.wybrany?.id ? 44 : 28,
                    height: p.id == widget.wybrany?.id ? 44 : 28,
                    child: GestureDetector(
                      onTap: () => widget.wybierz(p),
                      child: Tooltip(
                        message: p.nazwa, // nazwa jest w karcie pod mapą
                        child: KropkaPrzystanku(kolor: widget.kolor, zaznaczona: p.id == widget.wybrany?.id),
                      ),
                    ),
                  ),
              ]),
              const PodpisMapy(),
            ],
          ),
        ),
      ],
    );
  }
}

class KropkaPrzystanku extends StatefulWidget {
  const KropkaPrzystanku({super.key, required this.kolor, required this.zaznaczona});

  final Color kolor;
  final bool zaznaczona;

  @override
  State<KropkaPrzystanku> createState() => _KropkaPrzystankuState();
}

class _KropkaPrzystankuState extends State<KropkaPrzystanku> with SingleTickerProviderStateMixin {
  late final AnimationController _faza =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void initState() {
    super.initState();
    if (widget.zaznaczona) _faza.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant KropkaPrzystanku stary) {
    super.didUpdateWidget(stary);
    if (widget.zaznaczona && !_faza.isAnimating) {
      _faza.repeat(reverse: true);
    } else if (!widget.zaznaczona && _faza.isAnimating) {
      _faza.stop();
    }
  }

  @override
  void dispose() {
    _faza.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kolor = widget.kolor;
    if (!widget.zaznaczona) {
      return Center(
        child: Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: kolor, width: 2.5),
          ),
        ),
      );
    }
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // delikatna, pulsująca poświata
          AnimatedBuilder(
            animation: _faza,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(_faza.value);
              return Transform.scale(
                scale: 0.8 + 0.35 * t,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: kolor.withValues(alpha: 0.3 - 0.18 * t),
                    shape: BoxShape.circle,
                  ),
                ),
              );
            },
          ),
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: kolor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [BoxShadow(color: kolor.withValues(alpha: 0.5), blurRadius: 4)],
            ),
          ),
        ],
      ),
    );
  }
}
