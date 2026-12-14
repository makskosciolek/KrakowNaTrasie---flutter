// Opis aplikacji („O aplikacji”) – przewodnik dla osoby, która widzi aplikację pierwszy raz.
// W przeglądarce na szerokim ekranie wyświetlany obok ramki telefonu,
// na wąskim ekranie jako osobna strona otwierana przyciskiem.
//
// Interaktywny: zakładki (Przewodnik / Funkcje / Role), makieta dolnego paska, na której
// po najechaniu myszką na ikonę widać, do czego służy, oraz karty, które po najechaniu
// się podświetlają, a po kliknięciu rozwijają instrukcję krok po kroku.

import 'package:flutter/material.dart';

import 'feedback_view.dart';
import 'podpowiedzi.dart';

class _Punkt {
  const _Punkt(this.tytul, this.opis, this.ikona, {this.kroki = const [], this.wskazowka, this.ids = const []});
  final String tytul;
  final String opis;
  final IconData ikona;

  /// „Jak to zrobić” – pokazywane po najechaniu / stuknięciu.
  final List<String> kroki;
  final String? wskazowka;

  /// Id elementów telefonu (Podpowiedz), nad którymi kursor podświetla tę kartę.
  final List<String> ids;
}

class _Zakladka {
  const _Zakladka(this.tytul, this.ikona, this.wstep, this.punkty);
  final String tytul;
  final IconData ikona;
  final String wstep;
  final List<_Punkt> punkty;
}

const _akcent = Color(0xFFE0705A); // cegła Mariackiego

const _wstep =
    'Stoisz na przystanku, tramwaju nie ma, nikt nic nie wie. Znasz to? No właśnie.\n\n'
    'Kraków na Trasie to aplikacja, w której ludzie sami zgłaszają, co się dzieje '
    'w komunikacji miejskiej w Krakowie: awarie, wypadki, opóźnienia i objazdy. '
    'Ty widzisz to od razu i wiesz, czy czekać, czy iść na piechotę.';

// MARK: - Dolny pasek (makieta)

class _ElementPaska {
  const _ElementPaska(this.tytul, this.ikona, this.opis, {this.plus = false, this.ids = const []});

  /// Id elementów telefonu (Podpowiedz), które podświetlają tę ikonę makiety.
  final List<String> ids;
  final String tytul;
  final IconData ikona;
  final String opis;
  final bool plus;
}

const _pasek = [
  _ElementPaska('Start', Icons.home, ids: ['pasek_start', 'ekran_start'],
      'Mój dojazd: najbliższy odjazd ulubionej trasy, „Dokąd jedziesz?”, skróty Rozkład / Bilety / Parking, '
          'moje połączenia i utrudnienia w Krakowie. Konto – pod awatarem w prawym górnym rogu.'),
  _ElementPaska('Mapa', Icons.map, ids: ['pasek_mapa', 'mapa'],
      'Mapa Krakowa: utrudnienia (pinezki) i tramwaje oraz autobusy ZTP na żywo. Kliknij pojazd albo przystanek. '
          'Przełącznik „Parkowanie” – strefy płatnego parkowania, cennik i parkomaty.'),
  _ElementPaska('Nowe', Icons.add, ids: ['plus', 'nowe_zgloszenie'],
      'Plusik = NOWE ZGŁOSZENIE. Otwiera formularz: rodzaj utrudnienia, linia, miejsce na mapie i opis. '
          'Dostępny po zalogowaniu (gość go nie widzi).',
      plus: true),
  _ElementPaska('Trasy', Icons.alt_route, ids: ['pasek_trasy'],
      'Trasy: ulubione połączenia „skąd → dokąd” z przesiadkami i ulubione linie z najbliższymi odjazdami.'),
  _ElementPaska('Alerty', Icons.view_list, ids: ['pasek_alerty', 'alerty'],
      'Tablica alertów: lista zgłoszeń z filtrem Aktywne / Wszystkie. Kliknij zgłoszenie, żeby je ocenić.'),
];

// MARK: - Treść zakładek

