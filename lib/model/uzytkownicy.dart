// Hierarchia użytkowników: Uzytkownik -> Pasazer / Zglaszajacy -> Kierowca.

import 'dart:math';
import 'dart:typed_data';

import 'osiagniecia.dart';
import 'powiadomienie.dart';

/// Klasa abstrakcyjna – metody, które muszą nadpisać podklasy, nie mają ciała.
/// Nie twórz `Uzytkownik(...)` bezpośrednio – używaj podklas.
abstract class Uzytkownik {
  Uzytkownik({required this.login, required String haslo}) : _haslo = haslo;

  /// Identyfikator z bazy (Supabase). `null` dla użytkowników utworzonych lokalnie.
  String? id;

  /// Data założenia konta (z bazy). `null` dla użytkowników utworzonych lokalnie.
  DateTime? utworzono;

  final String login;
  final String _haslo;
  Uint8List? _zdjecieProfilowe;
  final List<Powiadomienie> _powiadomienia = [];

  Uint8List? get zdjecieProfilowe => _zdjecieProfilowe;

  // --- metody abstrakcyjne (polimorfizm) ---
  bool mozeZglaszac();
  bool mozeGlosowac();
  int wagaGlosu();
  String etykietaRoli();

  // --- wspólne ---
  // Założenie: komentować może ten, kto może zgłaszać.
  bool mozeKomentowac() => mozeZglaszac();

  bool get jestZweryfikowany => false;

  /// Ten sam użytkownik: ten sam obiekt albo to samo id z bazy.
  bool toSamo(Uzytkownik inny) {
    if (identical(this, inny)) return true;
    final id = this.id;
    if (id == null) return false;
    return id == inny.id;
  }

  bool sprawdzHaslo(String haslo) => _haslo == haslo;

  void ustawZdjecieProfilowe(Uint8List zdjecie) {
    _zdjecieProfilowe = zdjecie;
  }

  /// Kopia listy – z zewnątrz nie zmienisz listy (jak tablice w Swifcie).
  List<Powiadomienie> get powiadomienia => List.of(_powiadomienia);

  int get liczbaNieprzeczytanych => _powiadomienia.where((p) => !p.przeczytane).length;

  void dodajPowiadomienie(Powiadomienie p) {
    _powiadomienia.add(p);
  }

  void oznaczWszystkieJakoPrzeczytane() {
    for (final p in _powiadomienia) {
      p.oznaczJakoPrzeczytane();
    }
  }

  @override
  String toString() => '$login (${etykietaRoli()})';
}

class Pasazer extends Uzytkownik {
  Pasazer({required super.login, required super.haslo});

  @override
  bool mozeZglaszac() => false;
  @override
  bool mozeGlosowac() => false;
  @override
  int wagaGlosu() => 0;
  @override
  String etykietaRoli() => 'Pasażer';
}

class Zglaszajacy extends Uzytkownik {
  Zglaszajacy({required super.login, required super.haslo});

  int _reputacja = 0;
  int _liczbaZgloszen = 0;
  int _liczbaGlosow = 0;

  int get reputacja => _reputacja;
  int get liczbaZgloszen => _liczbaZgloszen;
  int get liczbaGlosow => _liczbaGlosow;

  void zwiekszReputacje() {
    _reputacja += 1;
  }

  /// Wartość wczytana z bazy (kolumna `reputacja`).
  void ustawReputacje(int wartosc) {
    _reputacja = max(0, wartosc);
  }

  /// Liczby z bazy (zgłoszenia i głosy użytkownika) – potrzebne do osiągnięć.
  void ustawStatystyki({required int zgloszen, required int glosow}) {
    _liczbaZgloszen = max(0, zgloszen);
    _liczbaGlosow = max(0, glosow);
  }

  StatystykiUzytkownika get statystyki => StatystykiUzytkownika(
      liczbaZgloszen: _liczbaZgloszen, liczbaGlosow: _liczbaGlosow, reputacja: _reputacja);

  /// Zdobyte osiągnięcia (liczone na bieżąco ze statystyk).
  List<Osiagniecie> get osiagniecia =>
      Osiagniecie.wszystkie.where((o) => o.czySpelnione(statystyki)).toList();

  @override
  bool mozeZglaszac() => true;
  @override
  bool mozeGlosowac() => true;

  /// Komplet osiągnięć = status „Ekspert”.
  bool get jestEkspertem => Osiagniecie.wszystkie.every((o) => o.czySpelnione(statystyki));

  /// Ekspert: głos ×2 – więcej niż zwykły Zgłaszający (×1), mniej niż Kierowca (×3).
  /// To samo liczy trigger w bazie (sql/06).
  @override
  int wagaGlosu() => jestEkspertem ? 2 : 1;
  @override
  String etykietaRoli() => jestEkspertem ? 'Ekspert' : 'Zgłaszający';

  /// Nagroda „Zaufany”: znaczek „zweryfikowany” od 10 pkt reputacji.
  @override
  bool get jestZweryfikowany => Zaufany().czySpelnione(statystyki);
}

class Kierowca extends Zglaszajacy {
  Kierowca({required super.login, required super.haslo});

  @override
  int wagaGlosu() => 3;
  @override
  String etykietaRoli() => 'Kierowca';
  @override
  bool get jestZweryfikowany => true;
}
