// Powiadomienia o nowych utrudnieniach na ulubionych liniach.
//
// W wersji Swift to lokalne powiadomienia iOS (także w tle). Na Windowsie i w przeglądarce aplikacja
// sprawdza bazę, dopóki jest otwarta: przy starcie i co minutę, a nowe utrudnienie pokazuje jako baner
// u dołu ekranu (z przyciskiem do szczegółów). Zasady są te same: ulubione linie i linie ulubionych
// połączeń (Ulubione.linieDoPowiadomien), cisza nocna, źródła, „tylko zweryfikowane”, każde zgłoszenie raz.

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../model/ulubione.dart';
import '../model/zgloszenie.dart';
import 'baza.dart';

/// Jedno powiadomienie do pokazania (baner).
class PowiadomienieUtrudnienia {
  const PowiadomienieUtrudnienia({required this.tytul, required this.tresc, required this.linia, this.zgloszenie});

  final String tytul;
  final String tresc;
  final String linia;

  /// Zgłoszenie do otwarcia po dotknięciu (null – powiadomienie testowe).
  final Zgloszenie? zgloszenie;
}

class PowiadomieniaUtrudnien {
  PowiadomieniaUtrudnien._();

  static final wspolne = PowiadomieniaUtrudnien._();

  /// Jak często sprawdzamy, gdy aplikacja jest otwarta.
  static const odstepSprawdzania = Duration(seconds: 60);

  static const _kluczZnane = 'powiadomienia.znaneZgloszenia'; // {id: data powiadomienia}
  static const _kluczOstatnia = 'powiadomienia.ostatniaKontrola'; // ms od 1970
  bool _trwaSprawdzanie = false;
  Timer? _zegar;

  final _strumien = StreamController<PowiadomienieUtrudnienia>.broadcast();

  /// Nowe powiadomienia – słucha ich ekran główny i pokazuje baner.
  Stream<PowiadomienieUtrudnienia> get nowe => _strumien.stream;

  /// Start sprawdzania co minutę (raz, po uruchomieniu aplikacji).
  void uruchom() {
    _zegar ??= Timer.periodic(odstepSprawdzania, (_) => sprawdz());
    sprawdz();
  }

  /// Pobiera zgłoszenia i powiadamia o nowych na ulubionych liniach (każde zgłoszenie najwyżej raz).
  Future<void> sprawdz() async {
    final ulubione = Ulubione.wspolne;
    final ust = ulubione.powiadomienia;
    final SharedPreferences pamiec;
    try {
      pamiec = await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }

    if (!ust.wlaczone) {
      await pamiec.remove(_kluczOstatnia); // po ponownym włączeniu zaczynamy „od teraz”
      return;
    }
    final linie = ulubione.linieDoPowiadomien;
    if (linie.isEmpty || _trwaSprawdzanie) return;
    _trwaSprawdzanie = true;
    try {
      if (pamiec.getInt(_kluczOstatnia) == null) {
        await pamiec.setInt(_kluczOstatnia, DateTime.now().millisecondsSinceEpoch);
      }
      // cisza nocna – nic nie oznaczamy, więc rano dostaniemy to, co nadal jest aktywne
      if (!ust.mozna(DateTime.now())) return;

      final List<Zgloszenie> wszystkie;
      try {
        wszystkie = await BazaZgloszen.pobierzWszystkie();
      } catch (_) {
        return;
      }

      final teraz = DateTime.now();
      final znane = <String, int>{};
      try {
        final t = pamiec.getString(_kluczZnane);
        if (t != null) (jsonDecode(t) as Map<String, dynamic>).forEach((k, v) => znane[k] = v as int);
      } catch (_) {}
      if (!identical(ulubione.powiadomienia, ust)) return; // ustawienia zmieniły się w trakcie
      final od = DateTime.fromMillisecondsSinceEpoch(pamiec.getInt(_kluczOstatnia) ?? teraz.millisecondsSinceEpoch);
      final nowe = wszystkie
          .where((z) =>
              z.jestAktywne &&
              linie.contains(z.linia) &&
              ust.zrodla.contains(z.zrodlo.rawValue) &&
              (!ust.tylkoZweryfikowane || z.jestZweryfikowane) &&
              znane[z.id] == null &&
              !z.dataDodania.isBefore(od))
          .toList()
        ..sort((a, b) => a.dataDodania.compareTo(b.dataDodania));

      for (final z in nowe) {
        _wyslij(z);
        znane[z.id] = teraz.millisecondsSinceEpoch;
      }

      znane.removeWhere((_, v) => teraz.millisecondsSinceEpoch - v >= 24 * 3600 * 1000);
      await pamiec.setString(_kluczZnane, jsonEncode(znane));
    } finally {
      _trwaSprawdzanie = false;
    }
  }

  void _wyslij(Zgloszenie z) {
    var tresc = z.adres.isEmpty ? z.typ.nazwa : '${z.typ.nazwa} – ${z.adres}';
    final opis = z.opis.trim();
    if (opis.isNotEmpty) tresc += '\n${opis.length > 100 ? '${opis.substring(0, 100)}…' : opis}';
    _strumien.add(PowiadomienieUtrudnienia(
        tytul: 'Utrudnienie na linii ${z.linia}', tresc: tresc, linia: z.linia, zgloszenie: z));
  }

  /// Powiadomienie testowe z ekranu ustawień.
  void wyslijTestowe() {
    final linie = Ulubione.wspolne.linieDoPowiadomien.toList()..sort();
    final linia = linie.isEmpty ? '52' : linie.first;
    _strumien.add(PowiadomienieUtrudnienia(
        tytul: 'Utrudnienie na linii $linia',
        tresc: 'To jest powiadomienie testowe – tak będą wyglądać utrudnienia.',
        linia: linia));
  }
}
