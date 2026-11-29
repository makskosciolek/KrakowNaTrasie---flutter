import 'enumy.dart';
import 'uzytkownicy.dart';

class RejestrUzytkownikow {
  final List<Uzytkownik> _uzytkownicy = [];

  List<Uzytkownik> get uzytkownicy => List.of(_uzytkownicy);

  void dodaj(Uzytkownik uzytkownik) {
    _uzytkownicy.add(uzytkownik);
  }

  /// Wyszukiwanie bez rozróżniania wielkości liter ("Jan" == "jan").
  Uzytkownik? znajdz(String login) {
    for (final u in _uzytkownicy) {
      if (u.login.toLowerCase() == login.toLowerCase()) return u;
    }
    return null;
  }

  // Dozwolone znaki loginu: litery łacińskie, polskie znaki, cyfry 0–9 i _.
  static final Set<String> _polskieLitery = 'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ'.split('').toSet();

  static bool czyCyfra(String znak) => RegExp(r'^[0-9]$').hasMatch(znak);

  static bool _czyDozwolonyWLoginie(String znak) =>
      RegExp(r'^[A-Za-z]$').hasMatch(znak) ||
      _polskieLitery.contains(znak) ||
      czyCyfra(znak) ||
      znak == '_';

  /// Znaki napisu (jak `Character` w Swifcie – dla polskich liter wystarczają runy).
  static List<String> znaki(String tekst) =>
      tekst.runes.map((r) => String.fromCharCode(r)).toList();

  void sprawdzLogin(String login) {
    final dlugosc = znaki(login).length;
    if (dlugosc < 3 || dlugosc > 20) {
      throw const NiepoprawneDane('Login musi mieć od 3 do 20 znaków.');
    }
    if (!znaki(login).every(_czyDozwolonyWLoginie)) {
      throw const NiepoprawneDane('Login może mieć tylko litery, cyfry i _.');
    }
    if (znajdz(login) != null) {
      throw const NiepoprawneDane('Ten login jest już zajęty.');
    }
  }

  void sprawdzHaslo(String haslo) {
    final z = znaki(haslo);
    if (z.length < 8) {
      throw const NiepoprawneDane('Hasło musi mieć co najmniej 8 znaków.');
    }
    if (z.length > 64) {
      throw const NiepoprawneDane('Hasło może mieć maksymalnie 64 znaki.');
    }
    if (RegExp(r'\s').hasMatch(haslo)) {
      throw const NiepoprawneDane('Hasło nie może mieć spacji.');
    }
    if (!z.any(czyCyfra)) {
      throw const NiepoprawneDane('Hasło musi mieć co najmniej jedną cyfrę.');
    }
    if (!RegExp(r'\p{Lu}', unicode: true).hasMatch(haslo)) {
      throw const NiepoprawneDane('Hasło musi mieć co najmniej jedną wielką literę.');
    }
  }

  Zglaszajacy zarejestruj({
    required String login,
    required String haslo,
    required String powtorzoneHaslo,
  }) {
    final l = login.trim();
    sprawdzLogin(l);
    sprawdzHaslo(haslo);
    if (haslo != powtorzoneHaslo) {
      throw const NiepoprawneDane('Hasła nie są takie same.');
    }
    final nowy = Zglaszajacy(login: l, haslo: haslo);
    dodaj(nowy);
    return nowy;
  }

  Uzytkownik zaloguj({required String login, required String haslo}) {
    final uzytkownik = znajdz(login.trim());
    if (uzytkownik == null || !uzytkownik.sprawdzHaslo(haslo)) {
      throw const NiepoprawneDane('Zły login lub hasło.');
    }
    return uzytkownik;
  }
}
