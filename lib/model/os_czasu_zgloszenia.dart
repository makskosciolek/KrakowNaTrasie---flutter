// Oś czasu zgłoszenia: lista zdarzeń wyprowadzona wyłącznie z danych zgłoszenia
// (dodanie, głosy, komentarze, wygaśnięcie / odrzucenie).

import 'enumy.dart';
import 'zgloszenie.dart';

enum RodzajZdarzenia {
  dodano('Zgłoszono'),
  potwierdzono('Potwierdzono'),
  podwazono('Podważono'),
  komentarz('Komentarz'),
  wygasa('Wygaśnie'), // jeszcze w przyszłości
  wygaslo('Wygasło'),
  odrzucono('Odrzucono');

  const RodzajZdarzenia(this.nazwa);
  final String nazwa;
}

class ZdarzenieZgloszenia {
  const ZdarzenieZgloszenia({
    required this.id,
    required this.data,
    required this.rodzaj,
    required this.opis,
    this.autor,
  });

  final String id;
  final DateTime data;
  final RodzajZdarzenia rodzaj;
  final String opis;
  final String? autor; // login, jeśli znany

  /// Zdarzenie w przyszłości (planowane) – rysowane wyszarzone.
  bool jestPlanowane([DateTime? teraz]) => data.isAfter(teraz ?? DateTime.now());
}

abstract final class OsCzasuZgloszenia {
  /// Zdarzenia zgłoszenia posortowane rosnąco po czasie.
  static List<ZdarzenieZgloszenia> zdarzenia(Zgloszenie z, [DateTime? teraz]) {
    final t = teraz ?? DateTime.now();
    final wynik = <ZdarzenieZgloszenia>[];

    final kto = z.autor?.login ?? (z.jestZZtp ? 'ZTP' : null);
    var opisDodania = 'Zgłoszono: ${z.typ.nazwa.toLowerCase()}, linia ${z.linia}';
    if (kto != null) opisDodania += ' ($kto)';
    if (z.jestZweryfikowane) opisDodania += ' – źródło zweryfikowane';
    wynik.add(ZdarzenieZgloszenia(
        id: 'dodano', data: z.dataDodania, rodzaj: RodzajZdarzenia.dodano, opis: opisDodania, autor: kto));

    final glosy = z.glosy;
    for (var i = 0; i < glosy.length; i++) {
      final g = glosy[i];
      final potw = g.typ == TypGlosu.potwierdzenie;
      wynik.add(ZdarzenieZgloszenia(
        id: 'glos-$i',
        data: g.data,
        rodzaj: potw ? RodzajZdarzenia.potwierdzono : RodzajZdarzenia.podwazono,
        opis: '${g.autor.login} ${potw ? 'potwierdza' : 'podważa'} (waga ×${g.waga})',
        autor: g.autor.login,
      ));
    }

    final komentarze = z.komentarze;
    for (var i = 0; i < komentarze.length; i++) {
      final k = komentarze[i];
      wynik.add(ZdarzenieZgloszenia(
          id: 'kom-$i',
          data: k.data,
          rodzaj: RodzajZdarzenia.komentarz,
          opis: '${k.autor.login}: ${k.tresc}',
          autor: k.autor.login));
    }

    if (z.status == StatusZgloszenia.odrzucone) {
      // brak daty odrzucenia w danych – stawiamy na końcu osi (ostatnie znane zdarzenie)
      final ostatnia = wynik.map((e) => e.data).reduce((a, b) => a.isAfter(b) ? a : b);
      wynik.add(ZdarzenieZgloszenia(
          id: 'odrzucono', data: ostatnia, rodzaj: RodzajZdarzenia.odrzucono, opis: 'Zgłoszenie odrzucone'));
    } else if (z.wygasaO.isAfter(t)) {
      wynik.add(ZdarzenieZgloszenia(
          id: 'wygasa',
          data: z.wygasaO,
          rodzaj: RodzajZdarzenia.wygasa,
          opis: 'Wygaśnie, jeśli nikt go nie potwierdzi'));
    } else {
      wynik.add(ZdarzenieZgloszenia(
          id: 'wygaslo', data: z.wygasaO, rodzaj: RodzajZdarzenia.wygaslo, opis: 'Zgłoszenie wygasło'));
    }

    // stabilnie: po czasie, przy remisie zachowaj kolejność wstawienia
    final indeksy = List.generate(wynik.length, (i) => i);
    indeksy.sort((a, b) {
      final c = wynik[a].data.compareTo(wynik[b].data);
      return c != 0 ? c : a.compareTo(b);
    });
    return [for (final i in indeksy) wynik[i]];
  }
}
