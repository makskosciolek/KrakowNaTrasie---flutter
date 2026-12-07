// Opis aplikacji („O aplikacji”) – ta sama treść co README.md.
// W przeglądarce na szerokim ekranie wyświetlany obok ramki telefonu,
// na wąskim ekranie jako osobna strona otwierana przyciskiem.

import 'package:flutter/material.dart';

class _Punkt {
  const _Punkt(this.tytul, this.opis, [this.ikona]);
  final String? tytul;
  final String opis;
  final IconData? ikona;
}

class _Sekcja {
  const _Sekcja(this.tytul, this.wstep, this.punkty);
  final String tytul;
  final String? wstep;
  final List<_Punkt> punkty;
}

const _wstep =
    'Stoisz na przystanku, tramwaju nie ma, nikt nic nie wie. Znasz to? No właśnie.\n\n'
    'Kraków na Trasie to aplikacja, w której ludzie sami zgłaszają, co się dzieje '
    'w komunikacji miejskiej w Krakowie: awarie, wypadki, opóźnienia i objazdy. '
    'Ty widzisz to od razu i wiesz, czy czekać, czy iść na piechotę.';

const _sekcje = [
  _Sekcja('Kto może z tego korzystać?', null, [
    _Punkt('Pasażer',
        'Wchodzisz bez konta („Przeglądaj bez logowania”) i masz menu z rozkładem jazdy, '
            'mapą pojazdów na żywo i tablicą alertów.',
        Icons.directions_walk),
    _Punkt('Zgłaszający',
        'Zakładasz konto i możesz dodawać zgłoszenia, głosować i komentować.', Icons.campaign),
    _Punkt('Kierowca',
        'Zweryfikowane konto kierowcy. Oni wiedzą najlepiej, co jest na trasie, '
            'więc ich głos liczy się za trzech.',
        Icons.directions_bus),
    _Punkt('Ekspert',
        'Jak zdobędziesz wszystkie osiągnięcia, dostajesz ten status, '
            'a twój głos liczy się podwójnie.',
        Icons.workspace_premium),
  ]),
  _Sekcja('Co można robić?', null, [
    _Punkt('Dodawać zgłoszenia',
        'Coś się stało? Wybierasz typ (awaria, wypadek, opóźnienie, objazd), '
            'zaznaczasz miejsce na mapie, dopisujesz parę słów i gotowe.',
        Icons.add_circle_outline),
    _Punkt('Przeglądać mapę',
        'Wszystkie aktywne utrudnienia widać na mapie Krakowa, więc od razu wiesz, gdzie jest problem.',
        Icons.map_outlined),
    _Punkt('Głosować',
        'Widzisz czyjeś zgłoszenie i potwierdzasz je („tak, stoi”) albo podważasz '
            '(„nieprawda, już jeździ”). Dzięki temu bzdury szybko odpadają, '
            'a prawdziwe zgłoszenia są wyżej.',
        Icons.thumbs_up_down_outlined),
    _Punkt('Zbierać reputację',
        'Twoje zgłoszenia są potwierdzane przez innych? Rośnie ci reputacja. '
            'Wrzucasz fejki? No to spada.',
        Icons.trending_up),
    _Punkt('Zdobywać osiągnięcia',
        'Pierwsze zgłoszenie, pięć zgłoszeń, aktywne głosowanie, bycie zaufanym… '
            'W „Moim koncie” widzisz pasek postępu i nagrody. '
            'Zbierzesz wszystko, to zostajesz Ekspertem.',
        Icons.emoji_events_outlined),
    _Punkt('Dostawać powiadomienia i alerty',
        'Ważne komunikaty i nowe utrudnienia wpadają do powiadomień i na tablicę alertów, '
            'więc nic cię nie ominie.',
        Icons.notifications_none),
    _Punkt('Rozkład jazdy (dane ZTP Kraków)',
        'Pole „Rozkład jazdy” na ekranie Start: wybierasz tramwaj albo autobus, numer linii i przystanek. '
            'Widzisz trasę na mapie (wybrany przystanek jest podświetlony), możesz zmienić kierunek '
            'jednym przyciskiem, a pod spodem masz najbliższe odjazdy („za 5 min”) i cały rozkład na dziś. '
            'Możesz też wybrać dowolny dzień i godzinę albo otworzyć pełną tabliczkę przystankową '
            '(dni robocze, soboty, niedziele). Dane to oficjalny rozkład GTFS z gtfs.ztp.krakow.pl, '
            'odświeżany raz na dobę.',
        Icons.tram),
    _Punkt('Pojazdy na żywo',
        'Na mapie widać wszystkie tramwaje i autobusy ZTP: pozycje co 4 sekundy, a między nimi pojazdy '
            'jadą płynnie wzdłuż trasy. Opóźnienie liczone według przystanków, z pozycji GPS. Z daleka to kropki, '
            'po przybliżeniu numer linii. Opóźnione mają inny kolor i ikonę zegara (bursztyn 3–9 min, '
            'czerwień 10+ min) oraz „+X”. Pojazdy bez GPS też są – pozycja liczona z rozkładu i opóźnienia '
            '(przerywana ramka). Pozycje są przyciągane do trasy, więc pojazdy nie uciekają na boki. '
            'Stuknij pojazd, żeby zobaczyć jego trasę i opóźnienie – odcinek już przejechany jest wyblakły '
            'w białe paski, pozostały w pełnym kolorze. Na górze mapy wybierasz: Wszystko / Pojazdy / '
            'Utrudnienia. Po przybliżeniu widać przystanki – stuknięcie pokazuje najbliższe odjazdy wszystkich '
            'linii. Jak zgodzisz się na lokalizację, mapa sama przybliża się na Twoją okolicę.',
        Icons.directions_bus_outlined),
    _Punkt('Ekran główny',
        'Po zalogowaniu od razu widzisz najważniejsze rzeczy: ile jest teraz utrudnień '
            'i szybkie skróty do najczęściej używanych funkcji.',
        Icons.home_outlined),
  ]),
];