const _zakladki = [
  _Zakladka(
    'Przewodnik',
    Icons.explore_outlined,
    'Pierwszy raz tutaj? Kliknij kartę, żeby zobaczyć, jak tego użyć. Najedź myszką na przycisk '
        'w telefonie obok – podświetli się jego opis.',
    [
      _Punkt('Ekran startowy', 'Pierwszy ekran z logo i trzema przyciskami.', Icons.login, ids: ['ekran_startowy'],
          kroki: [
            '„Zaloguj się” – login albo e-mail i hasło.',
            '„Załóż konto” – e-mail, login i hasło (dwa razy).',
            '„Przeglądaj bez logowania” – wchodzisz jako Pasażer: rozkład, mapa i alerty bez konta.',
          ],
          wskazowka: 'Konta testowe: kierowca / Kierowca123 albo zglaszajacy / Zglaszajacy123.'),
      _Punkt('Plusik „+” – nowe zgłoszenie',
          'Duży, pomarańczowy przycisk na środku dolnego paska. Tym dodajesz utrudnienie.', Icons.add_circle,
          ids: ['plus', 'nowe_zgloszenie'],
          kroki: [
            'Kliknij „+” na dolnym pasku (albo kafelek „Nowe zgłoszenie” na Starcie, albo „+” w rogu Alertów).',
            'Wybierz rodzaj utrudnienia: Awaria, Wypadek, Opóźnienie albo Objazd.',
            'Wpisz numer linii, np. 52.',
            'Kliknij na mapie miejsce utrudnienia albo „Użyj mojej lokalizacji”.',
            'Opcjonalnie: przystanek / ulica i krótki opis „Co się dzieje?”.',
            'Zatwierdź przyciskiem „Dodaj” w prawym górnym rogu.',
          ],
          wskazowka: 'Plusik działa po zalogowaniu. Gość (Pasażer) może tylko przeglądać.'),
      _Punkt('Start – Mój dojazd', 'Pierwsza zakładka (także dla gościa).', Icons.home_outlined,
          ids: ['pasek_start', 'ekran_start'],
          kroki: [
            '„Dokąd jedziesz?” – wyszukaj połączenie, także z przesiadkami (do 2).',
            'Granatowa karta – najbliższy odjazd pierwszej ulubionej trasy; przy utrudnieniu na trasie podpowiada trasę bez tej linii.',
            'Skróty: Rozkład, Bilety (bilety KMK i parkingowy), Parking (strefy płatnego parkowania).',
            '„Moje połączenia” – pozostałe ulubione trasy i linie; „TERAZ W KRAKOWIE” – liczba utrudnień.',
            'Dzwonek – powiadomienia, awatar – moje konto (gość: „Zaloguj”).',
          ]),
      _Punkt('Trasy – ulubione połączenia', 'Zakładka „Trasy” na dolnym pasku.', Icons.alt_route,
          ids: ['pasek_trasy'],
          kroki: [
            '„+” – dodaj połączenie (skąd → dokąd, opcjonalnie drugi przystanek startowy) albo linię.',
            'Połączenie pokazuje 3 najbliższe podróże; „Wszystkie” – pełna lista z filtrem tramwaje/autobusy.',
            'Kliknij podróż – plan z przystankami, przesiadkami i przejściami pieszymi.',
            'Linia – kolumny kierunków z najbliższymi odjazdami; „Edytuj” zmienia odcinek od–do.',
          ],
          wskazowka: 'Linie z ulubionych tras są obserwowane – nowe utrudnienia na nich pokażą się na dole ekranu.'),
      _Punkt('Rozkład jazdy', 'Oficjalny rozkład ZTP Kraków dla każdej linii i przystanku.', Icons.schedule,
          ids: ['rozklad'],
          kroki: [
            'Wybierz Tramwaje albo Autobusy, potem numer linii.',
            'Wybierz przystanek – na mapie zobaczysz trasę z podświetlonym przystankiem.',
            'Przycisk „Kierunek” zamienia kierunek jazdy.',
            '„Kiedy jedziesz?” – „Teraz” albo dowolna data i godzina.',
            '„Pełna tabliczka przystankowa” – dni robocze, soboty i niedziele.',
          ]),
      _Punkt('Mapa', 'Utrudnienia i pojazdy na żywo na mapie Krakowa.', Icons.map_outlined,
          ids: ['pasek_mapa', 'mapa'],
          kroki: [
            'Na górze wybierz, co widać: Wszystko / Pojazdy / Utrudnienia.',
            'Kliknij pojazd – zobaczysz jego trasę, kierunek i opóźnienie.',
            'Przybliż mapę – pojawią się przystanki; kliknięcie pokazuje najbliższe odjazdy.',
            'Kliknij pinezkę utrudnienia – otworzą się szczegóły zgłoszenia.',
            'Przycisk warstw: tylko tramwaje, tylko autobusy albo „Odśwież”.',
            'Przyciski + / − przybliżają i oddalają (działa też kółko myszy i touchpad).',
          ],
          wskazowka: 'Kolory pojazdów: zwykły = na czas, bursztyn = 3–9 min, czerwień = 10+ min opóźnienia.'),
      _Punkt('Alerty – tablica zgłoszeń', 'Lista wszystkich zgłoszonych utrudnień.', Icons.view_list_outlined,
          ids: ['pasek_alerty', 'alerty'],
          kroki: [
            'Filtr na górze: Aktywne albo Wszystkie (także wygasłe).',
            'Kliknij zgłoszenie, żeby zobaczyć szczegóły i miejsce na mapie.',
            '„+” w prawym górnym rogu dodaje nowe zgłoszenie.',
          ]),
      _Punkt('Szczegóły zgłoszenia i głosowanie', 'Tu oceniasz, czy zgłoszenie jest prawdziwe.',
          Icons.thumbs_up_down_outlined,
          ids: ['glosowanie'],
          kroki: [
            'Otwórz zgłoszenie z Alertów albo z mapy.',
            '„Potwierdzam” – utrudnienie naprawdę jest.',
            '„Podważam” – to nieprawda albo już nieaktualne.',
          ],
          wskazowka: 'Głos kierowcy liczy się ×3, eksperta ×2. Potwierdzone zgłoszenia podnoszą reputację autora.'),
      _Punkt('Konto', 'Awatar w prawym górnym rogu Startu.', Icons.person_outline,
          ids: ['konto'],
          kroki: [
            'Kliknij nagłówek z awatarem – profil: zdjęcie, login, e-mail.',
            'Powiadomienia – obserwowane linie, cisza nocna, przypomnienia o biletach.',
            'Moje zgłoszenia – historia z podziałem na rodzaje; Osiągnięcia z paskiem postępu.',
            'W Osiągnięciach widać pasek postępu i nagrody – wszystkie = status Eksperta.',
            'Na dole: „Wyloguj się”.',
          ]),
    ],
  ),
  _Zakladka(
    'Funkcje',
    Icons.auto_awesome_outlined,
    'Co można robić w aplikacji. Kliknij funkcję, żeby zobaczyć, gdzie ją znaleźć.',
    [
      _Punkt(
          'Dodawać zgłoszenia',
          'Coś się stało? Wybierasz typ (awaria, wypadek, opóźnienie, objazd), '
              'zaznaczasz miejsce na mapie, dopisujesz parę słów i gotowe.',
          Icons.add_circle_outline,
          kroki: ['Plusik „+” na dolnym pasku → formularz → „Dodaj”.']),
      _Punkt('Przeglądać mapę',
          'Wszystkie aktywne utrudnienia widać na mapie Krakowa, więc od razu wiesz, gdzie jest problem.',
          Icons.map_outlined,
          kroki: ['Zakładka „Mapa” → u góry „Utrudnienia” → kliknij pinezkę.']),
      _Punkt(
          'Głosować',
          'Potwierdzasz zgłoszenie („tak, stoi”) albo je podważasz („nieprawda, już jeździ”). '
              'Dzięki temu bzdury szybko odpadają, a prawdziwe zgłoszenia są wyżej.',
          Icons.thumbs_up_down_outlined,
          kroki: ['Alerty → zgłoszenie → „Potwierdzam” albo „Podważam”.']),
      _Punkt('Zbierać reputację',
          'Twoje zgłoszenia są potwierdzane przez innych? Rośnie ci reputacja. Wrzucasz fejki? No to spada.',
          Icons.trending_up,
          kroki: ['Reputację widać w „Konto” → „Aktywność”.']),
      _Punkt(
          'Zdobywać osiągnięcia',
          'Pierwsze zgłoszenie, pięć zgłoszeń, aktywne głosowanie, bycie zaufanym… '
              'Zbierzesz wszystko, to zostajesz Ekspertem.',
          Icons.emoji_events_outlined,
          kroki: ['„Konto” → „Osiągnięcia” – pasek postępu i nagrody.']),
      _Punkt(
          'Rozkład jazdy (dane ZTP Kraków)',
          'Trasa linii na mapie, najbliższe odjazdy („za 5 min”), cały rozkład na dziś, dowolny dzień '
              'i godzina oraz pełna tabliczka przystankowa. Dane: oficjalny GTFS z gtfs.ztp.krakow.pl, '
              'odświeżany raz na dobę.',
          Icons.tram,
          kroki: ['„Start” → pole „Rozkład jazdy” (gość: „Rozkład jazdy” w menu).']),
      _Punkt(
          'Pojazdy na żywo',
          'Wszystkie tramwaje i autobusy ZTP: pozycje co 4 sekundy, a między nimi pojazdy jadą płynnie '
              'wzdłuż trasy. Opóźnienie liczone według przystanków z pozycji GPS. Pojazdy bez GPS też są '
              '(pozycja szacowana z rozkładu). Pojazd na pętli nie dostaje fałszywego opóźnienia.',
          Icons.directions_bus_outlined,
          kroki: [
            '„Mapa” → u góry „Pojazdy”.',
            'Kliknij pojazd: przejechana część trasy jest wyblakła, pozostała w pełnym kolorze.',
          ]),
      _Punkt('Ekran główny',
          'Po zalogowaniu od razu widzisz najważniejsze rzeczy: ile jest teraz utrudnień '
              'i szybkie skróty do najczęściej używanych funkcji.',
          Icons.home_outlined),
    ],
  ),
  _Zakladka(
    'Role',
    Icons.groups_outlined,
    'Kto może z tego korzystać i co może zrobić.',
    [
      _Punkt('Pasażer',
          'Wchodzisz bez konta („Przeglądaj bez logowania”) i masz menu z rozkładem jazdy, '
              'mapą pojazdów na żywo i tablicą alertów.',
          Icons.directions_walk,
          kroki: ['Może: przeglądać rozkład, mapę i alerty.', 'Nie może: dodawać zgłoszeń ani głosować.']),
      _Punkt('Zgłaszający', 'Zakładasz konto i możesz dodawać zgłoszenia, głosować i komentować.', Icons.campaign,
          kroki: ['Głos liczy się ×1.'], wskazowka: 'Konto testowe: zglaszajacy / Zglaszajacy123.'),
      _Punkt(
          'Kierowca',
          'Zweryfikowane konto kierowcy. Oni wiedzą najlepiej, co jest na trasie, '
              'więc ich głos liczy się za trzech.',
          Icons.directions_bus,
          kroki: ['Głos liczy się ×3.'],
          wskazowka: 'Konto testowe: kierowca / Kierowca123.'),
      _Punkt('Ekspert',
          'Jak zdobędziesz wszystkie osiągnięcia, dostajesz ten status, a twój głos liczy się podwójnie.',
          Icons.workspace_premium,
          kroki: ['Głos liczy się ×2.']),
    ],
  ),
];

