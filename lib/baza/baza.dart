import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../model/enumy.dart';
import '../model/feedback.dart';
import '../model/osiagniecia.dart';
import '../model/powiadomienie.dart';
import '../model/uzytkownicy.dart';
import '../model/zgloszenie.dart';

// MARK: - Połączenie
// klucze w sekrety.dart (podawane przy budowaniu, poza gitem)

SupabaseClient get supabase => Supabase.instance.client;

DateTime? _data(dynamic wartosc) =>
    wartosc is String ? DateTime.tryParse(wartosc)?.toLocal() : null;

// MARK: - DTO
// struktury 1:1 z tabelami, do/z JSON

// tabela uzytkownicy
class UzytkownikDTO {
  UzytkownikDTO({
    required this.id,
    required this.login,
    required this.rola,
    required this.reputacja,
    required this.zweryfikowany,
    this.utworzono,
  });

  final String id;
  final String login;
  final String rola;
  final int reputacja;
  final bool zweryfikowany;
  final DateTime? utworzono;

  factory UzytkownikDTO.fromJson(Map<String, dynamic> json) => UzytkownikDTO(
        id: json['id'] as String,
        login: json['login'] as String,
        rola: json['rola'] as String,
        reputacja: (json['reputacja'] as num).toInt(),
        zweryfikowany: json['zweryfikowany'] as bool,
        utworzono: _data(json['utworzono']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'login': login,
        'rola': rola,
        'reputacja': reputacja,
        'zweryfikowany': zweryfikowany,
        'utworzono': utworzono?.toUtc().toIso8601String(),
      };

  // rola -> odpowiednia klasa (pasażer nie ma konta)
  Uzytkownik doModelu() {
    final Zglaszajacy u;
    switch (rola) {
      case 'Kierowca':
        u = Kierowca(login: login, haslo: '');
      default:
        u = Zglaszajacy(login: login, haslo: '');
    }
    // hasło sprawdza Supabase Auth
    u.id = id;
    u.utworzono = utworzono;
    u.ustawReputacje(reputacja);
    return u;
  }
}

// powiadomienia_odbiorcy + tresc (join)
class PowiadomienieDTO {
  PowiadomienieDTO({required this.przeczytane, required this.tresc, required this.data});

  final bool przeczytane;
  final String tresc;
  final DateTime data;

  factory PowiadomienieDTO.fromJson(Map<String, dynamic> json) {
    final p = json['powiadomienia'] as Map<String, dynamic>;
    return PowiadomienieDTO(
      przeczytane: json['przeczytane'] as bool,
      tresc: p['tresc'] as String,
      data: _data(p['data']) ?? DateTime.now(),
    );
  }

  Powiadomienie doModelu() {
    final p = Powiadomienie(tresc: tresc, data: data);
    if (przeczytane) p.oznaczJakoPrzeczytane();
    return p;
  }
}

// tabela zgloszenia
class ZgloszenieDTO {
  ZgloszenieDTO({
    this.id,
    required this.linia,
    required this.typ,
    required this.opis,
    required this.adres,
    required this.szerokosc,
    required this.dlugosc,
    required this.zrodlo,
    this.status,
    this.autorId,
    this.dataDodania,
    this.wygasaO,
    this.autor,
    this.glosy,
  });

  final String? id;
  final String linia;
  final String typ;
  final String opis;
  final String adres;
  final double szerokosc;
  final double dlugosc;
  final String zrodlo;
  final String? status;
  final String? autorId;
  final DateTime? dataDodania;
  final DateTime? wygasaO;
  // dołączane przy pobieraniu (embed), przy zapisie puste
  final UzytkownikDTO? autor;
  final List<GlosDTO>? glosy;

  factory ZgloszenieDTO.fromJson(Map<String, dynamic> json) => ZgloszenieDTO(
        id: json['id'] as String?,
        linia: json['linia'] as String,
        typ: json['typ'] as String,
        opis: json['opis'] as String,
        adres: json['adres'] as String,
        szerokosc: (json['szerokosc'] as num).toDouble(),
        dlugosc: (json['dlugosc'] as num).toDouble(),
        zrodlo: json['zrodlo'] as String,
        status: json['status'] as String?,
        autorId: json['autor_id'] as String?,
        dataDodania: _data(json['data_dodania']),
        wygasaO: _data(json['wygasa_o']),
        autor: json['autor'] is Map<String, dynamic>
            ? UzytkownikDTO.fromJson(json['autor'] as Map<String, dynamic>)
            : null,
        glosy: json['glosy'] is List
            ? (json['glosy'] as List)
                .whereType<Map<String, dynamic>>()
                .map(GlosDTO.fromJson)
                .toList()
            : null,
      );

