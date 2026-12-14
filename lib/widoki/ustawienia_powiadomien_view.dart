// Ustawienia powiadomień: utrudnienia na obserwowanych liniach (źródła, „tylko zweryfikowane”, cisza nocna)
// oraz przypomnienia o biletach KMK i bilecie parkingowym.
// Powiadomienia pokazują się w aplikacji (baner u dołu), dopóki jest otwarta – na Windowsie i w przeglądarce
// nie ma powiadomień iOS w tle.

import 'package:flutter/material.dart';

import '../baza/pamiec.dart';
import '../baza/powiadomienia_utrudnien.dart';
import '../model/enumy.dart';
import '../model/ulubione.dart';
import 'bilety.dart';
import 'kolory.dart';
import 'trasy_wspolne.dart';
import 'ulubione_view.dart' show DodajLinieView;
import 'wspolne.dart';

class UstawieniaPowiadomienView extends StatefulWidget {
  const UstawieniaPowiadomienView({super.key});

  @override
  State<UstawieniaPowiadomienView> createState() => _UstawieniaPowiadomienViewState();
}

class _UstawieniaPowiadomienViewState extends State<UstawieniaPowiadomienView> {
  final _ulubione = Ulubione.wspolne;
  bool _wyslano = false;

  @override
  void initState() {
    super.initState();
    _ulubione.addListener(_zmiana);
  }

  @override
  void dispose() {
    _ulubione.removeListener(_zmiana);
    super.dispose();
  }

  void _zmiana() {
    if (mounted) setState(() {});
  }

  List<String> get _linie {
    final l = {..._ulubione.automatyczne, ..._ulubione.obserwowane}.toList();
    l.sort((a, b) {
      final x = int.tryParse(a) ?? 1 << 30, y = int.tryParse(b) ?? 1 << 30;
      return x != y ? x.compareTo(y) : a.compareTo(b);
    });
    return l;
  }

  String get _podsumowanieLinii {
    final aktywne = _linie.where(_ulubione.linieDoPowiadomien.contains).toList();
    if (aktywne.isEmpty) return 'Brak';
    final skrot = aktywne.take(3).join(', ');
    return aktywne.length > 3 ? '$skrot +${aktywne.length - 3}' : skrot;
  }

  void _zmien(void Function(UstawieniaPowiadomien u) zmiana) {
    final u = _ulubione.powiadomienia.kopia();
    zmiana(u);
    _ulubione.powiadomienia = u;
  }

  Widget _wybierzGodzine(int wartosc, void Function(int) ustaw) => DropdownButton<int>(
        value: wartosc,
        underline: const SizedBox.shrink(),
        items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00'))],
        onChanged: (h) {
          if (h != null) ustaw(h);
        },
      );

  @override
  Widget build(BuildContext context) {
    final p = _ulubione.powiadomienia;
    final marka = Kolory.marka(context);
    return Scaffold(
      appBar: pasekTytulu(context, tytul: 'Powiadomienia'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        SekcjaListy(naglowek: 'Komunikacja', children: [
          SwitchListTile(
            title: const Text('Utrudnienia na liniach'),
            value: p.wlaczone,
            onChanged: (v) {
              _zmien((u) => u.wlaczone = v);
              if (v) PowiadomieniaUtrudnien.wspolne.sprawdz();
            },
          ),
          if (p.wlaczone) ...[
            ExpansionTile(
              title: const Text('Obserwowane linie'),
              trailing: Text(_podsumowanieLinii, style: TextStyle(color: marka)),
              children: [
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('Dodaj linię'),
                  onTap: () => pokazArkusz(context, (_) => const DodajLinieView(obserwacja: true)),
                ),
                for (final numer in _linie)
                  SwitchListTile(
                    title: Text('Linia $numer'),
                    value: _ulubione.linieDoPowiadomien.contains(numer),
                    onChanged: (v) => _ulubione.obserwuj(numer, v),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('Linie z ulubionych i zapisanych tras dodajemy automatycznie.',
                      style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
                ),
              ],
            ),
            SwitchListTile(
              title: const Text('Tylko zweryfikowane'),
              value: p.tylkoZweryfikowane,
              onChanged: (v) => _zmien((u) => u.tylkoZweryfikowane = v),
            ),
            ExpansionTile(title: const Text('Źródła zgłoszeń'), children: [
              for (final z in ZrodloZgloszenia.values)
                SwitchListTile(
                  title: Text(z.nazwa),
                  value: p.zrodla.contains(z.rawValue),
                  onChanged: (v) => _zmien((u) => v ? u.zrodla.add(z.rawValue) : u.zrodla.remove(z.rawValue)),
                ),
            ]),
            ExpansionTile(
              title: const Text('Cisza nocna'),
              trailing: Text(p.ciszaNocna ? '${p.ciszaOd}:00 – ${p.ciszaDo}:00' : 'Wył.', style: TextStyle(color: marka)),
              children: [
                SwitchListTile(
                    title: const Text('Wycisz na noc'),
                    value: p.ciszaNocna,
                    onChanged: (v) => _zmien((u) => u.ciszaNocna = v)),
                if (p.ciszaNocna) ...[
                  ListTile(
                      title: const Text('Od'), trailing: _wybierzGodzine(p.ciszaOd, (h) => _zmien((u) => u.ciszaOd = h))),
                  ListTile(
                      title: const Text('Do'), trailing: _wybierzGodzine(p.ciszaDo, (h) => _zmien((u) => u.ciszaDo = h))),
                ],
              ],
            ),
          ],
        ]),
        const SizedBox(height: 16),
        SekcjaListy(naglowek: 'Przypomnienia', children: [
          ListTile(
            title: const Text('Bilety komunikacyjne'),
            trailing: Icon(Icons.chevron_right, color: marka),
            onTap: () => przejdz(
                context,
                (c) => Scaffold(
                      appBar: pasekTytulu(c, tytul: 'Bilety komunikacyjne'),
                      body: ListView(padding: const EdgeInsets.all(16), children: const [UstawieniaKMK()]),
                    )),
          ),
          ListTile(
            title: const Text('Bilet parkingowy'),
            trailing: Icon(Icons.chevron_right, color: marka),
            onTap: () => przejdz(context, (_) => const PrzypomnieniaParkingowe()),
          ),
        ]),
        const SizedBox(height: 16),
        SekcjaListy(children: [
          ExpansionTile(
            title: const Text('Kiedy docierają alerty?'),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              Text(
                  'Alerty dotyczą obserwowanych linii. Aplikacja sprawdza zgłoszenia co minutę, dopóki jest otwarta, '
                  'i pokazuje nowe na dole ekranu.',
                  style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context))),
              if (p.wlaczone)
                TextButton(
                  onPressed: () {
                    PowiadomieniaUtrudnien.wspolne.wyslijTestowe();
                    setState(() => _wyslano = true);
                  },
                  child: const Text('Wyślij próbny alert'),
                ),
              if (_wyslano) const Text('Wysłano próbny alert.', style: TextStyle(fontSize: 13)),
            ],
          ),
        ]),
      ]),
    );
  }
}