const _zakonczenie = 'Tyle. Wchodzisz, patrzysz, zgłaszasz, głosujesz.\n'
    'Im więcej osób korzysta, tym lepiej działa. Miłego testowania!';

/// Kolory opisu: jasny tekst na granatowym tle (panel obok telefonu) albo kolory motywu.
class _Paleta {
  _Paleta(BuildContext context, bool jasny)
      : glowny = jasny ? Colors.white : Theme.of(context).colorScheme.onSurface,
        drugi = jasny ? Colors.white70 : Theme.of(context).colorScheme.onSurfaceVariant,
        tloPodswietlenia = jasny ? Colors.white.withValues(alpha: 0.10) : _akcent.withValues(alpha: 0.08),
        tloKarty = jasny ? Colors.white.withValues(alpha: 0.04) : Theme.of(context).colorScheme.surfaceContainerLow;

  final Color glowny;
  final Color drugi;
  final Color tloPodswietlenia;
  final Color tloKarty;
}

/// Treść opisu. [jasnyTekst] = biały tekst na granatowym tle (panel obok telefonu).
class OpisAplikacji extends StatefulWidget {
  const OpisAplikacji({super.key, this.jasnyTekst = false, this.pokazTytul = true});

  final bool jasnyTekst;
  final bool pokazTytul;

