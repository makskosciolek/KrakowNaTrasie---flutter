// Zgłoszenie utrudnienia wraz z głosami i komentarzami.

import 'dart:typed_data';

import 'enumy.dart';
import 'obszar_krakowa.dart';
import 'uzytkownicy.dart';

class Glos {
  /// `waga` z bazy (gdy znana) – inaczej liczona z roli i osiągnięć autora.
  Glos({required this.autor, required this.typ, DateTime? data, int? waga})
      : data = data ?? DateTime.now(),
        waga = waga ?? autor.wagaGlosu();

  final Uzytkownik autor;
  final TypGlosu typ;
  final DateTime data;
  final int waga;

  @override
  String toString() => '${typ.nazwa} od ${autor.login} (waga $waga)';
}

class Komentarz {
  Komentarz({required this.autor, required this.tresc, DateTime? data})
      : data = data ?? DateTime.now();

  final Uzytkownik autor;
  final String tresc;
  final DateTime data;

  bool get jestZweryfikowany => autor.jestZweryfikowany;

  @override
  String toString() => '${autor.login}: $tresc';
}

class Zgloszenie {
  static const czasAktywnosci = Duration(minutes: 60); // 60 minut

  Zgloszenie({
    required this.id,
    required this.linia,
    required this.typ,
    required this.opis,
    required this.adres,
    required this.szerokosc,
    required this.dlugosc,
    required this.zrodlo,
    this.autor,
    DateTime? dataDodania,
    List<Uint8List> zdjecia = const [],
  })  : dataDodania = dataDodania ?? DateTime.now(),
        _zdjecia = List.of(zdjecia) {
    _wygasaO = this.dataDodania.add(czasAktywnosci);
  }

  final String id;
  final String linia;
  final TypUtrudnienia typ;
  final String opis;
  final String adres;
  final double szerokosc;
  final double dlugosc;
  final ZrodloZgloszenia zrodlo;
  final Uzytkownik? autor;
  final DateTime dataDodania;

  // --- gettery (odczyt z zewnątrz, zapis tylko w klasie) ---
  final List<Uint8List> _zdjecia;
  StatusZgloszenia _status = StatusZgloszenia.aktywne;
  late DateTime _wygasaO;
  final List<Glos> _glosy = [];
  final List<Komentarz> _komentarze = [];

  List<Uint8List> get zdjecia => List.of(_zdjecia);
  StatusZgloszenia get status => _status;
  DateTime get wygasaO => _wygasaO;
  List<Glos> get glosy => List.of(_glosy);
  List<Komentarz> get komentarze => List.of(_komentarze);

  bool get jestAktywne => _status == StatusZgloszenia.aktywne && DateTime.now().isBefore(_wygasaO);

  bool get jestZZtp => zrodlo == ZrodloZgloszenia.ztp;

  bool get jestZweryfikowane => jestZZtp || (autor?.jestZweryfikowany ?? false);

  // Suma wag głosów danego typu (Kierowca liczy się x3).
  int get liczbaPotwierdzen => _sumaWag(TypGlosu.potwierdzenie);
  int get liczbaPodwazen => _sumaWag(TypGlosu.podwazenie);

  int _sumaWag(TypGlosu typ) =>
      _glosy.where((g) => g.typ == typ).fold(0, (suma, g) => suma + g.waga);

  // --- operacje ---
  bool czyGlosowal(Uzytkownik uzytkownik) => glosOd(uzytkownik) != null;

  /// Głos danego użytkownika. Ten sam obiekt albo to samo id z bazy
  /// (z bazy każdy wiersz daje nowy obiekt Uzytkownik).
  Glos? glosOd(Uzytkownik uzytkownik) {
    for (final g in _glosy) {
      if (g.autor.toSamo(uzytkownik)) return g;
    }
    return null;
  }

  /// Czy użytkownik jest autorem zgłoszenia (na własne się nie głosuje).
  bool czyAutorem(Uzytkownik uzytkownik) => autor?.toSamo(uzytkownik) ?? false;

  void dodajGlos(Glos glos) {
    if (!glos.autor.mozeGlosowac()) {
      throw BrakUprawnien('${glos.autor.login} nie może głosować');
    }
    if (czyGlosowal(glos.autor)) {
      throw NiepoprawneDane('${glos.autor.login} już głosował');
    }
    _glosy.add(glos);
  }

  void dodajKomentarz(Komentarz komentarz) {
    _komentarze.add(komentarz);
  }

  void przedluz(Duration czas) {
    _wygasaO = _wygasaO.add(czas);
  }

  void zmienStatus(StatusZgloszenia nowyStatus) {
    _status = nowyStatus;
  }

  // --- sprawdzanie przed dodaniem ---

  /// Numer linii: same cyfry (1–3, w Krakowie: tramwaje 1–2, autobusy 3).
  /// `znane` – numery linii z rozkładu ZTP; gdy podane, linia musi na nich być.
  static void sprawdzLinie(String linia, {Set<String>? znane}) {
    if (linia.isEmpty || linia.length > 3 || !RegExp(r'^[0-9]+$').hasMatch(linia)) {
      throw const NiepoprawneDane('Numer linii może zawierać tylko cyfry (np. 52 albo 139).');
    }
    if (znane != null && !znane.contains(linia)) {
      throw NiepoprawneDane('Nie ma linii $linia w rozkładzie ZTP Kraków.');
    }
  }

  /// Miejsce zgłoszenia: tylko na obszarze komunikacji ZTP Kraków (ObszarKrakowa).
  static void sprawdzMiejsce(double szerokosc, double dlugosc) {
    if (!ObszarKrakowa.zawiera(szerokosc, dlugosc)) {
      throw const NiepoprawneDane(
          'Zgłoszenia można dodawać tylko tam, dokąd dojeżdża komunikacja miejska Krakowa (ZTP).');
    }
  }

  @override
  String toString() => '[$id] linia $linia – ${typ.nazwa} (${_status.nazwa}) @ $adres';
}
