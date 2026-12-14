// Ekran „Start” (projekt „A · Mój dojazd”): odpowiada na pytanie „kiedy i czym jadę, i czy coś mi przeszkodzi?”.
// • nagłówek: data i godzina, powitanie, dzwonek z powiadomieniami i awatar (konto) – gość: „Zaloguj”;
// • „Dokąd jedziesz?” – wyszukiwarka połączeń (bez zapisywania w ulubionych);
// • karta pierwszego ulubionego połączenia: najbliższy odjazd, linie, przesiadki i utrudnienie na trasie
//   z trasą zastępczą (planer liczy podróż bez linii z utrudnieniem);
// • skróty: Rozkład, Bilety, Parking (+ licznik postoju);
// • „Moje połączenia” – pozostałe ulubione połączenia i linie;
// • „Teraz w Krakowie” – liczba aktywnych utrudnień w mieście (→ zakładka Alerty).
// Ten sam ekran widzi zalogowany i gość.

import 'dart:async';

import 'package:flutter/material.dart';

import '../baza/baza.dart';
import '../model/enumy.dart';
import '../model/rozklad_jazdy.dart';
import '../model/ulubione.dart';
import '../model/zgloszenie.dart';
import 'bilety.dart';
import 'kolory.dart';
import 'konto_view.dart';
import 'logowanie_view.dart';
import 'podpowiedzi.dart';
import 'polaczenie_view.dart';
import 'powiadomienia_view.dart';
import 'profil_konta.dart';
import 'rozklad_view.dart';
import 'stan_aplikacji.dart';
import 'strefy_parkowania_view.dart';
import 'szczegoly_zgloszenia_view.dart';
import 'trasy_wspolne.dart';
import 'ulubione_view.dart';
import 'ustawienia_powiadomien_view.dart';
import 'wspolne.dart';

extension TypUtrudnieniaLiczba on TypUtrudnienia {
  /// „3 awarie”, „1 wypadek”, „5 opóźnień”.
  String liczba(int n) {
    final slowo = switch (this) {
      TypUtrudnienia.awaria => odmiana(n, 'awaria', 'awarie', 'awarii'),
      TypUtrudnienia.wypadek => odmiana(n, 'wypadek', 'wypadki', 'wypadków'),
      TypUtrudnienia.opoznienie => odmiana(n, 'opóźnienie', 'opóźnienia', 'opóźnień'),
      TypUtrudnienia.objazd => odmiana(n, 'objazd', 'objazdy', 'objazdów'),
    };
    return '$n $slowo';
  }
}

/// Logowanie otwarte z „Zaloguj” na Starcie (gość). Zamyka się samo po zalogowaniu.
Future<void> pokazLogowanie(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (c) => _ArkuszLogowania(),
  ));
}

class _ArkuszLogowania extends StatefulWidget {
  @override
  State<_ArkuszLogowania> createState() => _ArkuszLogowaniaState();
}

class _ArkuszLogowaniaState extends State<_ArkuszLogowania> {
  @override
  Widget build(BuildContext context) {
    final stan = StanScope.of(context);
    if (stan.zalogowany != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
    }
    return Scaffold(
      appBar: pasekTytulu(context,
          leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anuluj')), leadingWidth: 90),
      body: StosNawigacji(ekran: (_) => const LogowanieView()),
    );
  }
}

class StartView extends StatefulWidget {
  const StartView({super.key, required this.pokazTrasy, required this.pokazAlerty});

  /// Przejście na zakładkę „Trasy” („Wszystkie” przy Moich połączeniach).
  final VoidCallback pokazTrasy;

  /// Przejście na zakładkę „Alerty” (wiersz „Teraz w Krakowie”).
  final VoidCallback pokazAlerty;

  @override
  State<StartView> createState() => _StartViewState();
}

class _StartViewState extends State<StartView> {
  final _dane = WczytaneRozklady.wspolne;
  final _planowane = PlanowanePodroze.wspolne;
  final _ulubione = Ulubione.wspolne;
  List<Zgloszenie> _zgloszenia = [];
  bool _ladowanie = true;
  String? _blad;
  final _klucze = <String, String>{};