  /// Do zapisu – puste pola (null) są pomijane, jak w Codable ze Swifta.
  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'linia': linia,
        'typ': typ,
        'opis': opis,
        'adres': adres,
        'szerokosc': szerokosc,
        'dlugosc': dlugosc,
        'zrodlo': zrodlo,
        if (status != null) 'status': status,
        if (autorId != null) 'autor_id': autorId,
        if (dataDodania != null) 'data_dodania': dataDodania!.toUtc().toIso8601String(),
        if (wygasaO != null) 'wygasa_o': wygasaO!.toUtc().toIso8601String(),
      };

  Zgloszenie? doModelu() {
    final typ = TypUtrudnienia.zRawValue(this.typ);
    final zrodlo = ZrodloZgloszenia.zRawValue(this.zrodlo);
    if (typ == null || zrodlo == null) return null;

    final z = Zgloszenie(
      id: id ?? '',
      linia: linia,
      typ: typ,
      opis: opis,
      adres: adres,
      szerokosc: szerokosc,
      dlugosc: dlugosc,
      zrodlo: zrodlo,
      autor: autor?.doModelu(),
      dataDodania: dataDodania ?? DateTime.now(),
    );
    // głosy z bazy -> obiekty Glos (waga liczona z roli autora głosu)
    for (final g in glosy ?? <GlosDTO>[]) {
      final glos = g.doModelu();
      if (glos != null) {
        try {
          z.dodajGlos(glos);
        } catch (_) {}
      }
    }
    final s = status == null ? null : StatusZgloszenia.zRawValue(status!);
    if (s != null) {
      z.zmienStatus(s);
    }
    // czas wygaśnięcia z bazy
    if (wygasaO != null) {
      z.przedluz(wygasaO!.difference(z.wygasaO));
    }
    return z;
  }
}

// tabela glosy (z dołączonym autorem)
class GlosDTO {
  GlosDTO({
    this.zgloszenieId,
    this.autorId,
    required this.typ,
    required this.waga,
    this.data,
    this.autor,
  });

  final String? zgloszenieId;
  final String? autorId;
  final String typ;
  final int waga;
  final DateTime? data;
  final UzytkownikDTO? autor;

  factory GlosDTO.fromJson(Map<String, dynamic> json) => GlosDTO(
        zgloszenieId: json['zgloszenie_id'] as String?,
        autorId: json['autor_id'] as String?,
        typ: json['typ'] as String,
        waga: (json['waga'] as num).toInt(),
        data: _data(json['data']),
        autor: json['autor'] is Map<String, dynamic>
            ? UzytkownikDTO.fromJson(json['autor'] as Map<String, dynamic>)
            : null,
      );

  Map<String, dynamic> toJson() => {
        if (zgloszenieId != null) 'zgloszenie_id': zgloszenieId,
        if (autorId != null) 'autor_id': autorId,
        'typ': typ,
        'waga': waga,
        if (data != null) 'data': data!.toUtc().toIso8601String(),
      };

  Glos? doModelu() {
    final typ = TypGlosu.zRawValue(this.typ);
    final autor = this.autor;
    if (typ == null || autor == null) return null;
    return Glos(autor: autor.doModelu(), typ: typ, data: data ?? DateTime.now(), waga: waga);
  }
}

// MARK: - Użytkownicy

/// Wynik przywracania sesji po ponownym uruchomieniu.
enum WynikSesji {
  zalogowany,
  brakSesji, // nikt nie jest zalogowany albo sesja wygasła – trzeba się zalogować
  bladSieci, // sesja jest, ale nie udało się połączyć – zostajemy przy profilu z urządzenia
}

class BazaUzytkownikow {
  static Future<bool> czyLoginZajety(String login) async {
    final List<Map<String, dynamic>> wyniki =
        await supabase.from('uzytkownicy').select().ilike('login', login);
    return wyniki.isNotEmpty;
  }

  // profil tworzy trigger, null = trzeba potwierdzić maila
  static Future<Uzytkownik?> zarejestruj({
    required String email,
    required String login,
    required String haslo,
  }) async {
    final odpowiedz = await supabase.auth.signUp(
      email: email,
      password: haslo,
      data: {'login': login},
    );
    final user = odpowiedz.user;
    if (odpowiedz.session == null || user == null) return null;
    return pobierzProfil(user.id);
  }