  @override
  State<OpisAplikacji> createState() => _OpisAplikacjiState();
}

class _OpisAplikacjiState extends State<OpisAplikacji> {
  int _zakladka = 0;

  @override
  void initState() {
    super.initState();
    Podpowiedzi.aktywna.addListener(_zmianaPodpowiedzi);
  }

  @override
  void dispose() {
    Podpowiedzi.aktywna.removeListener(_zmianaPodpowiedzi);
    super.dispose();
  }

  /// Kursor nad elementem telefonu, który opisuje Przewodnik → pokaż Przewodnik.
  void _zmianaPodpowiedzi() {
    final id = Podpowiedzi.aktywna.value;
    if (id == null || _zakladka == 0 || !mounted) return;
    if (_zakladki[0].punkty.any((p) => p.ids.contains(id))) setState(() => _zakladka = 0);
  }

  @override
  Widget build(BuildContext context) {
    final kolory = _Paleta(context, widget.jasnyTekst);
    final z = _zakladki[_zakladka];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.pokazTytul) ...[
          Text('Kraków na Trasie',
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: kolory.glowny, height: 1.1)),
          const SizedBox(height: 6),
          Container(
              width: 56,
              height: 4,
              decoration: BoxDecoration(color: _akcent, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 20),
        ],
        Text(_wstep, style: TextStyle(fontSize: 16, height: 1.5, color: kolory.drugi)),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _zakladki.length; i++)
              _PrzyciskZakladki(
                zakladka: _zakladki[i],
                wybrana: i == _zakladka,
                kolory: kolory,
                onTap: () => setState(() => _zakladka = i),
              ),
          ],
        ),
        const SizedBox(height: 20),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          switchInCurve: Curves.easeOut,
          transitionBuilder: (dziecko, animacja) => FadeTransition(
            opacity: animacja,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(animacja),
              child: dziecko,
            ),
          ),
          layoutBuilder: (biezace, poprzednie) => Stack(
            alignment: Alignment.topLeft,
            children: [...poprzednie, if (biezace != null) biezace],
          ),
          child: Column(
            key: ValueKey(_zakladka),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.touch_app_outlined, size: 18, color: _akcent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(z.wstep,
                        style: TextStyle(fontSize: 13.5, height: 1.4, color: kolory.drugi, fontStyle: FontStyle.italic)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_zakladka == 0) ...[
                _MakietaPaska(kolory: kolory),
                const SizedBox(height: 18),
              ],
              for (final p in z.punkty) _KartaPunktu(punkt: p, kolory: kolory),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(_zakonczenie,
            style: TextStyle(fontSize: 15, height: 1.5, fontStyle: FontStyle.italic, color: kolory.glowny)),
      ],
    );
  }
}