  List<Zgloszenie> get _aktywne => _zgloszenia.where((z) => z.jestAktywne).toList();

  @override
  void initState() {
    super.initState();
    _dane.addListener(_zmiana);
    _planowane.addListener(_zmiana);
    _ulubione.addListener(_zmiana);
    _pobierz();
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

  Future<void> _pobierz() async {
    setState(() => _ladowanie = true);
    try {
      final z = await BazaZgloszen.pobierzWszystkie();
      if (mounted) {
        setState(() {
          _zgloszenia = z;
          _blad = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _blad = komunikatBledu(e));
    } finally {
      if (mounted) setState(() => _ladowanie = false);
    }
  }

  /// Uruchamia obliczenie raz na zmianę klucza (czas, rozkład, połączenie, zgłoszenia).
  void _raz(String id, String klucz, Future<void> Function() akcja) {
    if (_klucze[id] == klucz) return;
    _klucze[id] = klucz;
    WidgetsBinding.instance.addPostFrameCallback((_) => akcja());
  }

  /// Trasy pierwszego połączenia, a gdy na najbliższej jest utrudnienie – także trasa bez tych linii.
  Future<void> _odswiezDojazd(UlubionePolaczenie p, DateTime teraz) async {
    final rozklady = _dane.lista;
    if (rozklady.isEmpty) return;
    await _planowane.odswiezPolaczenie(p, rozklady: rozklady, teraz: teraz);
    final podroze = _planowane.podrozePolaczenia(p, teraz: teraz);
    if (podroze == null || podroze.isEmpty) return;
    final pomijane = KartaDojazdu.utrudnienia(podroze.first, _aktywne).linie;
    if (pomijane.isEmpty) return;
    await _planowane.odswiezPolaczenie(p, pomijaneLinie: pomijane, rozklady: rozklady, teraz: teraz);
  }

  static const _dni = ['poniedziałek', 'wtorek', 'środa', 'czwartek', 'piątek', 'sobota', 'niedziela'];
  static const _miesiace = [
    'stycznia', 'lutego', 'marca', 'kwietnia', 'maja', 'czerwca',
    'lipca', 'sierpnia', 'września', 'października', 'listopada', 'grudnia'
  ];

  /// „Czwartek, 11 grudnia · 7:42”.
  static String opisDaty(DateTime d) {
    final t = '${_dni[d.weekday - 1]}, ${d.day} ${_miesiace[d.month - 1]} · ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
    return t[0].toUpperCase() + t.substring(1);
  }

  String _powitanie(StanAplikacji stan, DateTime teraz) {
    final zwrot = teraz.hour >= 5 && teraz.hour < 18 ? 'Dzień dobry' : 'Dobry wieczór';
    final login = stan.zalogowany?.login;
    return login == null ? zwrot : '$zwrot, $login';
  }

  @override
  Widget build(BuildContext context) {
    return Podpowiedz(
      id: 'ekran_start',
      child: Scaffold(
        backgroundColor: Kolory.tloKarty(context),
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () async {
              await _pobierz();
              if (context.mounted) await StanScope.read(context).odswiezPowiadomienia();
            },
            child: OdswiezanieCo(
              builder: (context, teraz) => ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  _naglowek(teraz),
                  const SizedBox(height: 14),
                  PoleSzukaniaPolaczenia(akcja: () => wyszukajPolaczenie(context)),
                  const SizedBox(height: 14),
                  _karta(teraz),
                  const SizedBox(height: 14),
                  SkrotyStartu(teraz: teraz),
                  _mojePolaczenia(teraz),
                  const SizedBox(height: 14),
                  _terazWKrakowie(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // MARK: - Nagłówek

  Widget _naglowek(DateTime teraz) {
    final stan = StanScope.of(context);
    final uzytkownik = stan.zalogowany;
    final marka = Kolory.marka(context);
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(opisDaty(teraz),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Kolory.drugorzedny(context))),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_powitanie(stan, teraz), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          ),
        ]),
      ),
      const SizedBox(width: 4),
      if (uzytkownik != null) ...[
        Tooltip(
          message: 'Powiadomienia (${stan.liczbaNieprzeczytanych} nieprzeczytanych)',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => przejdz(context, (_) => const PowiadomieniaView()),
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: Kolory.tloAplikacji(context), shape: BoxShape.circle),
                child: Icon(Icons.notifications_none, color: marka),
              ),
              if (stan.liczbaNieprzeczytanych > 0)
                Positioned(
                  right: -4,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    decoration: BoxDecoration(
                      color: Kolory.akcent(context),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: Kolory.tloKarty(context), width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Text(stan.liczbaNieprzeczytanych > 9 ? '9+' : '${stan.liczbaNieprzeczytanych}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        Podpowiedz(
          id: 'konto',
          child: Tooltip(
            message: 'Moje konto',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => przejdz(context, (c) => KontoView(uzytkownik: StanScope.read(c).zalogowany ?? uzytkownik)),
              child: AwatarKonta(konto: uzytkownik, rozmiar: 44),
            ),
          ),
        ),
      ] else ...[
        IconButton(
          tooltip: 'Ustawienia powiadomień',
          onPressed: () => przejdz(context, (_) => const UstawieniaPowiadomienView()),
          icon: const Icon(Icons.notification_add_outlined),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: marka, minimumSize: const Size(0, 36), shape: const StadiumBorder()),
          onPressed: () => pokazLogowanie(context),
          child: const Text('Zaloguj', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      ],
    ]);
  }

  // MARK: - Karta „Mój dojazd”

  Widget _karta(DateTime teraz) {
    final trasy = _ulubione.trasyNaTeraz;
    if (trasy.isEmpty) return _kartaDodajTrase();
    final p = trasy.first;
    _raz('karta', '${teraz.millisecondsSinceEpoch}|${_dane.wersja}|${p.poczatki.join('/')}→${p.dokad}|'
        '${_aktywne.map((z) => z.id).join(',')}', () => _odswiezDojazd(p, teraz));
    return KartaDojazdu(
      polaczenie: p,
      teraz: teraz,
      aktywne: _aktywne,
      ladowanieRozkladu: _dane.lista.isEmpty,
      rozkladGotowy: _dane.gotowe,
    );
  }

  Widget _kartaDodajTrase() {
    return Semantics(
      label: 'Dodaj swoją trasę, skąd dokąd',
      button: true,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => pokazArkusz(context, (_) => const DodajPolaczenieView()),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: [Kolory.markaCiemny, Kolory.markaGradient], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [BoxShadow(color: Kolory.markaCiemny.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 6))],
          ),
          child: const Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Dodaj swoją trasę',
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 6),
                Text('Odjazdy i utrudnienia w jednym miejscu', style: TextStyle(color: Colors.white70)),
              ]),
            ),
            Icon(Icons.add_circle, color: Colors.white, size: 32),
          ]),
        ),
      ),
    );
  }

  // MARK: - Moje połączenia

  Widget _mojePolaczenia(DateTime teraz) {
    final polaczenia = _ulubione.trasyNaTeraz.skip(1).toList();
    final linie = _ulubione.linie;
    if (polaczenia.isEmpty && linie.isEmpty) return const SizedBox.shrink();
    final marka = Kolory.marka(context);
    Widget karta(Widget child) => Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 100),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: marka.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(18)),
          child: child,
        );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Moje połączenia', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const Spacer(),
          TextButton(
              onPressed: widget.pokazTrasy,
              child: Text('Wszystkie', style: TextStyle(fontWeight: FontWeight.w600, color: marka))),
        ]),
        for (final p in polaczenia) karta(_kartaPolaczenia(p, teraz)),
        for (final u in linie) karta(_kartaLinii(u, teraz)),
      ]),
    );
  }

  Widget _kartaPolaczenia(UlubionePolaczenie p, DateTime teraz) {
    _raz('p${p.id}', '${teraz.millisecondsSinceEpoch}|${_dane.wersja}|${p.poczatki.join('/')}→${p.dokad}',
        () => _planowane.odswiezPolaczenie(p, rozklady: _dane.lista, teraz: teraz));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: () => przejdz(context, (_) => PolaczenieView(polaczenie: p)),
        child: Row(children: [
          Expanded(child: Text(p.tytul, style: const TextStyle(fontWeight: FontWeight.bold), maxLines: 1)),
          const Icon(Icons.chevron_right, size: 14),
        ]),
      ),
      if (p.nazwa.isNotEmpty && p.drugiStart == null)
        Text('${p.skad} → ${p.dokad}', style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
      const SizedBox(height: 6),
      OdjazdyPoczatkow(p: p, teraz: teraz, kompakt: true),
    ]);
  }

  Widget _kartaLinii(UlubionaLinia u, DateTime teraz) {
    final skady = {for (final p in _ulubione.polaczenia) ...p.poczatki};
    final l = _dane.odjazdyLinii(u.numer, skady, teraz, 1);
    if (l == null) {
      return MalaKartaUlubionych(
        tytul: 'Linia ${u.numer}',
        podtytul: _dane.gotowe ? 'Nie kursuje' : 'Wczytuję rozkład…',
        numer: u.numer,
        tramwaj: u.tramwaj,
        opis: '–',
      );
    }
    final pierwszy = l.odjazdy.isEmpty ? null : l.odjazdy.first;
    final kurs = pierwszy == null ? null : l.rozklad.podrozLinii(pierwszy, l.przystanek);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: () => przejdz(context, (_) => LiniaRozkladView(linia: l.linia, rozklad: l.rozklad)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Linia ${u.numer}  ›', style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(l.przystanek.nazwa, maxLines: 1, style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
        ]),
      ),
      const SizedBox(height: 6),
      InkWell(
        onTap: kurs == null
            ? null
            : () => przejdz(context, (_) => SzczegolyPodrozyView(podroz: kurs, tytul: 'Linia ${u.numer}')),
        child: Row(children: [
          ZnaczekLinii(numer: u.numer, tramwaj: u.tramwaj),
          const SizedBox(width: 8),
          Text(pierwszy == null ? 'Brak odjazdów' : opisZaIle(pierwszy.zaIleMinut(teraz)),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ]),
      ),
    ]);
  }

  // MARK: - Teraz w Krakowie

  Widget _terazWKrakowie() {
    final aktywne = _aktywne;
    final liczby = [
      for (final t in TypUtrudnienia.values) (typ: t, ile: aktywne.where((z) => z.typ == t).length)
    ].where((e) => e.ile > 0).toList()
      ..sort((a, b) => b.ile.compareTo(a.ile));
    return InkWell(
      onTap: widget.pokazAlerty,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Kolory.marka(context).withValues(alpha: 0.16)))),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('TERAZ W KRAKOWIE',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: Kolory.drugorzedny(context))),
              if (_ladowanie && _zgloszenia.isEmpty)
                const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              else if (_blad != null && _zgloszenia.isEmpty)
                Text(_blad!, maxLines: 2, style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context)))
              else
                Text(
                    aktywne.isEmpty
                        ? 'Brak utrudnień'
                        : '${aktywne.length} ${odmiana(aktywne.length, 'utrudnienie', 'utrudnienia', 'utrudnień')}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ]),
          ),
          for (final e in liczby.take(2))
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color: e.typ.kolor(context).withValues(alpha: 0.13), borderRadius: BorderRadius.circular(8)),
              child: Text(e.typ.liczba(e.ile),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: e.typ.kolor(context))),
            ),
          Icon(Icons.chevron_right, color: Kolory.drugorzedny(context)),
        ]),
      ),
    );
  }
}