class PrzypomnieniaParkingowe extends StatefulWidget {
  const PrzypomnieniaParkingowe({super.key});

  @override
  State<PrzypomnieniaParkingowe> createState() => _PrzypomnieniaParkingoweState();
}

class _PrzypomnieniaParkingoweState extends State<PrzypomnieniaParkingowe> {
  @override
  Widget build(BuildContext context) {
    final przed = Pamiec.flaga(BiletParkingowy.kluczPrzed) ?? true;
    final koniec = Pamiec.flaga(BiletParkingowy.kluczKoniec) ?? true;
    final minuty = BiletParkingowy.wyprzedzenie;
    final bilet = BiletParkingowy.zapisany;
    final teraz = DateTime.now();
    return Scaffold(
      appBar: pasekTytulu(context, tytul: 'Bilet parkingowy'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        if (bilet != null && bilet.koniec.isAfter(teraz)) ...[
          Builder(builder: (context) {
            final wczesniej = przed && bilet.ostrzezenie.isAfter(teraz);
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Kolory.markaCiemny, borderRadius: BorderRadius.circular(20)),
              child: DefaultTextStyle(
                style: const TextStyle(color: Colors.white, fontSize: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(wczesniej ? 'Przypomnienie o' : 'Bilet ważny do'),
                  Text(godzinaMinuta(wczesniej ? bilet.ostrzezenie : bilet.koniec),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
                  if (wczesniej) Text('Bilet ważny do ${godzinaMinuta(bilet.koniec)}'),
                ]),
              ),
            );
          }),
          const SizedBox(height: 12),
        ],
        SekcjaListy(children: [
          SwitchListTile(
            title: const Text('Przed końcem ważności'),
            value: przed,
            onChanged: (v) => setState(() => Pamiec.ustawFlage(BiletParkingowy.kluczPrzed, v)),
          ),
          if (przed)
            ListTile(
              title: const Text('Ile wcześniej?'),
              trailing: DropdownButton<int>(
                value: minuty,
                underline: const SizedBox.shrink(),
                items: [
                  for (final m in const [5, 10, 15, 20, 30, 45, 60]) DropdownMenuItem(value: m, child: Text('$m min'))
                ],
                onChanged: (m) => setState(() {
                  Pamiec.ustawLiczbe(BiletParkingowy.kluczMinut, m ?? 30);
                  Pamiec.usun('parking.pokazano.ostrzezenie');
                }),
              ),
            ),
          SwitchListTile(
            title: const Text('Gdy bilet wygaśnie'),
            value: koniec,
            onChanged: (v) => setState(() => Pamiec.ustawFlage(BiletParkingowy.kluczKoniec, v)),
          ),
        ]),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: Kolory.markaCiemny),
            onPressed: () => Navigator.pop(context),
            child: const Text('Gotowe'),
          ),
        ),
      ),
    );
  }
}