  // login albo email, login zamieniany na email przez email_dla_loginu
  static Future<Uzytkownik> zaloguj({required String emailLubLogin, required String haslo}) async {
    final String email;
    if (emailLubLogin.contains('@')) {
      email = emailLubLogin;
    } else {
      final dynamic znaleziony =
          await supabase.rpc('email_dla_loginu', params: {'p_login': emailLubLogin});
      if (znaleziony is! String) {
        throw const NiepoprawneDane('Zły login lub hasło.');
      }
      email = znaleziony;
    }
    final sesja = await supabase.auth.signInWithPassword(email: email, password: haslo);
    return pobierzProfil(sesja.user!.id);
  }

  // MARK: Odzyskiwanie hasła
  // Supabase wysyła e-mail z kodem (szablon „Reset Password” musi zawierać {{ .Token }}).

  /// Login → e-mail (jak przy logowaniu); e-mail zostaje bez zmian.
  static Future<String> emailDla(String emailLubLogin) async {
    if (emailLubLogin.contains('@')) return emailLubLogin;
    final dynamic znaleziony = await supabase.rpc('email_dla_loginu', params: {'p_login': emailLubLogin});
    if (znaleziony is! String) throw const NiepoprawneDane('Nie ma konta z takim loginem.');
    return znaleziony;
  }

  /// Wysyła na e-mail kod do ustawienia nowego hasła.
  static Future<void> wyslijKodResetu(String email) async {
    await supabase.auth.resetPasswordForEmail(email);
  }

  /// Kod z e-maila → sesja odzyskiwania → nowe hasło. Po wszystkim użytkownik jest zalogowany.
  static Future<Uzytkownik> ustawNoweHaslo({required String email, required String kod, required String haslo}) async {
    final odpowiedz = await supabase.auth.verifyOTP(email: email, token: kod, type: OtpType.recovery);
    await supabase.auth.updateUser(UserAttributes(password: haslo));
    final id = odpowiedz.user?.id ?? supabase.auth.currentUser?.id;
    if (id == null) throw const NiepoprawneDane('Nie udało się zalogować po zmianie hasła.');
    return pobierzProfil(id);
  }

  static Future<void> wyloguj() async {
    try {
      await supabase.auth.signOut();
    } catch (_) {}
    try {
      await _pamiec?.remove(_kluczProfilu);
    } catch (_) {}
  }

  // MARK: Sesja po ponownym uruchomieniu

  static SharedPreferences? _pamiec;
  static const _kluczProfilu = 'ostatniProfil';

  /// Wywoływane raz przy starcie (main) – potem profil z urządzenia czytamy od razu, bez czekania.
  static Future<void> przygotujPamiec() async {
    try {
      _pamiec = await SharedPreferences.getInstance();
    } catch (_) {}
  }

  /// Czy na urządzeniu jest zapisana sesja (bez internetu; może być wygasła – odświeży ją przywrocSesje()).
  static bool get maZapisanaSesje {
    try {
      return supabase.auth.currentSession != null;
    } catch (_) {
      return false; // Supabase nie skonfigurowany
    }
  }

  /// Zalogowany z poprzedniego uruchomienia: odświeża sesję i pobiera świeży profil.
  static Future<({WynikSesji wynik, Uzytkownik? uzytkownik})> przywrocSesje() async {
    if (!maZapisanaSesje) return (wynik: WynikSesji.brakSesji, uzytkownik: null);
    Session? sesja = supabase.auth.currentSession;
    try {
      if (sesja == null || sesja.isExpired) sesja = (await supabase.auth.refreshSession()).session;
    } on AuthRetryableFetchException {
      return (wynik: WynikSesji.bladSieci, uzytkownik: null);
    } on AuthException {
      return (wynik: WynikSesji.brakSesji, uzytkownik: null); // np. wygasły / unieważniony token
    } catch (_) {
      return (wynik: WynikSesji.bladSieci, uzytkownik: null);
    }
    if (sesja == null) return (wynik: WynikSesji.brakSesji, uzytkownik: null);
    try {
      return (wynik: WynikSesji.zalogowany, uzytkownik: await pobierzProfil(sesja.user.id));
    } catch (_) {
      return (wynik: WynikSesji.bladSieci, uzytkownik: null);
    }
  }

