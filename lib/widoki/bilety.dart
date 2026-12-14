// Bilety: okresowe KMK („Moje bilety”) i bilet parkingowy (licznik postoju).
//
// W wersji Swift dane z biletu odczytuje rozpoznawanie tekstu ze zdjęcia (Vision, tylko iPhone).
// Tu ten sam odczyt działa na tekście wklejonym z biletu (np. skopiowanym z mKKM albo z potwierdzenia
// zakupu) – reguły rozpoznawania dat, strefy i ceny są te same. Przypomnienia o końcu ważności pokazują
// się jako baner w aplikacji (Windows i przeglądarka nie mają zaplanowanych powiadomień iOS).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../baza/pamiec.dart';
import 'kolory.dart';
import 'strefy_parkowania_view.dart';
import 'trasy_wspolne.dart';
import 'ustawienia_powiadomien_view.dart';
import 'wspolne.dart';

String _dataGodzina(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} ${godzinaMinuta(d)}';

List<List<String>> _grupy(String wzor, String tekst, {bool bezWielkosci = false, bool wielolinijkowy = false}) => [
      for (final m in RegExp(wzor, caseSensitive: !bezWielkosci, multiLine: wielolinijkowy).allMatches(tekst))
        [for (var i = 0; i <= m.groupCount; i++) m.group(i) ?? '']
    ];

String _bezOgonkow(String s) {
  const z = 'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ', na = 'acelnoszzACELNOSZZ';
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = z.indexOf(c);
    b.write(i >= 0 ? na[i] : c);
  }
  return b.toString();
}

// MARK: - Bilet okresowy KMK

class BiletKMK {
  BiletKMK({String? id, this.nazwa = 'Bilet miesięczny', this.strefa = '', this.cena = '', DateTime? od, DateTime? doDaty})
      : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        od = od ?? DateTime.now(),
        doDaty = doDaty ?? _zaMiesiac();

  static DateTime _zaMiesiac() {
    final t = DateTime.now();
    return DateTime(t.year, t.month + 1, t.day, t.hour, t.minute);
  }

  String id;
  String nazwa;
  String strefa;
  String cena;
  DateTime od;
  DateTime doDaty;

  static const klucz = 'kmk.bilety.v1';

  BiletKMK kopia() => BiletKMK(id: id, nazwa: nazwa, strefa: strefa, cena: cena, od: od, doDaty: doDaty);

  Map<String, dynamic> doJson() => {
        'id': id,
        'nazwa': nazwa,
        'strefa': strefa,
        'cena': cena,
        'od': od.millisecondsSinceEpoch,
        'doDaty': doDaty.millisecondsSinceEpoch,
      };

  static BiletKMK zJson(Map<String, dynamic> j) => BiletKMK(
        id: j['id'] as String?,
        nazwa: j['nazwa'] as String? ?? '',
        strefa: j['strefa'] as String? ?? '',
        cena: j['cena'] as String? ?? '',
        od: DateTime.fromMillisecondsSinceEpoch(j['od'] as int),
        doDaty: DateTime.fromMillisecondsSinceEpoch(j['doDaty'] as int),
      );