/// Zakładka u góry opisu – podświetla się po najechaniu.
class _PrzyciskZakladki extends StatefulWidget {
  const _PrzyciskZakladki({required this.zakladka, required this.wybrana, required this.kolory, required this.onTap});

  final _Zakladka zakladka;
  final bool wybrana;
  final _Paleta kolory;
  final VoidCallback onTap;

  @override
  State<_PrzyciskZakladki> createState() => _PrzyciskZakladkiState();
}

class _PrzyciskZakladkiState extends State<_PrzyciskZakladki> {
  bool _najechany = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.wybrana;
    final kolorTekstu = w ? Colors.white : widget.kolory.glowny;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _najechany = true),
      onExit: (_) => setState(() => _najechany = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: w ? _akcent : (_najechany ? widget.kolory.tloPodswietlenia : Colors.transparent),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: w || _najechany ? _akcent : widget.kolory.drugi.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.zakladka.ikona, size: 16, color: kolorTekstu),
              const SizedBox(width: 6),
              Text(widget.zakladka.tytul,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kolorTekstu)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Makieta dolnego paska aplikacji: najedź na ikonę (albo stuknij), żeby zobaczyć, do czego służy.
class _MakietaPaska extends StatefulWidget {
  const _MakietaPaska({required this.kolory});