// MARK: - Karta „Mój dojazd”

/// Granatowa karta pierwszego ulubionego połączenia: najbliższy odjazd, czas podróży, przesiadki, odcinki
/// i – gdy na którejś linii podróży jest aktywne zgłoszenie – utrudnienie z trasą zastępczą.
class KartaDojazdu extends StatelessWidget {
  const KartaDojazdu({
    super.key,
    required this.polaczenie,
    required this.teraz,
    required this.aktywne,
    required this.ladowanieRozkladu,
    required this.rozkladGotowy,
  });

  final UlubionePolaczenie polaczenie;
  final DateTime teraz;
  final List<Zgloszenie> aktywne;
  final bool ladowanieRozkladu;
  final bool rozkladGotowy;

  /// Zgłoszenia na liniach podróży (w kolejności linii, najnowsze najpierw) i numery tych linii.
  static ({List<Zgloszenie> zgloszenia, Set<String> linie}) utrudnienia(PodrozZTP podroz, List<Zgloszenie> aktywne) {
    final numery = podroz.numeryLinii;
    final z = aktywne.where(podroz.dotyczy).toList()
      ..sort((a, b) {
        final x = numery.indexOf(a.linia), y = numery.indexOf(b.linia);
        return x != y ? x.compareTo(y) : b.dataDodania.compareTo(a.dataDodania);
      });
    return (zgloszenia: z, linie: z.map((x) => x.linia).toSet());
  }