  static List<BiletKMK> get lista {
    try {
      final t = Pamiec.tekst(klucz);
      if (t == null) return [];
      return [for (final e in jsonDecode(t) as List) zJson(e as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  static void zapiszListe(List<BiletKMK> l) => Pamiec.ustawTekst(klucz, jsonEncode([for (final b in l) b.doJson()]));

  /// Odczyt z tekstu biletu (ekran mKKM / potwierdzenie): daty „Ważny od/do”, nazwa, strefa, cena.
  static BiletKMK? odczytaj(List<String> obrazy) {
    const wzor = r'\b(\d{1,2})\s*[./-]\s*(\d{1,2})\s*[./-]\s*(\d{4})\s*[,;]?\s*(\d{1,2})\s*[:.]\s*(\d{2})\b';
    String naglowekBiletu(String obraz) {
      final m = RegExp(r'Zakupiony|Typ p[łl]atno[śs]ci|Historia stan[óo]w', caseSensitive: false).firstMatch(obraz);
      return m == null ? obraz : obraz.substring(0, m.start);
    }

    final bilety = obrazy.where((obraz) {
      final naglowek = naglowekBiletu(obraz);
      final etykiety = _bezOgonkow(naglowek).toLowerCase();
      return _grupy(r'wa[zźż]n[yv]\s*(?:od|do)|szczego[łl]y biletu|bilet\s+(?:ulg|norm)', etykiety,
                  bezWielkosci: true, wielolinijkowy: true)
              .isNotEmpty &&
          _grupy(wzor, naglowek).length >= 2;
    }).toList();
    if (bilety.isEmpty || bilety.toSet().length != 1) return null;
    final obraz = bilety.first;
    final naglowek = naglowekBiletu(obraz);
    DateTime? data(List<String> g) {
      final d = int.parse(g[1]), m = int.parse(g[2]), r = int.parse(g[3]), h = int.parse(g[4]), mi = int.parse(g[5]);
      final wynik = DateTime(r, m, d, h, mi);
      return wynik.day == d && wynik.month == m && h < 24 && mi < 60 ? wynik : null;
    }

    final okres = {for (final g in _grupy(wzor, naglowek)) data(g)}.whereType<DateTime>().toList()..sort();
    if (okres.length != 2) return null;
    final wynik = BiletKMK(od: okres.first, doDaty: okres.last);
    final nazwy = _grupy(r'^Bilet[ \t]+[^\n]+', naglowek, wielolinijkowy: true);
    wynik.nazwa = nazwy.isNotEmpty ? nazwy.first[0].trim() : 'Bilet okresowy';
    final st = _grupy(r'\bst(?:refa)?\.?\s*([Il1V]+(?:\s*[-–+]\s*[Il1V]+)*)\b', naglowek,
        bezWielkosci: true, wielolinijkowy: true);
    if (st.isNotEmpty) wynik.strefa = st.first[1].toUpperCase().replaceAll('L', 'I').replaceAll('1', 'I');
    for (final tekst in obrazy) {
      if (tekst != obraz && !_grupy(wzor, tekst).any((g) => data(g) == okres.first)) continue;
      final k = _grupy(r'Cena\s*(\d{1,4}(?:[.,]\d{1,2})?)\s*(?:z[łl]|PLN)', tekst, bezWielkosci: true);
      if (k.isNotEmpty) {
        final liczba = double.tryParse(k.first[1].replaceAll(',', '.'));
        if (liczba != null) wynik.cena = liczba.toStringAsFixed(2).replaceAll('.', ',');
      }
    }
    return wynik;
  }

  String opis(DateTime teraz) {
    if (teraz.isBefore(od)) return 'Jeszcze nieważny';
    if (!teraz.isBefore(doDaty.add(const Duration(minutes: 1)))) return 'Bilet wygasł';
    final dni = DateTime.utc(doDaty.year, doDaty.month, doDaty.day)
        .difference(DateTime.utc(teraz.year, teraz.month, teraz.day))
        .inDays;
    return dni == 0
        ? 'Wygasa dziś'
        : dni == 1
            ? 'Wygasa jutro'
            : 'Pozostało $dni dni';
  }

  static const dni = [7, 3, 1, 0];
  static bool przypominaj(int n) => Pamiec.flaga('kmk.dni.$n') ?? (n != 7);
  static int get godzinaPrzypomnienia => Pamiec.liczba('kmk.godzina') ?? 9;

  /// Przypomnienia na dziś (od ustawionej godziny): bilety, które wygasają za 7/3/1/0 dni – każde raz na dzień.
  static List<String> przypomnieniaNaDzis(DateTime teraz) {
    if (teraz.hour < godzinaPrzypomnienia) return const [];
    final wynik = <String>[];
    final dzis = '${teraz.year}-${teraz.month}-${teraz.day}';
    for (final b in lista) {
      if (!b.doDaty.isAfter(teraz)) continue;
      final n = DateTime.utc(b.doDaty.year, b.doDaty.month, b.doDaty.day)
          .difference(DateTime.utc(teraz.year, teraz.month, teraz.day))
          .inDays;
      if (!dni.contains(n) || !przypominaj(n)) continue;
      final kluczDnia = 'kmk.pokazano.${b.id}.$n';
      if (Pamiec.tekst(kluczDnia) == dzis) continue;
      Pamiec.ustawTekst(kluczDnia, dzis);
      final tytul = n == 0
          ? 'Bilet wygasa dziś'
          : n == 1
              ? 'Bilet wygasa jutro'
              : 'Bilet wygasa za $n dni';
      wynik.add('$tytul · ${b.nazwa} · ${_dataGodzina(b.doDaty)}');
    }
    return wynik;
  }
}

// MARK: - Bilet parkingowy

class BiletParkingowy {
  const BiletParkingowy({required this.start, required this.minuty});

  final DateTime start;
  final int minuty;

  DateTime get koniec => start.add(Duration(minutes: minuty));

  static const klucz = 'parking.bilet.dane';
  static const kluczPrzed = 'parking.powiadomienie.przed';
  static const kluczKoniec = 'parking.powiadomienie.koniec';
  static const kluczMinut = 'parking.powiadomienie.minuty';
  static int get wyprzedzenie => Pamiec.liczba(kluczMinut) ?? 30;

  DateTime get ostrzezenie => koniec.subtract(Duration(minutes: wyprzedzenie));

  static BiletParkingowy? get zapisany {
    try {
      final t = Pamiec.tekst(klucz);
      if (t == null) return null;
      final j = jsonDecode(t) as Map<String, dynamic>;
      return BiletParkingowy(start: DateTime.fromMillisecondsSinceEpoch(j['start'] as int), minuty: j['minuty'] as int);
    } catch (_) {
      return null;
    }
  }

  void zapisz() {
    Pamiec.ustawTekst(klucz, jsonEncode({'start': start.millisecondsSinceEpoch, 'minuty': minuty}));
    Pamiec.usun('parking.pokazano.ostrzezenie');
    Pamiec.usun('parking.pokazano.koniec');
  }

  static void usun() => Pamiec.usun(klucz);

  String licznik(DateTime teraz) {
    if (!teraz.isBefore(koniec)) return 'Bilet wygasł';
    final przed = teraz.isBefore(start);
    final s = ((przed ? start : koniec).difference(teraz).inMilliseconds / 1000).ceil();
    String d(int x) => x.toString().padLeft(2, '0');
    return '${przed ? 'Start za ' : 'Pozostało '}${d(s ~/ 3600)}:${d(s ~/ 60 % 60)}:${d(s % 60)}';
  }

  /// Przypomnienia o postoju do pokazania teraz (raz każde): „wygasa za X min” i „wygasł”.
  static List<String> przypomnieniaTeraz(DateTime teraz) {
    final b = zapisany;
    if (b == null) return const [];
    final wynik = <String>[];
    final id = '${b.start.millisecondsSinceEpoch}';
    final opis = 'Koniec ważności: ${_dataGodzina(b.koniec)}';
    if ((Pamiec.flaga(kluczPrzed) ?? true) &&
        !teraz.isBefore(b.ostrzezenie) &&
        teraz.isBefore(b.koniec) &&
        Pamiec.tekst('parking.pokazano.ostrzezenie') != id) {
      Pamiec.ustawTekst('parking.pokazano.ostrzezenie', id);
      wynik.add('Bilet parkingowy wygasa za $wyprzedzenie min · $opis');
    }
    if ((Pamiec.flaga(kluczKoniec) ?? true) &&
        !teraz.isBefore(b.koniec) &&
        teraz.difference(b.koniec).inHours < 2 &&
        Pamiec.tekst('parking.pokazano.koniec') != id) {
      Pamiec.ustawTekst('parking.pokazano.koniec', id);
      wynik.add('Bilet parkingowy wygasł · $opis');
    }
    return wynik;
  }
}

/// Odczyt godzin postoju z tekstu biletu parkingowego (parkomat, aplikacja, SMS).
class OdczytBiletu {
  const OdczytBiletu({required this.start, required this.minuty, this.sektor, this.kwota, required this.zalozonaData});

  final DateTime start;
  final int minuty;
  final String? sektor;
  final String? kwota;
  final bool zalozonaData;

  static OdczytBiletu? rozpoznaj(String tekst, DateTime data) {
    final napis = _bezOgonkow(tekst).toUpperCase();
    const wzorDaty = r'\b(\d{4}|\d{1,2})[./-](\d{1,2})[./-](\d{4}|\d{2})\b';
    DateTime? dzien;
    final czasy = <({DateTime? data, int h, int m, String typ})>[];
    var typ = '';
    for (final w in napis.split('\n')) {
      final dni = <DateTime>[];
      for (final d in _grupy(wzorDaty, w)) {
        final iso = d[1].length == 4;
        final rok = int.parse(d[iso ? 1 : 3]);
        final miesiac = int.parse(d[2]), numer = int.parse(d[iso ? 3 : 1]);
        final r = rok < 100 ? 2000 + rok : rok;
        final dd = DateTime(r, miesiac, numer);
        if (dd.month != miesiac || dd.day != numer) return null;
        dni.add(dd);
      }
      if (dni.isNotEmpty) dzien = dni.last;
      if (RegExp(r'\b(DO|KONIEC|END|UNTIL|WYGASA|EXPIRY)\b').hasMatch(w)) {
        typ = 'do';
      } else if (RegExp(r'\b(OD|START|POCZATEK|ZAKUPU|WYDANIA|FROM)\b').hasMatch(w)) {
        typ = 'od';
      }
      if (w.contains('CZAS POSTOJU') || w.contains('DURATION')) continue;
      final godziny = _grupy(r'(?<!\d)([01]?\d|2[0-3])\s*:\s*([0-5]\d)(?!\d)', w);
      for (var i = 0; i < godziny.length; i++) {
        czasy.add((
          data: dni.length == godziny.length ? dni[i] : dzien,
          h: int.parse(godziny[i][1]),
          m: int.parse(godziny[i][2]),
          typ: godziny.length == 1 ? typ : '',
        ));
      }
      if (godziny.isNotEmpty) typ = '';
    }
    if (czasy.isEmpty) return null;
    var koniecI = czasy.indexWhere((c) => c.typ == 'do');
    if (koniecI < 0) koniecI = czasy.length - 1;
    var poczatekI = czasy.indexWhere((c) => c.typ == 'od');
    if (poczatekI < 0) {
      poczatekI = -1;
      for (var i = 0; i < czasy.length; i++) {
        if (i != koniecI) {
          poczatekI = i;
          break;
        }
      }
    }
    if (czasy.length > 2 && !czasy.any((c) => c.typ == 'do')) return null;
    final b = czasy[koniecI];
    final a = poczatekI >= 0 ? czasy[poczatekI] : null;
    if (a == null && b.typ != 'do') return null;
    final baza = a?.data ?? b.data ?? data;
    final start =
        a != null ? DateTime(baza.year, baza.month, baza.day, a.h, a.m) : DateTime(data.year, data.month, data.day, data.hour, data.minute);
    final bd = b.data ?? baza;
    var doDaty = DateTime(bd.year, bd.month, bd.day, b.h, b.m);
    if (doDaty.isBefore(start) &&
        a != null &&
        start.year == doDaty.year &&
        start.month == doDaty.month &&
        start.day == doDaty.day) {
      doDaty = DateTime(doDaty.year, doDaty.month, doDaty.day + 1, doDaty.hour, doDaty.minute);
    }
    final minuty = doDaty.difference(start).inMinutes;
    if (minuty < 1 || minuty > 2939) return null;
    final s = _grupy(r'\b(?:PODSTREFA|STREFA|SEKTOR)\s*[:\-]?\s*([ABC]\s?\d{0,2})\b', napis);
    final k = _grupy(r'\b(\d{1,3}[.,]\d{2})\s*(?:ZŁ|ZL|PLN)\b', napis);
    return OdczytBiletu(
      start: start,
      minuty: minuty,
      sektor: s.isEmpty ? null : s.first[1],
      kwota: k.isEmpty ? null : k.first[1],
      zalozonaData: a == null || (a.data == null && b.data == null),
    );
  }
}

/// „Wklej tekst biletu” – w miejsce skanu zdjęcia (rozpoznawanie tekstu jest tylko na iPhonie).
class WklejanieBiletu extends StatefulWidget {
  const WklejanieBiletu({super.key, required this.podpowiedz, required this.odczyt, this.problem});

  final String podpowiedz;
  final String? problem;
  final void Function(String tekst) odczyt;

  @override
  State<WklejanieBiletu> createState() => _WklejanieBiletuState();
}

class _WklejanieBiletuState extends State<WklejanieBiletu> {
  final _tekst = TextEditingController();

  @override
  void dispose() {
    _tekst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _tekst,
        minLines: 3,
        maxLines: 6,
        decoration: InputDecoration(
          hintText: widget.podpowiedz,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
        onPressed: () => widget.odczyt(_tekst.text),
        icon: const Icon(Icons.document_scanner_outlined),
        label: const Text('Odczytaj z tekstu'),
      ),
      if (widget.problem != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(widget.problem!, style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context))),
        ),
    ]);
  }
}