  final _Paleta kolory;

  @override
  State<_MakietaPaska> createState() => _MakietaPaskaState();
}

class _MakietaPaskaState extends State<_MakietaPaska> {
  int? _wskazany;
  int? _przypiety; // na telefonie (bez myszy) – stuknięcie

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: Podpowiedzi.aktywna,
      builder: (context, id, _) {
        int? zTelefonu;
        for (var i = 0; i < _pasek.length; i++) {
          if (id != null && _pasek[i].ids.contains(id)) zTelefonu = i;
        }
        return _tresc(context, _wskazany ?? _przypiety ?? zTelefonu);
      },
    );
  }

  Widget _tresc(BuildContext context, int? aktywny) {
    final kolory = widget.kolory;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: kolory.tloKarty,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kolory.drugi.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Dolny pasek aplikacji (po zalogowaniu)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kolory.glowny)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < _pasek.length; i++)
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setState(() => _wskazany = i),
                    onExit: (_) => setState(() => _wskazany = null),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _przypiety = _przypiety == i ? null : i),
                      child: _ikonaPaska(_pasek[i], i == aktywny, kolory),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Container(
              key: ValueKey(aktywny),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: aktywny == null ? Colors.transparent : kolory.tloPodswietlenia,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: aktywny == null ? kolory.drugi.withValues(alpha: 0.25) : _akcent),
              ),
              child: aktywny == null
                  ? Text('👆 Najedź myszką na ikonę paska (albo ją stuknij), żeby zobaczyć, do czego służy.',
                      style: TextStyle(fontSize: 13.5, height: 1.4, color: kolory.drugi))
                  : Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: '${_pasek[aktywny].plus ? '„+” ' : '${_pasek[aktywny].tytul} – '}',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: _akcent)),
                        TextSpan(text: _pasek[aktywny].opis),
                      ]),
                      style: TextStyle(fontSize: 13.5, height: 1.4, color: kolory.glowny),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ikonaPaska(_ElementPaska e, bool aktywny, _Paleta kolory) {
    if (e.plus) {
      return Center(
        child: AnimatedScale(
          scale: aktywny ? 1.15 : 1,
          duration: const Duration(milliseconds: 160),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _akcent,
              boxShadow: [
                BoxShadow(
                  color: _akcent.withValues(alpha: aktywny ? 0.6 : 0.3),
                  blurRadius: aktywny ? 14 : 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(Icons.add, size: 28, color: Colors.white),
          ),
        ),
      );
    }
    final kolor = aktywny ? _akcent : kolory.drugi;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: aktywny ? kolory.tloPodswietlenia : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: aktywny ? 1.2 : 1,
            duration: const Duration(milliseconds: 160),
            child: Icon(e.ikona, size: 22, color: kolor),
          ),
          const SizedBox(height: 3),
          Text(e.tytul, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kolor)),
        ],
      ),
    );
  }
}

/// Karta funkcji: po najechaniu podświetla się, po kliknięciu rozwija „Jak to zrobić”.
class _KartaPunktu extends StatefulWidget {
  const _KartaPunktu({required this.punkt, required this.kolory});

  final _Punkt punkt;
  final _Paleta kolory;

  @override
  State<_KartaPunktu> createState() => _KartaPunktuState();
}

class _KartaPunktuState extends State<_KartaPunktu> {
  bool _najechany = false;
  bool _przypiety = false;

  /// Kursor jest nad elementem telefonu, który opisuje ta karta – lekkie podświetlenie.
  bool _zTelefonu = false;

  @override
  void initState() {
    super.initState();
    Podpowiedzi.aktywna.addListener(_zmianaPodpowiedzi);
    _zTelefonu = _pasuje();
  }

  @override
  void dispose() {
    Podpowiedzi.aktywna.removeListener(_zmianaPodpowiedzi);
    super.dispose();
  }