  @override
  Widget build(BuildContext context) {
    final planowane = PlanowanePodroze.wspolne;
    final podroze = planowane.podrozePolaczenia(polaczenie, teraz: teraz);
    final najblizsza = podroze == null || podroze.isEmpty ? null : podroze.first;
    final naglowek = _naglowekTrasy();
    final zawartosc = <Widget>[];
    if (najblizsza != null && polaczenie.drugiStart == null) {
      zawartosc.add(InkWell(
        onTap: () => przejdz(context, (_) => SzczegolyPodrozyView(podroz: najblizsza, tytul: polaczenie.tytul)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          naglowek,
          const SizedBox(height: 14),
          _odjazd(najblizsza),
        ]),
      ));
    } else {
      zawartosc.add(InkWell(onTap: () => przejdz(context, (_) => PolaczenieView(polaczenie: polaczenie)), child: naglowek));
      if (polaczenie.drugiStart != null) {
        zawartosc.add(Padding(
            padding: const EdgeInsets.only(top: 12),
            child: OdjazdyPoczatkow(p: polaczenie, teraz: teraz, jasny: true)));
      } else {
        zawartosc.add(SizedBox(
          height: 60,
          child: Row(children: [
            if (podroze == null || !rozkladGotowy)
              const Padding(
                padding: EdgeInsets.only(right: 10),
                child: SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
              ),
            Text(
                podroze == null
                    ? (ladowanieRozkladu ? 'Pobieram rozkład z ZTP…' : 'Wyznaczam trasy…')
                    : 'Brak połączeń w najbliższym czasie',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
          ]),
        ));
      }
    }
    if (najblizsza != null) {
      final u = utrudnienia(najblizsza, aktywne);
      if (u.zgloszenia.isNotEmpty) {
        zawartosc.add(const SizedBox(height: 12));
        zawartosc.add(_ramkaUtrudnienia(
            context, u.zgloszenia.first, u.zgloszenia.length - 1, u.linie, najblizsza.numeryLinii, planowane));
      }
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: [Kolory.markaCiemny, Kolory.markaGradient], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Kolory.markaCiemny.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: zawartosc),
      ),
    );
  }

  Widget _naglowekTrasy() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(polaczenie.nazwa.isEmpty ? 'MÓJ DOJAZD' : polaczenie.nazwa.toUpperCase(),
                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.3)),
          ),
          const Icon(Icons.chevron_right, color: Colors.white70, size: 16),
        ]),
        const SizedBox(height: 5),
        Text(polaczenie.drugiStart == null ? '${polaczenie.skad} → ${polaczenie.dokad}' : '→ ${polaczenie.dokad}',
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
      ]);

  Widget _odjazd(PodrozZTP p) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(height: 1, color: Colors.white24),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Najbliższy odjazd', style: TextStyle(color: Colors.white70)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(opisZaIle(p.zaIleMinut(teraz)),
                  style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(children: [
            const Icon(Icons.schedule, color: Colors.white, size: 16),
            const SizedBox(width: 4),
            Text('${p.minutyCalkowite} min',
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 4),
          Text(opisPrzesiadek(p.liczbaPrzesiadek), style: const TextStyle(color: Colors.white70)),
        ]),
      ]),
      const SizedBox(height: 14),
      _OdcinkiNaKarcie(podroz: p),
    ]);
  }

  Widget _ramkaUtrudnienia(BuildContext context, Zgloszenie z, int inne, Set<String> pomijane, List<String> kolejnosc,
      PlanowanePodroze planowane) {
    final bezLista = <String>[];
    for (final n in kolejnosc) {
      if (pomijane.contains(n) && !bezLista.contains(n)) bezLista.add(n);
    }
    final bez = bezLista.join(' i ');
    final zastepcze = planowane.podrozePolaczenia(polaczenie, pomijaneLinie: pomijane, teraz: teraz);
    final alternatywa = zastepcze == null || zastepcze.isEmpty ? null : zastepcze.first;
    final glowny = Kolory.glowny(context), drugorzedny = Kolory.drugorzedny(context);
    final zalogowany = StanScope.of(context).zalogowany != null;
    String opisPotwierdzen() {
      if (!zalogowany) return z.zrodlo.nazwa;
      final n = z.liczbaPotwierdzen;
      if (n <= 0) return z.jestZZtp ? 'Komunikat ZTP' : 'Niepotwierdzone zgłoszenie';
      return 'Potwierdzone przez $n ${odmiana(n, 'osobę', 'osoby', 'osób')}';
    }

    String opisTrasy(PodrozZTP p) => p.przejazdy.length == 1 ? '${p.opisLinii} bezpośrednio' : p.opisLinii;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: Kolory.tloKarty(context), borderRadius: BorderRadius.circular(14)),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: glowny),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => przejdz(context, (_) => SzczegolyZgloszeniaView(zgloszenie: z)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 22, child: Icon(z.typ.ikona, color: z.typ.kolor(context))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${z.typ.nazwa} na linii ${z.linia}${z.adres.isEmpty ? '' : ' · ${z.adres}'}',
                      maxLines: 2, style: TextStyle(fontWeight: FontWeight.bold, color: glowny)),
                  Text(opisPotwierdzen() + (inne > 0 ? ' · +$inne na trasie' : ''),
                      style: TextStyle(fontSize: 13, color: drugorzedny)),
                ]),
              ),
              Icon(Icons.chevron_right, size: 16, color: drugorzedny),
            ]),
          ),
          const Divider(),
          if (alternatywa != null)
            InkWell(
              onTap: () => przejdz(context, (_) => SzczegolyPodrozyView(podroz: alternatywa, tytul: 'Trasa bez $bez')),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 22, child: Icon(Icons.alt_route, color: Kolory.marka(context))),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      'Trasa bez $bez: ${opisTrasy(alternatywa)}, '
                      '${godzinaMinuta(alternatywa.odjazd)} → ${godzinaMinuta(alternatywa.przyjazd)}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Kolory.marka(context))),
                ),
                Icon(Icons.chevron_right, size: 16, color: drugorzedny),
              ]),
            )
          else
            Row(children: [
              SizedBox(
                width: 22,
                child: zastepcze == null
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(Icons.cancel_outlined, color: drugorzedny),
              ),
              const SizedBox(width: 10),
              Text(zastepcze == null ? 'Szukam trasy bez linii $bez…' : 'Brak trasy bez linii $bez',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: drugorzedny)),
            ]),
        ]),
      ),
    );
  }
}