/// Pole biletu parkingowego: licznik postoju albo „Dodaj kupiony bilet”; dotknięcie otwiera formularz.
class PanelBiletu extends StatefulWidget {
  const PanelBiletu({super.key});

  @override
  State<PanelBiletu> createState() => _PanelBiletuState();
}

class _PanelBiletuState extends State<PanelBiletu> {
  Timer? _zegar;

  @override
  void initState() {
    super.initState();
    _zegar = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && BiletParkingowy.zapisany != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bilet = BiletParkingowy.zapisany;
    final teraz = DateTime.now();
    final marka = Kolory.marka(context);
    return Material(
      color: marka.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await pokazArkusz(context, (_) => const FormularzBiletuParkingowego());
          if (mounted) setState(() {});
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            Icon(Icons.confirmation_number, color: marka),
            const SizedBox(width: 10),
            Expanded(
              child: bilet == null
                  ? Text('Dodaj kupiony bilet', style: TextStyle(fontWeight: FontWeight.bold, color: marka))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(bilet.licznik(teraz),
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: teraz.isBefore(bilet.ostrzezenie) ? marka : Kolory.akcent(context))),
                      Text('Koniec: ${_dataGodzina(bilet.koniec)}',
                          style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
                    ]),
            ),
            Icon(bilet == null ? Icons.add_circle_outline : Icons.edit, color: marka),
          ]),
        ),
      ),
    );
  }
}