  /// Profil zapisany na urządzeniu przy ostatnim pobraniu – pozwala pokazać zalogowanego od razu po starcie,
  /// zanim odpowie serwer. Tylko gdy na urządzeniu jest sesja tego samego użytkownika.
  static Uzytkownik? zapamietanyProfil() {
    try {
      final uzytkownik = supabase.auth.currentUser;
      final dane = _pamiec?.getString(_kluczProfilu);
      if (uzytkownik == null || dane == null) return null;
      final zapis = jsonDecode(dane) as Map<String, dynamic>;
      final dto = UzytkownikDTO.fromJson(zapis['profil'] as Map<String, dynamic>);
      if (dto.id != uzytkownik.id) return null;
      final u = dto.doModelu();
      if (u is Zglaszajacy) {
        u.ustawStatystyki(zgloszen: (zapis['zgloszen'] as num).toInt(), glosow: (zapis['glosow'] as num).toInt());
      }
      return u;
    } catch (_) {
      return null;
    }
  }

  /// Profil + liczba zgłoszeń i głosów (do osiągnięć i ich nagród).
  static Future<Uzytkownik> pobierzProfil(String id) async {
    final wyniki = await Future.wait<dynamic>([
      _profil(id),
      policz('zgloszenia', id),
      policz('glosy', id),
    ]);
    final dto = UzytkownikDTO.fromJson(wyniki[0] as Map<String, dynamic>);
    final zgloszen = wyniki[1] as int, glosow = wyniki[2] as int;
    final u = dto.doModelu();
    if (u is Zglaszajacy) {
      u.ustawStatystyki(zgloszen: zgloszen, glosow: glosow);
    }
    // na urządzenie – przy następnym uruchomieniu pokażemy zalogowanego od razu
    try {
      await _pamiec?.setString(
          _kluczProfilu, jsonEncode({'profil': dto.toJson(), 'zgloszen': zgloszen, 'glosow': glosow}));
    } catch (_) {}
    return u;
  }

  static Future<Map<String, dynamic>> _profil(String id) async {
    final Map<String, dynamic> wiersz =
        await supabase.from('uzytkownicy').select().eq('id', id).single();
    return wiersz;
  }

  /// COUNT(*) wierszy danego autora.
  static Future<int> policz(String tabela, String id) async {
    final odpowiedz =
        await supabase.from(tabela).select('id').eq('autor_id', id).count(CountOption.exact);
    // ignore: dead_null_aware_expression
    return odpowiedz.count ?? 0;
  }
}

// MARK: - Powiadomienia

class BazaPowiadomien {
  static Future<List<Powiadomienie>> pobierz(String uzytkownikId) async {
    final List<Map<String, dynamic>> wiersze = await supabase
        .from('powiadomienia_odbiorcy')
        .select('przeczytane, powiadomienia(tresc, data)')
        .eq('uzytkownik_id', uzytkownikId);
    final lista = wiersze.map((w) => PowiadomienieDTO.fromJson(w).doModelu()).toList();
    lista.sort((a, b) => b.data.compareTo(a.data));
    return lista;
  }

  static Future<void> oznaczWszystkieJakoPrzeczytane(String uzytkownikId) async {
    await supabase
        .from('powiadomienia_odbiorcy')
        .update({'przeczytane': true}).eq('uzytkownik_id', uzytkownikId);
  }
}

// MARK: - Zgłoszenia

class BazaZgloszen {
  /// Zgłoszenie + autor + głosy (z autorami) w jednym zapytaniu.
  static const _zAutoremIGlosami = '*, autor:autor_id(*), glosy(typ, waga, data, autor:autor_id(*))';

  static Future<List<Zgloszenie>> pobierzWszystkie() async {
    final List<Map<String, dynamic>> wiersze = await supabase
        .from('zgloszenia')
        .select(_zAutoremIGlosami)
        .order('data_dodania', ascending: false);
    return wiersze
        .map((w) => ZgloszenieDTO.fromJson(w).doModelu())
        .whereType<Zgloszenie>()
        .toList();
  }

  /// Zgłoszenia jednego autora (historia na ekranie konta), od najnowszych – z głosami, by pokazać szczegóły.
  static Future<List<Zgloszenie>> pobierzMoje(String autorId) async {
    final List<Map<String, dynamic>> wiersze = await supabase
        .from('zgloszenia')
        .select(_zAutoremIGlosami)
        .eq('autor_id', autorId)
        .order('data_dodania', ascending: false);
    return wiersze.map((w) => ZgloszenieDTO.fromJson(w).doModelu()).whereType<Zgloszenie>().toList();
  }