class _OdcinkiNaKarcie extends StatelessWidget {
  const _OdcinkiNaKarcie({required this.podroz});

  final PodrozZTP podroz;

  static const _tloAutobusu = Color(0xFF5FB3CF);
  static const _napisAutobusu = Color(0xFF0B2A36);

  @override
  Widget build(BuildContext context) {
    final elementy = <Widget>[];
    for (var i = 0; i < podroz.odcinki.length; i++) {
      if (i > 0) elementy.add(const Text('›', style: TextStyle(color: Colors.white60)));
      final o = podroz.odcinki[i];
      switch (o) {
        case OdcinekPrzejazd(:final przejazd):
          elementy.add(Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
                color: przejazd.tramwaj ? Colors.white : _tloAutobusu, borderRadius: BorderRadius.circular(8)),
            child: Text(przejazd.numerLinii,
                style: TextStyle(
                    fontWeight: FontWeight.w900, color: przejazd.tramwaj ? Kolory.markaCiemny : _napisAutobusu)),
          ));
        case OdcinekPrzejscie(:final przejscie):
          elementy.add(Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.directions_walk, color: Colors.white, size: 14),
              const SizedBox(width: 3),
              Text('${przejscie.minuty} min', style: const TextStyle(color: Colors.white, fontSize: 13)),
            ]),
          ));
      }
    }
    return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: elementy);
  }
}