const _zakonczenie = 'Tyle. Wchodzisz, patrzysz, zgłaszasz, głosujesz.\n'
    'Im więcej osób korzysta, tym lepiej działa. Miłego testowania!';

/// Treść opisu. [jasnyTekst] = biały tekst na granatowym tle (panel obok telefonu).
class OpisAplikacji extends StatelessWidget {
  const OpisAplikacji({super.key, this.jasnyTekst = false, this.pokazTytul = true});

  final bool jasnyTekst;
  final bool pokazTytul;

  @override
  Widget build(BuildContext context) {
    final motyw = Theme.of(context);
    final glowny = jasnyTekst ? Colors.white : motyw.colorScheme.onSurface;
    final drugi = jasnyTekst ? Colors.white70 : motyw.colorScheme.onSurfaceVariant;
    const akcent = Color(0xFFE0705A); // cegła Mariackiego

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pokazTytul) ...[
          Text('Kraków na Trasie',
              style: TextStyle(
                  fontSize: 34, fontWeight: FontWeight.w800, color: glowny, height: 1.1)),
          const SizedBox(height: 6),
          Container(
              width: 56,
              height: 4,
              decoration:
                  BoxDecoration(color: akcent, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 20),
        ],
        Text(_wstep, style: TextStyle(fontSize: 16, height: 1.5, color: drugi)),
        for (final s in _sekcje) ...[
          const SizedBox(height: 28),
          Text(s.tytul,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: glowny)),
          const SizedBox(height: 12),
          for (final p in s.punkty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(p.ikona ?? Icons.circle, size: 22, color: akcent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        if (p.tytul != null)
                          TextSpan(
                              text: '${p.tytul}\n',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, color: glowny, fontSize: 16)),
                        TextSpan(text: p.opis),
                      ]),
                      style: TextStyle(fontSize: 14.5, height: 1.45, color: drugi),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 16),
        Text(_zakonczenie,
            style: TextStyle(
                fontSize: 15, height: 1.5, fontStyle: FontStyle.italic, color: glowny)),
      ],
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
  const StronaOpisu({super.key, required this.zamknij});

  final VoidCallback zamknij;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('O aplikacji'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: zamknij),
      ),
      body: const SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: OpisAplikacji(),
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