  static Future<Zgloszenie?> pobierz(String id) async {
    final Map<String, dynamic> wiersz =
        await supabase.from('zgloszenia').select(_zAutoremIGlosami).eq('id', id).single();
    return ZgloszenieDTO.fromJson(wiersz).doModelu();
  }

  static Future<void> dodaj(Zgloszenie z) async {
    final dto = ZgloszenieDTO(
      linia: z.linia,
      typ: z.typ.rawValue,
      opis: z.opis,
      adres: z.adres,
      szerokosc: z.szerokosc,
      dlugosc: z.dlugosc,
      zrodlo: z.zrodlo.rawValue,
      autorId: z.autor?.id,
    );
    await supabase.from('zgloszenia').insert(dto.toJson());
  }
}

// MARK: - Głosy

class BazaGlosow {
  /// Potwierdzenie / podważenie. Bazę pilnuje RLS (sql/05, sql/06),
  /// wagę ustawia trigger ustaw_wage_glosu, reputację autora – trigger po_glosie.
  static Future<void> oddaj(Glos glos, String zgloszenieId) async {
    if (!glos.autor.mozeGlosowac()) throw const BrakUprawnien('Brak uprawnień do głosowania.');
    final dto = GlosDTO(
      zgloszenieId: _czyUuid(zgloszenieId) ? zgloszenieId : null,
      autorId: glos.autor.id,
      typ: glos.typ.rawValue,
      waga: glos.waga,
    );
    await supabase.from('glosy').insert(dto.toJson());
  }

  static bool _czyUuid(String s) => RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
      .hasMatch(s);
}

// MARK: - Moje konto

/// Dane do ekranu "Moje konto". Statystyki liczone na obiektach modelu.
class DaneKonta {
  DaneKonta({
    required this.uzytkownik,
    required this.email,
    required this.zgloszenia,
    required this.liczbaGlosow,
    required this.liczbaKomentarzy,
  });

  final Uzytkownik uzytkownik; // świeży profil z bazy
  final String? email;
  final List<Zgloszenie> zgloszenia; // zgłoszenia, których autorem jest użytkownik
  final int liczbaGlosow;
  final int liczbaKomentarzy;

  int get aktywneZgloszenia => zgloszenia.where((z) => z.jestAktywne).length;

  Map<TypUtrudnienia, int> get zgloszeniaWgTypu {
    final wynik = <TypUtrudnienia, int>{};
    for (final z in zgloszenia) {
      wynik[z.typ] = (wynik[z.typ] ?? 0) + 1;
    }
    return wynik;
  }

  /// Statystyki do sprawdzania osiągnięć (model: osiagniecia.dart).
  StatystykiUzytkownika get statystyki {
    final u = uzytkownik;
    return StatystykiUzytkownika(
      liczbaZgloszen: zgloszenia.length,
      liczbaGlosow: liczbaGlosow,
      reputacja: u is Zglaszajacy ? u.reputacja : 0,
    );
  }
}

class BazaKonta {
  /// Wszystkie dane do ekranu konta. Zapytania lecą równolegle (Future.wait).
  static Future<DaneKonta> pobierz(String id) async {
    final wyniki = await Future.wait<dynamic>([
      BazaUzytkownikow.pobierzProfil(id),
      BazaZgloszen.pobierzMoje(id),
      BazaUzytkownikow.policz('glosy', id),
      BazaUzytkownikow.policz('komentarze', id),
    ]);

    // e-mail jest w Supabase Auth, nie w tabeli uzytkownicy
    String? email;
    try {
      email = supabase.auth.currentUser?.email;
    } catch (_) {
      email = null;
    }

    return DaneKonta(
      uzytkownik: wyniki[0] as Uzytkownik,
      email: email,
      zgloszenia: wyniki[1] as List<Zgloszenie>,
      liczbaGlosow: wyniki[2] as int,
      liczbaKomentarzy: wyniki[3] as int,
    );
  }
}

// MARK: - Błędy

String _opisBledu(Object error) {
  if (error is AuthException) return error.message;
  if (error is PostgrestException) return error.message;
  return error.toString();
}