/// Mała karta ulubionej pozycji (gdy rozkład jeszcze się wczytuje albo linia nie kursuje).
class MalaKartaUlubionych extends StatelessWidget {
  const MalaKartaUlubionych(
      {super.key, required this.tytul, required this.podtytul, this.numer, this.tramwaj = false, required this.opis});

  final String tytul;
  final String podtytul;
  final String? numer;
  final bool tramwaj;
  final String opis;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tytul, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.bold)),
      Text(podtytul, maxLines: 1, style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
      const SizedBox(height: 6),
      Row(children: [
        if (numer != null) ...[ZnaczekLinii(numer: numer!, tramwaj: tramwaj), const SizedBox(width: 6)],
        Text(opis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    ]);
  }
}

/// Skróty: Rozkład, Bilety (kropka – bilet wkrótce wygasa), Parking; pod nimi licznik postoju.
class SkrotyStartu extends StatefulWidget {
  const SkrotyStartu({super.key, required this.teraz});

  final DateTime teraz;

  @override
  State<SkrotyStartu> createState() => _SkrotyStartuState();
}

class _SkrotyStartuState extends State<SkrotyStartu> {
  Timer? _zegar;

  @override
  void initState() {
    super.initState();
    _zegar = Timer.periodic(const Duration(seconds: 1), (_) {
      final b = BiletParkingowy.zapisany;
      if (mounted && b != null && b.koniec.isAfter(DateTime.now())) setState(() {});
    });
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  Widget _kafel(String tytul, IconData ikona, VoidCallback akcja, {bool kropka = false}) {
    final marka = Kolory.marka(context);
    return Expanded(
      child: AspectRatio(
        aspectRatio: 1,
        child: Material(
          color: Kolory.tloKarty(context),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18), side: BorderSide(color: marka.withValues(alpha: 0.16))),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: akcja,
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(ikona, color: marka, size: 28),
                  const SizedBox(height: 9),
                  Text(tytul, style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
              ),
              if (kropka)
                Positioned(
                  top: 11,
                  right: 11,
                  child: Tooltip(
                    message: 'Bilet wkrótce wygasa',
                    child: Container(
                        width: 9, height: 9, decoration: const BoxDecoration(color: Colors.orange, shape: BoxShape.circle)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final teraz = DateTime.now();
    final wygasa = BiletKMK.lista
        .any((b) => b.doDaty.isAfter(teraz) && b.doDaty.difference(teraz).inSeconds <= 3 * 86400);
    final postoj = BiletParkingowy.zapisany;
    return Column(children: [
      Row(children: [
        _kafel('Rozkład', Icons.calendar_month, () => przejdz(context, (_) => const RozkladView())),
        const SizedBox(width: 12),
        _kafel('Bilety', Icons.confirmation_number, () async {
          await przejdz(context, (_) => const MojeBiletyView());
          if (mounted) setState(() {});
        }, kropka: wygasa),
        const SizedBox(width: 12),
        _kafel('Parking', Icons.local_parking, () async {
          await przejdz(context, (_) => const StrefyParkowaniaView());
          if (mounted) setState(() {});
        }),
      ]),
      if (postoj != null && !postoj.start.isAfter(teraz) && postoj.koniec.isAfter(teraz)) ...[
        const SizedBox(height: 12),
        InkWell(
          onTap: () => przejdz(context, (_) => const StrefyParkowaniaView()),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Kolory.tloKarty(context), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Row(children: [
                const Icon(Icons.local_parking, size: 18),
                const SizedBox(width: 6),
                const Text('Postój', style: TextStyle(fontWeight: FontWeight.bold)),
                const Spacer(),
                Text(postoj.licznik(teraz), style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 8),
              () {
                final sekundy = postoj.koniec.difference(teraz).inSeconds;
                return LinearProgressIndicator(
                  value: (sekundy / (postoj.minuty * 60)).clamp(0.0, 1.0),
                  color: sekundy < 600
                      ? Colors.red
                      : sekundy < 1800
                          ? Colors.orange
                          : Colors.green,
                );
              }(),
            ]),
          ),
        ),
      ],
    ]);
  }
}