class FormularzBiletuParkingowego extends StatefulWidget {
  const FormularzBiletuParkingowego({super.key});

  @override
  State<FormularzBiletuParkingowego> createState() => _FormularzBiletuParkingowegoState();
}

class _FormularzBiletuParkingowegoState extends State<FormularzBiletuParkingowego> {
  late DateTime _start;
  late int _godziny, _minuty;
  String? _opisSkanu;

  @override
  void initState() {
    super.initState();
    final b = BiletParkingowy.zapisany;
    final obecny = b != null && b.koniec.isAfter(DateTime.now()) ? b : null;
    _start = obecny?.start ?? DateTime.now();
    _godziny = (obecny?.minuty ?? 60) ~/ 60;
    _minuty = (obecny?.minuty ?? 60) % 60;
  }

  BiletParkingowy get _nowy => BiletParkingowy(
      start: DateTime(_start.year, _start.month, _start.day, _start.hour, _start.minute), minuty: _godziny * 60 + _minuty);

  void _skanuj(String tekst) {
    final wynik = OdczytBiletu.rozpoznaj(tekst, _start);
    setState(() {
      if (wynik == null) {
        _opisSkanu = 'Nie udało się odczytać godzin. Spróbuj ponownie lub ustaw je ręcznie.';
        return;
      }
      _start = wynik.start;
      _godziny = wynik.minuty ~/ 60;
      _minuty = wynik.minuty % 60;
      final dodatkowe = [wynik.sektor, if (wynik.kwota != null) '${wynik.kwota} zł'].whereType<String>().join(' · ');
      _opisSkanu = '${dodatkowe.isEmpty ? '' : '$dodatkowe · '}'
          '${wynik.zalozonaData ? 'Brak części danych. Sprawdź datę i początek postoju.' : 'Sprawdź godziny przed zapisaniem.'}';
    });
  }