String komunikatBledu(Object error) {
  if (error is BladModelu) return error.localizedDescription;
  // Błędy sieci – „brak internetu” tylko wtedy, gdy urządzenie naprawdę jest offline.
  final siec = '$error'.toLowerCase();
  // Linux/Android: errno 7 / 101, macOS/iOS: errno 8 / 51, Windows: 11001 / 10051
  if (siec.contains('failed host lookup') &&
          (siec.contains('errno = 7') || siec.contains('errno = 8') || siec.contains('errno = 11001')) ||
      siec.contains('network is unreachable') ||
      siec.contains('unreachable network') ||
      siec.contains('no address associated') ||
      siec.contains('no such host is known')) {
    return 'Brak połączenia z internetem.';
  }
  if (siec.contains('connection reset') || siec.contains('connection closed')) {
    return 'Połączenie zostało przerwane – próbujemy ponownie.';
  }
  if (error is TimeoutException ||
      siec.contains('timed out') ||
      siec.contains('connection refused') ||
      siec.contains('handshake') ||
      siec.contains('failed host lookup')) {
    return 'Serwer nie odpowiada – próbujemy ponownie za chwilę.';
  }
  final tekst = '$error ${_opisBledu(error)}'.toLowerCase();
  if (tekst.contains('invalid login credentials')) return 'Zły login/e-mail lub hasło.';
  if (tekst.contains('already registered')) return 'Konto z tym e-mailem już istnieje.';
  if (tekst.contains('email not confirmed')) return 'Potwierdź najpierw e-mail (link w skrzynce).';
  if (tekst.contains('row-level security') && tekst.contains('glosy')) {
    return 'Nie możesz tu głosować (własne lub wygasłe zgłoszenie) – albo w Supabase brakuje skryptu sql/05_glosowanie.sql.';
  }
  if (tekst.contains('row-level security')) {
    return 'Baza nie pozwala na zapis – uruchom w Supabase skrypt sql/04_dodawanie_zgloszen.sql.';
  }
  if (tekst.contains('duplicate key') && tekst.contains('glosy')) {
    return 'Już głosowałeś na to zgłoszenie.';
  }
  if (tekst.contains('token has expired') || tekst.contains('otp_expired') || tekst.contains('invalid token')) {
    return 'Kod jest nieprawidłowy albo wygasł – wyślij nowy.';
  }
  if (tekst.contains('same_password') || tekst.contains('different from the old')) {
    return 'Nowe hasło musi być inne niż poprzednie.';
  }
  if (tekst.contains('rate limit')) return 'Za dużo prób. Spróbuj za chwilę.';
  if (tekst.contains('network') ||
      tekst.contains('offline') ||
      tekst.contains('socketexception') ||
      tekst.contains('failed host lookup') ||
      tekst.contains('clientexception') ||
      tekst.contains('connection')) {
    return 'Brak połączenia z internetem.';
  }
  return 'Błąd: ${_opisBledu(error)}';
}

// MARK: - Feedback (formularz obok telefonu w wersji WWW)
// tabela feedback + bucket „feedback” w Storage (skrypt sql/04_feedback.sql)

class BazaFeedbacku {
  static const _bucket = 'feedback';

  /// Zapisuje feedback. Zdjęcie (opcjonalne) idzie najpierw do Storage,
  /// a do tabeli trafia jego publiczny adres.
  static Future<void> wyslij({
    required TypFeedbacku typ,
    required String nazwa,
    required String opis,
    Uint8List? zdjecie,
    String? typZdjecia,
    String? login,
    String? platforma,
  }) async {
    String? zdjecieUrl;
    if (zdjecie != null) {
      final typPliku = typZdjecia ?? 'image/jpeg';
      final rozszerzenie = switch (typPliku) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        _ => 'jpg',
      };
      final sciezka = '${DateTime.now().toUtc().millisecondsSinceEpoch}_'
          '${Random().nextInt(1000000).toString().padLeft(6, '0')}.$rozszerzenie';
      await supabase.storage.from(_bucket).uploadBinary(
            sciezka,
            zdjecie,
            fileOptions: FileOptions(contentType: typPliku),
          );
      zdjecieUrl = supabase.storage.from(_bucket).getPublicUrl(sciezka);
    }

    // bez .select() – tabela nie pozwala czytać (tylko dopisywać)
    await supabase.from('feedback').insert({
      'typ': typ.rawValue,
      'nazwa': nazwa,
      'opis': opis,
      'zdjecie_url': zdjecieUrl,
      'login': login,
      'platforma': platforma,
    });
  }
}
