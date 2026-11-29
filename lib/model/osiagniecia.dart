// Osiągnięcia liczone na bieżąco ze statystyk użytkownika.

import 'dart:math';

class StatystykiUzytkownika {
  const StatystykiUzytkownika({
    this.liczbaZgloszen = 0,
    this.liczbaGlosow = 0,
    this.reputacja = 0,
  });

  final int liczbaZgloszen;
  final int liczbaGlosow;
  final int reputacja;
}

/// Klasa abstrakcyjna – podklasy muszą nadpisać czySpelnione(...).
abstract class Osiagniecie {
  Osiagniecie({required this.nazwa, required this.opis, required this.nagroda});

  final String nazwa;
  final String opis;

  /// Co daje zdobycie osiągnięcia (pokazywane w Koncie).
  final String nagroda;

  bool czySpelnione(StatystykiUzytkownika statystyki);

  /// Ile już jest / ile trzeba – do paska postępu na ekranie konta.
  ({int aktualnie, int cel}) postep(StatystykiUzytkownika statystyki);

  /// Nagroda za zdobycie WSZYSTKICH osiągnięć: status „Ekspert”.
  static const nagrodaZaKomplet = 'Status „Ekspert” i głos ×2 (Kierowca nadal ×3)';

  /// Wszystkie osiągnięcia w aplikacji.
  static List<Osiagniecie> get wszystkie =>
      [PierwszeZgloszenie(), PiecZgloszen(), Zaufany(), AktywnyGlosujacy()];
}

final class PierwszeZgloszenie extends Osiagniecie {
  PierwszeZgloszenie()
      : super(
            nazwa: 'Pierwsze zgłoszenie',
            opis: 'Dodaj swoje pierwsze zgłoszenie',
            nagroda: 'Odznaka przy Twoim loginie');

  @override
  bool czySpelnione(StatystykiUzytkownika s) => s.liczbaZgloszen >= 1;

  @override
  ({int aktualnie, int cel}) postep(StatystykiUzytkownika s) =>
      (aktualnie: min(s.liczbaZgloszen, 1), cel: 1);
}

final class PiecZgloszen extends Osiagniecie {
  PiecZgloszen()
      : super(
            nazwa: 'Stały reporter',
            opis: 'Dodaj 5 zgłoszeń',
            nagroda: 'Odznaka „Stały reporter” przy Twoim loginie');

  @override
  bool czySpelnione(StatystykiUzytkownika s) => s.liczbaZgloszen >= 5;

  @override
  ({int aktualnie, int cel}) postep(StatystykiUzytkownika s) =>
      (aktualnie: min(s.liczbaZgloszen, 5), cel: 5);
}

final class Zaufany extends Osiagniecie {
  Zaufany()
      : super(
            nazwa: 'Zaufany',
            opis: 'Zdobądź 10 punktów reputacji',
            nagroda: 'Znaczek „zweryfikowany” przy profilu i Twoich zgłoszeniach');

  @override
  bool czySpelnione(StatystykiUzytkownika s) => s.reputacja >= 10;

  @override
  ({int aktualnie, int cel}) postep(StatystykiUzytkownika s) =>
      (aktualnie: min(s.reputacja, 10), cel: 10);
}

final class AktywnyGlosujacy extends Osiagniecie {
  AktywnyGlosujacy()
      : super(
            nazwa: 'Aktywny głosujący',
            opis: 'Oddaj 10 głosów',
            nagroda: 'Odznaka „Aktywny głosujący” przy Twoim loginie');

  @override
  bool czySpelnione(StatystykiUzytkownika s) => s.liczbaGlosow >= 10;

  @override
  ({int aktualnie, int cel}) postep(StatystykiUzytkownika s) =>
      (aktualnie: min(s.liczbaGlosow, 10), cel: 10);
}
