import 'package:flutter/widgets.dart';

import '../baza/baza.dart';
import '../model/enumy.dart';
import '../model/powiadomienie.dart';
import '../model/rejestr_uzytkownikow.dart';
import '../model/uzytkownicy.dart';

/// Wspólny stan aplikacji: kto jest zalogowany i jego powiadomienia.
/// Dane pochodzą z bazy Supabase (patrz baza/baza.dart).
class StanAplikacji extends ChangeNotifier {
  /// Lokalny rejestr – używamy go już tylko do walidacji loginu i hasła.
  final rejestr = RejestrUzytkownikow();

  Uzytkownik? _zalogowany;
  List<Powiadomienie> _powiadomienia = [];

  /// true, dopóki przy starcie sprawdzamy zapisaną sesję, a nie mamy profilu z urządzenia –
  /// ekran startowy pokazuje wtedy samo logo zamiast przycisków logowania (żeby nie mignęły).
  bool _sprawdzanieSesji = false;
  bool get sprawdzanieSesji => _sprawdzanieSesji;

  StanAplikacji() {
    // Sesja z poprzedniego uruchomienia → od razu zalogowany (profil z urządzenia), świeży pobierze przywrocSesje().
    final zapamietany = BazaUzytkownikow.zapamietanyProfil();
    _zalogowany = zapamietany;
    _sprawdzanieSesji = zapamietany == null && BazaUzytkownikow.maZapisanaSesje;
  }

  Uzytkownik? get zalogowany => _zalogowany;
  set zalogowany(Uzytkownik? u) {
    _zalogowany = u;
    if (u == null) _gosc = false; // po wylogowaniu wracamy na ekran z logo (a nie do trybu gościa)
    notifyListeners();
  }

  /// Gość wybrał „Przeglądaj bez logowania” – dostaje ten sam układ z zakładkami co zalogowany.
  bool _gosc = false;
  bool get gosc => _gosc;
  set gosc(bool g) {
    _gosc = g;
    notifyListeners();
  }

  bool get mozeGlosowac => _zalogowany?.mozeGlosowac() ?? false;

  List<Powiadomienie> get powiadomienia => _powiadomienia;
  set powiadomienia(List<Powiadomienie> p) {
    _powiadomienia = p;
    notifyListeners();
  }

  /// Kto korzysta z aplikacji: zalogowany użytkownik albo gość.
  /// Gość (bez konta) = Pasażer – może tylko przeglądać (mozeZglaszac() == false).
  Uzytkownik get biezacy => _zalogowany ?? Pasazer(login: 'Gość', haslo: '');

  int get liczbaNieprzeczytanych => _powiadomienia.where((p) => !p.przeczytane).length;

  // MARK: - Konto

  /// Zwraca `false`, jeśli trzeba potwierdzić e-mail przed zalogowaniem.
  Future<bool> zarejestruj({
    required String email,
    required String login,
    required String haslo,
    required String powtorzoneHaslo,
  }) async {
    final e = email.trim();
    final l = login.trim();

    // 1. Walidacja lokalna (te same reguły co wcześniej)
    if (!e.contains('@') || !e.contains('.')) {
      throw const NiepoprawneDane('Podaj poprawny adres e-mail.');
    }
    rejestr.sprawdzLogin(l);
    rejestr.sprawdzHaslo(haslo);
    if (haslo != powtorzoneHaslo) {
      throw const NiepoprawneDane('Hasła nie są takie same.');
    }

    // 2. Czy login wolny – sprawdzamy w bazie
    if (await BazaUzytkownikow.czyLoginZajety(l)) {
      throw const NiepoprawneDane('Ten login jest już zajęty.');
    }

    // 3. Rejestracja w Supabase Auth (trigger w bazie tworzy profil)
    final nowy = await BazaUzytkownikow.zarejestruj(email: e, login: l, haslo: haslo);
    if (nowy == null) return false;
    zalogowany = nowy;
    await odswiezPowiadomienia();
    return true;
  }

