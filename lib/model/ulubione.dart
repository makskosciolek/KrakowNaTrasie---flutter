// Ulubione linie i połączenia użytkownika („Moje linie”).
// Zapis na urządzeniu (SharedPreferences); bez konta też działa.
// WSPÓLNY KONTRAKT: używają go UlubioneView/PolaczenieView, StartView i powiadomienia o utrudnieniach.
// (W wersji Swift dane widzi też widżet na ekranie głównym iPhone'a – na Windowsie i w przeglądarce go nie ma.)

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../baza/ztp.dart';
import 'enumy.dart';
import 'rozklad_jazdy.dart';

/// Losowy identyfikator w formacie UUID v4 (jak `UUID()` w Swifcie).
String nowyUuid() {
  final r = math.Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Przystanki początku i końca ulubionego połączenia – po pozycji urządzenia zgadujemy, czy jedziemy „tam”, czy z powrotem.
class KierunekTrasy {
  const KierunekTrasy({required this.start, required this.cel});

  final List<Wspolrzedna> start;
  final List<Wspolrzedna> cel;

  static double _metry(double s1, double d1, double s2, double d2) {
    const r = 6371000.0;
    final f1 = s1 * math.pi / 180, f2 = s2 * math.pi / 180;
    final df = (s2 - s1) * math.pi / 180, dl = (d2 - d1) * math.pi / 180;
    final a = math.sin(df / 2) * math.sin(df / 2) + math.cos(f1) * math.cos(f2) * math.sin(dl / 2) * math.sin(dl / 2);
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  /// true – bliżej celu (jedziemy z powrotem), false – bliżej startu, null – nie wiadomo.
  bool? powrot({
    required double szerokosc,
    required double dlugosc,
    required double dokladnosc,
    required DateTime czasPomiaru,
    DateTime? teraz,
  }) {
    final t = teraz ?? DateTime.now();
    if (dokladnosc < 0 || dokladnosc > 1000 || czasPomiaru.difference(t).inSeconds.abs() > 180) return null;
    double? odleglosc(List<Wspolrzedna> punkty) {
      if (punkty.isEmpty) return null;
      return punkty.map((p) => _metry(szerokosc, dlugosc, p.szerokosc, p.dlugosc)).reduce(math.min);
    }

    final doStartu = odleglosc(start), doCelu = odleglosc(cel);
    if (doStartu == null || doCelu == null) return null;
    // Przy podobnych odległościach nie zmieniaj kierunku wskutek wahań GPS.
    if ((doStartu - doCelu).abs() <= math.max(100, 2 * dokladnosc)) return null;
    return doCelu < doStartu;
  }
}

/// Ulubiona linia, np. 52 (tramwaj) albo 139 (autobus).
class UlubionaLinia {
  const UlubionaLinia({required this.numer, required this.tramwaj, this.kolumny});

  final String numer;
  final bool tramwaj;
  String get id => numer;

  // null zachowuje zgodność z liniami zapisanymi przed dodaniem kolumn.
  final List<UstawienieKierunku>? kolumny;

  UlubionaLinia zKolumnami(List<UstawienieKierunku>? k) => UlubionaLinia(numer: numer, tramwaj: tramwaj, kolumny: k);

  Map<String, dynamic> doJson() => {
        'numer': numer,
        'tramwaj': tramwaj,
        if (kolumny != null) 'kolumny': [for (final k in kolumny!) k.doJson()],
      };

  static UlubionaLinia zJson(Map<String, dynamic> j) => UlubionaLinia(
        numer: j['numer'] as String,
        tramwaj: j['tramwaj'] as bool? ?? false,
        kolumny: (j['kolumny'] as List?)?.map((e) => UstawienieKierunku.zJson(e as Map<String, dynamic>)).toList(),
      );
}

class UstawienieKierunku {
  const UstawienieKierunku({required this.kierunek, required this.skad, required this.dokad, required this.widoczny});

  final String kierunek;
  final String skad;
  final String dokad;
  final bool widoczny;

  Map<String, dynamic> doJson() => {'kierunek': kierunek, 'skad': skad, 'dokad': dokad, 'widoczny': widoczny};

  static UstawienieKierunku zJson(Map<String, dynamic> j) => UstawienieKierunku(
        kierunek: j['kierunek'] as String? ?? '',
        skad: j['skad'] as String? ?? '',
        dokad: j['dokad'] as String? ?? '',
        widoczny: j['widoczny'] as bool? ?? true,
      );
}

/// Kolumna ulubionej linii na liście „Moje linie”: kierunek i odcinek od–do (indeksy przystanków).
class KolumnaLinii {
  KolumnaLinii({required this.kierunek, required this.od, required this.doIndeksu, required this.widoczna});

  final KierunekLinii kierunek;
  int od;
  int doIndeksu;
  bool widoczna;

  String get id => kierunek.id;
  PrzystanekZTP get start => kierunek.przystanki[od];
  PrzystanekZTP get cel => kierunek.przystanki[doIndeksu];
  UstawienieKierunku get ustawienie => UstawienieKierunku(
      kierunek: kierunek.cel, skad: start.toString(), dokad: cel.toString(), widoczny: widoczna);

  static List<KolumnaLinii> przygotuj(UlubionaLinia u, LiniaZTP linia, Set<String> preferowane) {
    final pierwszy = linia.przystanekStartowy(preferowane);
    final kierunki = linia.kierunki.where((k) => k.przystanki.length >= 2).toList();
    final i = kierunki.indexWhere((k) => k.id == pierwszy?.kierunek.id);
    if (i > 0) kierunki.insert(0, kierunki.removeAt(i));
    final wynik = <KolumnaLinii>[];
    for (final k in kierunki.take(2)) {
      final slupki = k.przystanki;
      UstawienieKierunku? zapis;
      for (final z in u.kolumny ?? const <UstawienieKierunku>[]) {
        if (z.kierunek == k.cel) {
          zapis = z;
          break;
        }
      }
      final domyslnyStart = wynik.isNotEmpty ? wynik.first.cel.nazwa : pierwszy?.przystanek.nazwa;
      int? znajdzOd(bool Function(PrzystanekZTP) warunek) {
        for (var x = 0; x < slupki.length - 1; x++) {
          if (warunek(slupki[x])) return x;
        }
        return null;
      }

      final od = znajdzOd((p) => p.toString() == zapis?.skad) ?? znajdzOd((p) => p.nazwa == domyslnyStart) ?? 0;
      int? znajdzDo(bool Function(PrzystanekZTP) warunek) {
        for (var x = slupki.length - 1; x > od; x--) {
          if (warunek(slupki[x])) return x;
        }
        return null;
      }

      final doIndeksu = znajdzDo((p) => p.toString() == zapis?.dokad) ??
          (wynik.isNotEmpty ? znajdzDo((p) => p.nazwa == wynik.first.start.nazwa) : null) ??
          slupki.length - 1;
      wynik.add(KolumnaLinii(kierunek: k, od: od, doIndeksu: doIndeksu, widoczna: zapis?.widoczny ?? true));
    }
    if (wynik.isNotEmpty && !wynik.any((k) => k.widoczna)) wynik[0].widoczna = true;
    return wynik;
  }
}

/// Ulubione połączenie: z przystanku (nazwa, wszystkie słupki) do przystanku – np. „Dom → Uczelnia”.
class UlubionePolaczenie {
  UlubionePolaczenie({String? id, this.nazwa = '', required this.skad, required this.dokad, this.drugiStart})
      : id = id ?? nowyUuid();

  final String id;
  String nazwa; // nadana przez użytkownika, np. „Do pracy”; pusta = „skad → dokad”
  String skad; // nazwa przystanku (PrzystanekZTP.nazwa), np. "Rondo Mogilskie"
  String dokad; // nazwa przystanku docelowego
  String? drugiStart;

  List<String> get poczatki => [skad, if (drugiStart != null) drugiStart!];

  UlubionePolaczenie kopia() => UlubionePolaczenie(id: id, nazwa: nazwa, skad: skad, dokad: dokad, drugiStart: drugiStart);

  UlubionePolaczenie get powrot => UlubionePolaczenie(id: id, nazwa: nazwa, skad: dokad, dokad: skad);

  KierunekTrasy kierunek(List<RozkladZTP> rozklady) {
    final nazwy = poczatki.toSet();
    final start = <Wspolrzedna>[], cel = <Wspolrzedna>[];
    for (final r in rozklady) {
      for (final p in r.przystanki) {
        if (p.nazwa == dokad) {
          cel.add(p.polozenie);
        } else if (nazwy.contains(p.nazwa)) {
          start.add(p.polozenie);
        }
      }
    }
    return KierunekTrasy(start: start, cel: cel);
  }

  String get opisStartu => poczatki.join(' / ');
  String get tytul => nazwa.isEmpty ? '$opisStartu → $dokad' : nazwa;

  Map<String, dynamic> doJson() => {
        'id': id,
        'nazwa': nazwa,
        'skad': skad,
        'dokad': dokad,
        if (drugiStart != null) 'drugiStart': drugiStart,
      };

  static UlubionePolaczenie zJson(Map<String, dynamic> j) => UlubionePolaczenie(
        id: j['id'] as String?,
        nazwa: j['nazwa'] as String? ?? '',
        skad: j['skad'] as String? ?? '',
        dokad: j['dokad'] as String? ?? '',
        drugiStart: j['drugiStart'] as String?,
      );
}

/// Ustawienia powiadomień o utrudnieniach na ulubionych liniach.
class UstawieniaPowiadomien {
  UstawieniaPowiadomien({
    this.wlaczone = true,
    this.ciszaNocna = true,
    this.ciszaOd = 22,
    this.ciszaDo = 6,
    this.tylkoZweryfikowane = false,
    Set<String>? zrodla,
  }) : zrodla = zrodla ?? {for (final z in ZrodloZgloszenia.values) z.rawValue};

  bool wlaczone;
  bool ciszaNocna;
  int ciszaOd; // godzina
  int ciszaDo;
  bool tylkoZweryfikowane;
  Set<String> zrodla;

  UstawieniaPowiadomien kopia() => UstawieniaPowiadomien(
      wlaczone: wlaczone,
      ciszaNocna: ciszaNocna,
      ciszaOd: ciszaOd,
      ciszaDo: ciszaDo,
      tylkoZweryfikowane: tylkoZweryfikowane,
      zrodla: Set.of(zrodla));

  /// Czy o tej porze wolno powiadamiać.
  bool mozna(DateTime data) {
    if (!wlaczone) return false;
    if (!ciszaNocna) return true;
    final h = data.hour;
    return ciszaOd > ciszaDo ? !(h >= ciszaOd || h < ciszaDo) : !(h >= ciszaOd && h < ciszaDo);
  }

  Map<String, dynamic> doJson() => {
        'wlaczone': wlaczone,
        'ciszaNocna': ciszaNocna,
        'ciszaOd': ciszaOd,
        'ciszaDo': ciszaDo,
        'tylkoZweryfikowane': tylkoZweryfikowane,
        'zrodla': zrodla.toList(),
      };

  static UstawieniaPowiadomien zJson(Map<String, dynamic> j) => UstawieniaPowiadomien(
        wlaczone: j['wlaczone'] as bool? ?? true,
        ciszaNocna: j['ciszaNocna'] as bool? ?? true,
        ciszaOd: j['ciszaOd'] as int? ?? 22,
        ciszaDo: j['ciszaDo'] as int? ?? 6,
        tylkoZweryfikowane: j['tylkoZweryfikowane'] as bool? ?? false,
        zrodla: (j['zrodla'] as List?)?.cast<String>().toSet(),
      );
}

/// Magazyn ulubionych (ChangeNotifier – widoki odświeżają się same).
class Ulubione extends ChangeNotifier {
  Ulubione._();

  static final wspolne = Ulubione._();

  static const _klucz = 'ulubione.v1';
  static const _kluczObserwowane = 'linie.obserwowane';
  static const _kluczWyciszone = 'linie.wyciszone';
  static const _kluczKierunku = 'kierunek.v1.';

  SharedPreferences? _pamiec;

  List<UlubionaLinia> _linie = [];
  List<UlubionePolaczenie> _polaczenia = [];
  UstawieniaPowiadomien _powiadomienia = UstawieniaPowiadomien();
  Map<String, List<String>> _liniePolaczen = {};
  Set<String> _obserwowane = {};
  Set<String> _wyciszone = {};

  List<UlubionaLinia> get linie => List.unmodifiable(_linie);
  List<UlubionePolaczenie> get polaczenia => List.unmodifiable(_polaczenia);

  /// Połączenia, które teraz pokazujemy „z powrotem” (pozycja urządzenia jest bliżej celu).
  final Set<String> powroty = {};
  List<UlubionePolaczenie> get trasyNaTeraz => [for (final p in _polaczenia) powroty.contains(p.id) ? p.powrot : p];

  void ustawPowrot(String id, bool powrot) {
    final zmiana = powrot ? powroty.add(id) : powroty.remove(id);
    if (zmiana) notifyListeners();
  }

  UstawieniaPowiadomien get powiadomienia => _powiadomienia;
  set powiadomienia(UstawieniaPowiadomien u) {
    _powiadomienia = u;
    _zapisz();
  }

  /// Numery linii, o których powiadamiamy: ulubione linie + linie z ulubionych połączeń
  /// (te drugie uzupełnia widok połączenia przez `ustawLiniePolaczen`).
  Map<String, List<String>> get liniePolaczen => Map.unmodifiable(_liniePolaczen);
  Set<String> get obserwowane => Set.unmodifiable(_obserwowane);
  Set<String> get wyciszone => Set.unmodifiable(_wyciszone);

  Set<String> get automatyczne => {..._linie.map((l) => l.numer), for (final l in _liniePolaczen.values) ...l};

  Set<String> get linieDoPowiadomien => {...automatyczne, ..._obserwowane}.difference(_wyciszone);

  void obserwuj(String numer, bool wlacz) {
    if (wlacz) {
      _obserwowane.add(numer);
      _wyciszone.remove(numer);
    } else {
      _obserwowane.remove(numer);
      if (automatyczne.contains(numer)) _wyciszone.add(numer);
    }
    _pamiec?.setStringList(_kluczObserwowane, _obserwowane.toList());
    _pamiec?.setStringList(_kluczWyciszone, _wyciszone.toList());
    notifyListeners();
  }

  /// Wczytanie zapisanych ulubionych – raz, przy starcie aplikacji.
  Future<void> wczytaj() async {
    try {
      _pamiec ??= await SharedPreferences.getInstance();
      final p = _pamiec!;
      _obserwowane = (p.getStringList(_kluczObserwowane) ?? const []).toSet();
      _wyciszone = (p.getStringList(_kluczWyciszone) ?? const []).toSet();
      final tekst = p.getString(_klucz);
      if (tekst != null) {
        final j = jsonDecode(tekst) as Map<String, dynamic>;
        _linie = [for (final e in (j['linie'] as List? ?? const [])) UlubionaLinia.zJson(e as Map<String, dynamic>)];
        _polaczenia = [
          for (final e in (j['polaczenia'] as List? ?? const [])) UlubionePolaczenie.zJson(e as Map<String, dynamic>)
        ];
        if (j['powiadomienia'] is Map) {
          _powiadomienia = UstawieniaPowiadomien.zJson(j['powiadomienia'] as Map<String, dynamic>);
        }
        _liniePolaczen = {
          for (final e in ((j['liniePolaczen'] as Map?) ?? const {}).entries)
            e.key as String: (e.value as List).cast<String>()
        };
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Nie udało się wczytać ulubionych: $e');
    }
  }

  bool czyUlubiona(String numer) => _linie.any((l) => l.numer == numer);

  void przelacz(UlubionaLinia linia) {
    final i = _linie.indexWhere((l) => l.numer == linia.numer);
    if (i >= 0) {
      _linie.removeAt(i);
    } else {
      _linie.add(linia);
    }
    _linie.sort((a, b) {
      final x = int.tryParse(a.numer) ?? 1 << 30, y = int.tryParse(b.numer) ?? 1 << 30;
      return x != y ? x.compareTo(y) : a.numer.compareTo(b.numer);
    });
    _zapisz();
  }

  void ustawKolumny(List<KolumnaLinii> kolumny, String numer) {
    final i = _linie.indexWhere((l) => l.numer == numer);
    if (i < 0 || !kolumny.any((k) => k.widoczna)) return;
    _linie[i] = _linie[i].zKolumnami([for (final k in kolumny) k.ustawienie]);
    _zapisz();
  }

  void dodaj(UlubionePolaczenie p) {
    _polaczenia.add(p);
    _zapisz();
  }

  void zmien(UlubionePolaczenie p) {
    final i = _polaczenia.indexWhere((x) => x.id == p.id);
    if (i < 0) return;
    if (!listEquals(_polaczenia[i].poczatki, p.poczatki) || _polaczenia[i].dokad != p.dokad) {
      _liniePolaczen.remove(p.id);
    }
    _polaczenia[i] = p;
    _zapisz();
  }

  void usunPolaczenie(String id) {
    _pamiec?.remove('$_kluczKierunku$id');
    powroty.remove(id);
    _polaczenia.removeWhere((p) => p.id == id);
    _liniePolaczen.remove(id);
    _zapisz();
  }

  /// Przeniesienie jak w ReorderableListView (indeks docelowy liczony przed usunięciem).
  void przeniesPolaczenie(int z, int cel) {
    _przesun(_polaczenia, z, cel);
    _zapisz();
  }

  void przeniesLinie(int z, int cel) {
    _przesun(_linie, z, cel);
    _zapisz();
  }

  static void _przesun<T>(List<T> lista, int z, int cel) {
    if (z < 0 || z >= lista.length) return;
    final e = lista.removeAt(z);
    final docelowy = cel > z ? cel - 1 : cel;
    lista.insert(docelowy.clamp(0, lista.length), e);
  }

  /// Linie obsługujące połączenie (liczone z rozkładu) – do powiadomień.
  void ustawLiniePolaczen(String id, List<String> numery) {
    if (listEquals(_liniePolaczen[id], numery)) return;
    _liniePolaczen[id] = numery;
    _zapisz();
  }

  /// Kierunek połączenia zapamiętany z ostatniego pomiaru pozycji (jak `KierunekTrasy.wybierz` w Swifcie):
  /// nowy pomiar rozstrzyga, a bez niego obowiązuje zapis z ostatnich 3 godzin.
  bool? wybierzKierunek({
    required String id,
    required String trasa,
    required KierunekTrasy? kierunek,
    ({double szerokosc, double dlugosc, double dokladnosc, DateTime czas})? pomiar,
    DateTime? teraz,
  }) {
    final t = teraz ?? DateTime.now();
    final klucz = '$_kluczKierunku$id';
    Map<String, dynamic>? zapis;
    try {
      final tekst = _pamiec?.getString(klucz);
      if (tekst != null) zapis = jsonDecode(tekst) as Map<String, dynamic>;
    } catch (_) {}
    final data = DateTime.fromMillisecondsSinceEpoch((zapis?['data'] as int?) ?? 0);
    final zgodny = zapis?['trasa'] == trasa;
    if (pomiar != null && (!zgodny || pomiar.czas.isAfter(data))) {
      final wynik = kierunek?.powrot(
          szerokosc: pomiar.szerokosc,
          dlugosc: pomiar.dlugosc,
          dokladnosc: pomiar.dokladnosc,
          czasPomiaru: pomiar.czas,
          teraz: t);
      if (wynik != null) {
        _pamiec?.setString(
            klucz, jsonEncode({'data': pomiar.czas.millisecondsSinceEpoch, 'trasa': trasa, 'powrot': wynik}));
        return wynik;
      }
    }
    final wiek = t.difference(data).inSeconds;
    if (!zgodny || wiek < 0 || wiek > 10800) return null;
    return zapis?['powrot'] as bool?;
  }

  void _zapisz() {
    final j = {
      'linie': [for (final l in _linie) l.doJson()],
      'polaczenia': [for (final p in _polaczenia) p.doJson()],
      'powiadomienia': _powiadomienia.doJson(),
      'liniePolaczen': _liniePolaczen,
    };
    _pamiec?.setString(_klucz, jsonEncode(j));
    notifyListeners();
  }
}