  Future<void> _wybierzPoczatek() async {
    final d = await showDatePicker(
        context: context,
        initialDate: _start,
        firstDate: DateTime.now().subtract(const Duration(days: 2)),
        lastDate: DateTime.now().add(const Duration(days: 30)));
    if (d == null || !mounted) return;
    final g = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (g == null) return;
    setState(() => _start = DateTime(d.year, d.month, d.day, g.hour, g.minute));
  }

  Future<void> _wybierzKoniec() async {
    final k = _nowy.koniec;
    final d = await showDatePicker(
        context: context, initialDate: k, firstDate: _nowy.start, lastDate: _nowy.start.add(const Duration(minutes: 2939)));
    if (d == null || !mounted) return;
    final g = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(k));
    if (g == null) return;
    final nowyKoniec = DateTime(d.year, d.month, d.day, g.hour, g.minute);
    final czas = nowyKoniec.difference(_nowy.start).inMinutes.clamp(1, 2939);
    setState(() {
      _godziny = czas ~/ 60;
      _minuty = czas % 60;
    });
  }

  @override
  Widget build(BuildContext context) {
    final teraz = DateTime.now();
    final nowy = _nowy;
    final poprawny = nowy.minuty > 0 && nowy.koniec.isAfter(teraz);
    final marka = Kolory.marka(context);
    Widget czas(String tytul, DateTime data, VoidCallback akcja) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: akcja,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(children: [
                Text('$tytul ✎', style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
                Text(godzinaMinuta(data), style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: marka)),
                Text('${data.day}.${data.month.toString().padLeft(2, '0')}',
                    style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
              ]),
            ),
          ),
        );
    return Scaffold(
      appBar: pasekTytulu(context,
          tytul: 'Bilet parkingowy',
          leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anuluj')),
          leadingWidth: 90),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Kolory.tloKarty(context), borderRadius: BorderRadius.circular(22)),
          child: Column(children: [
            WklejanieBiletu(
                podpowiedz: 'Wklej tekst biletu (np. z aplikacji parkingowej albo SMS-a)',
                odczyt: _skanuj,
                problem: _opisSkanu),
            const Divider(height: 24),
            Row(children: [
              czas('Początek', nowy.start, _wybierzPoczatek),
              Icon(Icons.arrow_forward, color: marka.withValues(alpha: 0.55)),
              czas('Koniec', nowy.koniec, _wybierzKoniec),
            ]),
            const Divider(),
            Row(children: [
              Icon(Icons.schedule, color: marka),
              const SizedBox(width: 8),
              const Text('Czas postoju'),
              const Spacer(),
              DropdownButton<int>(
                value: _godziny,
                underline: const SizedBox.shrink(),
                items: [for (var i = 0; i <= 48; i++) DropdownMenuItem(value: i, child: Text('$i godz.'))],
                onChanged: (v) => setState(() => _godziny = v ?? _godziny),
              ),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: _minuty,
                underline: const SizedBox.shrink(),
                items: [for (var i = 0; i <= 59; i++) DropdownMenuItem(value: i, child: Text('$i min'))],
                onChanged: (v) => setState(() => _minuty = v ?? _minuty),
              ),
            ]),
          ]),
        ),
        if (BiletParkingowy.zapisany != null)
          TextButton(
            onPressed: () {
              BiletParkingowy.usun();
              Navigator.pop(context);
            },
            child: Text('Usuń bilet', style: TextStyle(color: Kolory.czerwony(context))),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!poprawny)
              Text('Wybierz późniejszą godzinę zakończenia.',
                  style: TextStyle(fontSize: 13, color: Kolory.akcent(context))),
            const SizedBox(height: 6),
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52), backgroundColor: Kolory.markaCiemny),
              onPressed: poprawny
                  ? () {
                      nowy.zapisz();
                      Navigator.pop(context);
                    }
                  : null,
              child: const Text('Zapisz bilet'),
            ),
          ]),
        ),
      ),
    );
  }
}