  Future<void> zaloguj({required String emailLubLogin, required String haslo}) async {
    final dane = emailLubLogin.trim();
    zalogowany = await BazaUzytkownikow.zaloguj(emailLubLogin: dane, haslo: haslo);
    await odswiezPowiadomienia();
  }

  // MARK: Odzyskiwanie hasła

  /// Krok 1: wysyła kod na e-mail konta. Zwraca adres, na który poszedł kod.
  Future<String> wyslijKodResetu(String emailLubLogin) async {
    final dane = emailLubLogin.trim();
    if (dane.isEmpty) throw const NiepoprawneDane('Podaj e-mail albo login.');
    final email = await BazaUzytkownikow.emailDla(dane);
    await BazaUzytkownikow.wyslijKodResetu(email);
    return email;
  }

  /// Krok 2: kod z e-maila + nowe hasło (te same reguły co przy rejestracji). Po sukcesie – zalogowany.
  Future<void> ustawNoweHaslo(
      {required String email, required String kod, required String haslo, required String powtorzoneHaslo}) async {
    final cyfry = kod.replaceAll(RegExp(r'[^0-9]'), '');
    if (cyfry.length < 6 || cyfry.length > 8) throw const NiepoprawneDane('Wpisz kod z e-maila (6–8 cyfr).');
    rejestr.sprawdzHaslo(haslo);
    if (haslo != powtorzoneHaslo) throw const NiepoprawneDane('Hasła nie są takie same.');
    zalogowany = await BazaUzytkownikow.ustawNoweHaslo(email: email, kod: cyfry, haslo: haslo);
    await odswiezPowiadomienia();
  }

  Future<void> wyloguj() async {
    await BazaUzytkownikow.wyloguj();
    _zalogowany = null;
    _gosc = false;
    _powiadomienia = [];
    notifyListeners();
  }

  /// Wywoływane przy starcie aplikacji – nie trzeba logować się za każdym razem.
  /// Bez internetu zostajemy zalogowani na profilu z urządzenia; wylogowuje tylko wygasła sesja.
  Future<void> przywrocSesje() async {
    try {
      final r = await BazaUzytkownikow.przywrocSesje();
      switch (r.wynik) {
        case WynikSesji.zalogowany:
          _zalogowany = r.uzytkownik;
          _sprawdzanieSesji = false;
          notifyListeners();
          await odswiezPowiadomienia();
        case WynikSesji.brakSesji:
          _zalogowany = null;
          _powiadomienia = [];
        case WynikSesji.bladSieci:
          break;
      }
    } finally {
      _sprawdzanieSesji = false;
      notifyListeners();
    }
  }

  /// Świeży profil z bazy (reputacja, liczby zgłoszeń i głosów → osiągnięcia).
  /// Wywoływane po dodaniu zgłoszenia i po oddaniu głosu.
  Future<void> odswiezProfil() async {
    final id = _zalogowany?.id;
    if (id == null) return;
    try {
      final nowy = await BazaUzytkownikow.pobierzProfil(id);
      zalogowany = nowy;
    } catch (_) {}
  }

  // MARK: - Powiadomienia

  Future<void> odswiezPowiadomienia() async {
    final id = _zalogowany?.id;
    if (id == null) return;
    try {
      powiadomienia = await BazaPowiadomien.pobierz(id);
    } catch (_) {
      powiadomienia = [];
    }
  }

  Future<void> oznaczWszystkieJakoPrzeczytane() async {
    final id = _zalogowany?.id;
    if (id == null) return;
    try {
      await BazaPowiadomien.oznaczWszystkieJakoPrzeczytane(id);
    } catch (_) {}
    await odswiezPowiadomienia();
  }
}

/// Udostępnia StanAplikacji całemu drzewu widoków (odpowiednik `.environment(stan)`).
class StanScope extends InheritedNotifier<StanAplikacji> {
  const StanScope({super.key, required StanAplikacji stan, required super.child})
      : super(notifier: stan);

  /// W `build` – widok odświeży się po każdej zmianie stanu.
  static StanAplikacji of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StanScope>()!.notifier!;

  /// Poza `build` (np. w akcji przycisku) – bez subskrypcji zmian.
  static StanAplikacji read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StanScope>()!.notifier!;
}