  bool _pasuje() {
    final id = Podpowiedzi.aktywna.value;
    return id != null && widget.punkt.ids.contains(id);
  }

  void _zmianaPodpowiedzi() {
    final teraz = _pasuje();
    if (teraz == _zTelefonu || !mounted) return;
    setState(() => _zTelefonu = teraz);
    if (teraz) {
      // przewiń instrukcję tak, żeby podświetlona karta była widoczna
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_zTelefonu) return;
        Scrollable.ensureVisible(context,
            duration: const Duration(milliseconds: 350), curve: Curves.easeOut, alignment: 0.3);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.punkt;
    final kolory = widget.kolory;
    final rozwijana = p.kroki.isNotEmpty || p.wskazowka != null;
    final podswietlona = _najechany || _przypiety || _zTelefonu;
    final rozwinieta = rozwijana && _przypiety; // rozwija się tylko po kliknięciu

    return MouseRegion(
      cursor: rozwijana ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _najechany = true),
      onExit: (_) => setState(() => _najechany = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: rozwijana ? () => setState(() => _przypiety = !_przypiety) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: podswietlona ? kolory.tloPodswietlenia : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: podswietlona ? _akcent.withValues(alpha: 0.7) : Colors.transparent),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: podswietlona ? _akcent : _akcent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(p.ikona, size: 21, color: podswietlona ? Colors.white : _akcent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(p.tytul,
                              style: TextStyle(fontWeight: FontWeight.w600, color: kolory.glowny, fontSize: 16)),
                        ),
                        if (rozwijana)
                          AnimatedRotation(
                            turns: rozwinieta ? 0.5 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: Icon(Icons.expand_more,
                                size: 20, color: podswietlona ? _akcent : kolory.drugi.withValues(alpha: 0.6)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(p.opis, style: TextStyle(fontSize: 14.5, height: 1.45, color: kolory.drugi)),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      alignment: Alignment.topLeft,
                      child: rozwinieta ? _szczegoly(p, kolory) : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _szczegoly(_Punkt p, _Paleta kolory) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (p.kroki.isNotEmpty) ...[
            Text(p.kroki.length > 1 ? 'JAK TO ZROBIĆ' : 'GDZIE TO JEST',
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _akcent)),
            const SizedBox(height: 6),
            for (var i = 0; i < p.kroki.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      margin: const EdgeInsets.only(top: 1),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: _akcent, width: 1.5),
                      ),
                      child: Text('${i + 1}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _akcent)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(p.kroki[i],
                          style: TextStyle(fontSize: 13.5, height: 1.4, color: kolory.glowny)),
                    ),
                  ],
                ),
              ),
          ],
          if (p.wskazowka != null)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _akcent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline, size: 16, color: _akcent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(p.wskazowka!,
                        style: TextStyle(fontSize: 13, height: 1.4, color: kolory.glowny)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Panel obok telefonu (szeroki ekran w przeglądarce).
class PanelOpisu extends StatelessWidget {
  const PanelOpisu({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: const SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(32, 32, 32, 32),
            child: OpisAplikacji(jasnyTekst: true),
          ),
        ),
      ),
    );
  }
}

/// Pełnoekranowa strona „O aplikacji” (wąski ekran / telefon).
class StronaOpisu extends StatelessWidget {
  const StronaOpisu({super.key, required this.zamknij, this.otworzFeedback});

  final VoidCallback zamknij;

  /// Gdy podane – pod opisem przycisk „Feedback”.
  final VoidCallback? otworzFeedback;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('O aplikacji'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: zamknij),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OpisAplikacji(),
              if (otworzFeedback != null) ...[
                const SizedBox(height: 24),
                PrzyciskFeedbacku(onPressed: otworzFeedback!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Mały przycisk „i” w rogu ekranu – otwiera stronę opisu.
class PrzyciskOpisu extends StatelessWidget {
  const PrzyciskOpisu({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xCC15284F),
      shape: const StadiumBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.info_outline, size: 16, color: Colors.white),
              SizedBox(width: 4),
              Text('O aplikacji', style: TextStyle(color: Colors.white, fontSize: 12.5)),
            ],
          ),
        ),
      ),
    );
  }
}