// MARK: - Moje bilety

class MojeBiletyView extends StatefulWidget {
  const MojeBiletyView({super.key});

  @override
  State<MojeBiletyView> createState() => _MojeBiletyViewState();
}

class _MojeBiletyViewState extends State<MojeBiletyView> {
  List<BiletKMK> get _bilety => BiletKMK.lista..sort((a, b) => b.doDaty.compareTo(a.doDaty));

  Future<void> _edytuj(BiletKMK b) async {
    final nowy = !_bilety.any((x) => x.id == b.id);
    final wynik = await Navigator.of(context, rootNavigator: true).push<BiletKMK>(
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => EdycjaKMK(bilet: b.kopia(), nowy: nowy)));
    if (wynik == null || !mounted) return;
    final lista = _bilety;
    final i = lista.indexWhere((x) => x.id == wynik.id);
    if (i >= 0) {
      lista[i] = wynik;
    } else if (lista.any((x) => x.od == wynik.od && x.doDaty == wynik.doDaty && x.nazwa == wynik.nazwa)) {
      _komunikat('Ten bilet jest już zapisany. Dotknij karty, żeby go edytować.');
      return;
    } else {
      lista.add(wynik);
    }
    BiletKMK.zapiszListe(lista);
    setState(() {});
  }

  void _komunikat(String tekst) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Moje bilety'),
          content: Text(tekst),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final teraz = DateTime.now();
    final marka = Kolory.marka(context);
    return Scaffold(
      appBar: pasekTytulu(context, tytul: 'Moje bilety'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        SekcjaListy(
          naglowek: 'Komunikacja miejska',
          przezroczysta: true,
          stopka: Text('Do kontroli pokaż bilet w mKKM. Po zmianie ważności zaktualizuj wpis.',
              style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
          children: [
            Material(
              color: marka.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _edytuj(BiletKMK()),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    Icon(Icons.confirmation_number, color: marka),
                    const SizedBox(width: 8),
                    Text('Dodaj bilet', style: TextStyle(fontWeight: FontWeight.bold, color: marka)),
                    const Spacer(),
                    Icon(Icons.add_circle_outline, color: marka),
                  ]),
                ),
              ),
            ),
            for (final b in _bilety)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Dismissible(
                  key: ValueKey(b.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    color: Kolory.czerwony(context),
                    child: const Text('Usuń', style: TextStyle(color: Colors.white)),
                  ),
                  onDismissed: (_) {
                    BiletKMK.zapiszListe(_bilety.where((x) => x.id != b.id).toList());
                    setState(() {});
                  },
                  child: InkWell(
                    onTap: () => _edytuj(b),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                            colors: [Kolory.markaGradient, Kolory.markaCiemny],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: DefaultTextStyle(
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(Icons.tram, color: Colors.white),
                            const SizedBox(width: 6),
                            Expanded(
                                child: Text(b.nazwa, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                          ]),
                          const SizedBox(height: 9),
                          Row(children: [
                            if (b.strefa.isNotEmpty) Text('Strefa ${b.strefa}'),
                            const Spacer(),
                            if (b.cena.isNotEmpty) Text('${b.cena} zł'),
                          ]),
                          const SizedBox(height: 9),
                          Text('Ważny do ${_dataGodzina(b.doDaty)}'),
                          const SizedBox(height: 9),
                          LinearProgressIndicator(
                            value: (teraz.difference(b.od).inSeconds / b.doDaty.difference(b.od).inSeconds).clamp(0.0, 1.0),
                            color: Colors.white,
                            backgroundColor: Colors.white24,
                          ),
                          const SizedBox(height: 6),
                          Text(b.opis(teraz), style: const TextStyle(fontWeight: FontWeight.bold)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            TextButton(
              onPressed: () => otworzLink('https://ekp.mpk.krakow.pl/'),
              child: const Text('Elektroniczne Konto Pasażera'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SekcjaListy(naglowek: 'Parkowanie', children: [
          const Padding(padding: EdgeInsets.all(8), child: PanelBiletu()),
          ListTile(
            title: const Text('Strefy parkowania'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => przejdz(context, (_) => const StrefyParkowaniaView()),
          ),
        ]),
        const SizedBox(height: 16),
        SekcjaListy(children: [
          ListTile(
            title: const Text('Ustawienia powiadomień'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => przejdz(context, (_) => const UstawieniaPowiadomienView()),
          ),
        ]),
      ]),
    );
  }
}

class EdycjaKMK extends StatefulWidget {
  const EdycjaKMK({super.key, required this.bilet, required this.nowy});

  final BiletKMK bilet;
  final bool nowy;

  @override
  State<EdycjaKMK> createState() => _EdycjaKMKState();
}

class _EdycjaKMKState extends State<EdycjaKMK> {
  late BiletKMK _b = widget.bilet;
  late final _nazwa = TextEditingController(text: _b.nazwa);
  late final _strefa = TextEditingController(text: _b.strefa);
  late final _cena = TextEditingController(text: _b.cena);
  bool _odczytano = false;
  String? _problem;

  @override
  void dispose() {
    _nazwa.dispose();
    _strefa.dispose();
    _cena.dispose();
    super.dispose();
  }

  Future<void> _wybierzDate(bool od) async {
    final d0 = od ? _b.od : _b.doDaty;
    final d = await showDatePicker(context: context, initialDate: d0, firstDate: DateTime(2020), lastDate: DateTime(2040));
    if (d == null || !mounted) return;
    final g = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(d0));
    if (g == null) return;
    setState(() {
      final nowa = DateTime(d.year, d.month, d.day, g.hour, g.minute);
      if (od) {
        _b.od = nowa;
      } else {
        _b.doDaty = nowa;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mozna = _b.od.isBefore(_b.doDaty) && _nazwa.text.trim().isNotEmpty;
    return Scaffold(
      appBar: pasekTytulu(context,
          tytul: widget.nowy ? (_odczytano ? 'Sprawdź bilet' : 'Dodaj bilet') : 'Edytuj bilet',
          leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anuluj')),
          leadingWidth: 90,
          akcje: [
            TextButton(
              onPressed: mozna
                  ? () {
                      _b
                        ..nazwa = _nazwa.text.trim()
                        ..strefa = _strefa.text.trim()
                        ..cena = _cena.text.trim();
                      Navigator.pop(context, _b);
                    }
                  : null,
              child: const Text('Zapisz', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.nowy) ...[
          SekcjaListy(
            stopka: !_odczytano && _problem == null
                ? Text('Wklej tekst z datami ważności (np. z mKKM). Możesz dołączyć fragment z ceną.',
                    style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context)))
                : null,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: WklejanieBiletu(
                  podpowiedz: 'Wklej tekst biletu z datami „Ważny od” i „Ważny do”',
                  problem: _problem,
                  odczyt: (tekst) {
                    final wynik = BiletKMK.odczytaj([tekst]);
                    setState(() {
                      if (wynik == null) {
                        _problem = 'Pokaż daty „Ważny od” i „Ważny do” lub wpisz je poniżej.';
                        return;
                      }
                      wynik.id = _b.id;
                      _b = wynik;
                      _nazwa.text = wynik.nazwa;
                      _strefa.text = wynik.strefa;
                      _cena.text = wynik.cena;
                      _odczytano = true;
                      _problem = null;
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        SekcjaListy(naglowek: widget.nowy && !_odczytano ? 'Wpisz ręcznie' : 'Dane biletu', children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
                controller: _nazwa,
                decoration: const InputDecoration(labelText: 'Nazwa', border: InputBorder.none),
                onChanged: (_) => setState(() {})),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
                controller: _strefa, decoration: const InputDecoration(labelText: 'Strefa (np. I)', border: InputBorder.none)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
                controller: _cena,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Cena (zł, opcjonalnie)', border: InputBorder.none)),
          ),
        ]),
        const SizedBox(height: 16),
        SekcjaListy(
          stopka: Text('Porównaj daty z oryginałem przed zapisaniem.',
              style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
          children: [
            ListTile(
                title: const Text('Ważny od'), trailing: Text(_dataGodzina(_b.od)), onTap: () => _wybierzDate(true)),
            ListTile(
                title: const Text('Ważny do'),
                trailing: Text(_dataGodzina(_b.doDaty)),
                onTap: () => _wybierzDate(false)),
          ],
        ),
      ]),
    );
  }
}

/// Ustawienia przypomnień o biletach KMK (sekcja ekranu ustawień powiadomień).
class UstawieniaKMK extends StatefulWidget {
  const UstawieniaKMK({super.key});

  @override
  State<UstawieniaKMK> createState() => _UstawieniaKMKState();
}

class _UstawieniaKMKState extends State<UstawieniaKMK> {
  @override
  Widget build(BuildContext context) {
    return SekcjaListy(naglowek: 'Przypomnij (bilety KMK)', children: [
      for (final n in BiletKMK.dni)
        SwitchListTile(
          title: Text(n == 0
              ? 'W dniu wygaśnięcia'
              : n == 1
                  ? 'Dzień wcześniej'
                  : '$n dni wcześniej'),
          value: BiletKMK.przypominaj(n),
          onChanged: (v) => setState(() => Pamiec.ustawFlage('kmk.dni.$n', v)),
        ),
      ListTile(
        title: const Text('Godzina'),
        trailing: DropdownButton<int>(
          value: BiletKMK.godzinaPrzypomnienia,
          underline: const SizedBox.shrink(),
          items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00'))],
          onChanged: (h) => setState(() => Pamiec.ustawLiczbe('kmk.godzina', h ?? 9)),
        ),
      ),
    ]);
  }
}
