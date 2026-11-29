// Enumy używane w modelu.

enum TypUtrudnienia {
  awaria('Awaria'),
  wypadek('Wypadek'),
  opoznienie('Opóźnienie'),
  objazd('Objazd');

  const TypUtrudnienia(this.rawValue);
  final String rawValue;

  String get nazwa => rawValue;

  /// Odpowiednik `TypUtrudnienia(rawValue:)` – `null`, gdy nie ma takiego typu.
  static TypUtrudnienia? zRawValue(String tekst) {
    for (final t in values) {
      if (t.rawValue == tekst) return t;
    }
    return null;
  }

  @override
  String toString() => name;
}

enum StatusZgloszenia {
  aktywne('Aktywne'),
  wygasle('Wygasłe'),
  odrzucone('Odrzucone');

  const StatusZgloszenia(this.rawValue);
  final String rawValue;

  String get nazwa => rawValue;

  static StatusZgloszenia? zRawValue(String tekst) {
    for (final s in values) {
      if (s.rawValue == tekst) return s;
    }
    return null;
  }

  @override
  String toString() => name;
}

enum ZrodloZgloszenia {
  spolecznosc('Społeczność'),
  ztp('ZTP');

  const ZrodloZgloszenia(this.rawValue);
  final String rawValue;

  String get nazwa => rawValue;

  static ZrodloZgloszenia? zRawValue(String tekst) {
    for (final z in values) {
      if (z.rawValue == tekst) return z;
    }
    return null;
  }

  @override
  String toString() => name;
}

enum TypGlosu {
  potwierdzenie('Potwierdzenie'),
  podwazenie('Podważenie');

  const TypGlosu(this.rawValue);
  final String rawValue;

  String get nazwa => rawValue;

  static TypGlosu? zRawValue(String tekst) {
    for (final t in values) {
      if (t.rawValue == tekst) return t;
    }
    return null;
  }

  @override
  String toString() => name;
}

/// Błędy modelu – odpowiednik ValueError / PermissionError z wersji w Pythonie.
sealed class BladModelu implements Exception {
  const BladModelu(this.komunikat);
  final String komunikat;

  /// Odpowiednik `localizedDescription` ze Swifta.
  String get localizedDescription => komunikat;

  @override
  String toString() => komunikat;
}

/// ValueError
class NiepoprawneDane extends BladModelu {
  const NiepoprawneDane(super.komunikat);
}

/// PermissionError
class BrakUprawnien extends BladModelu {
  const BrakUprawnien(super.komunikat);
}
