// Planer podróży z przesiadkami (jak w Jakdojade) dla ulubionych połączeń „skąd → dokąd”.
//
// Algorytm: rRAPTOR (Round-bAsed Public Transit Optimized Router, wersja „range”):
// • runda k = podróże z co najwyżej k przejazdami (max 3, czyli 2 przesiadki);
// • w każdej rundzie przeglądamy trasy (kursy o identycznym ciągu przystanków), na które da się wsiąść
//   na przystankach poprawionych w poprzedniej rundzie, a potem przejścia piesze;
// • zapytanie „range”: liczymy kolejno dla każdej godziny odjazdu z przystanku początkowego w oknie
//   (od najpóźniejszej), etykiety zostają między przebiegami – wynik to zbiór podróży optymalnych w sensie
//   Pareto (później odjazd × wcześniej przyjazd × mniej przejazdów).
//
// Sieć łączy tramwaje i autobusy (osobne paczki GTFS z osobną numeracją przystanków):
// • część stała (przystanki obu paczek, przejścia piesze, wzorce tras) – raz na wersję rozkładu;
// • część okna (kursy z prawdziwymi godzinami na najbliższe ~7 h, z wczorajszymi kursami po północy) –
//   budowana leniwie i przebudowywana, gdy okno się zestarzeje albo zmieni się rozkład.
//
// Zasady przesiadek: ten sam słupek – min. 1 min; inny słupek tej samej nazwy (do 1 km) albo dowolny
// słupek do 400 m w linii prostej – czas dojścia = odległość × 1,3 / 1,25 m/s (w górę do pełnych minut),
// min. 2 min. Między przejazdami najwyżej jedno przejście; na początku i na końcu bez dojścia
// (start = dowolny słupek o nazwie „skąd”, cel = dowolny słupek o nazwie „dokąd”).
//
// W wersji Flutter liczy się w wątku głównym (rozkład jest za duży, żeby kopiować go do osobnego isolate);
// przed liczeniem oddajemy jedną klatkę, żeby ekran zdążył pokazać „Szukam połączeń…”.

import 'dart:math' as math;
import 'dart:typed_data';

import '../model/rozklad_jazdy.dart';
import 'ztp.dart';

class PlanerPodrozy {
  PlanerPodrozy._();

  static final wspolny = PlanerPodrozy._();

  // MARK: Parametry

  static const maksPrzejazdow = 3;

  /// Przesiadka między dowolnymi słupkami – do tylu metrów w linii prostej.
  static const promienPrzesiadki = 400.0;

  /// Słupki o tej samej nazwie łączymy przejściem do tylu metrów (dalej to zwykle inna miejscowość).
  static const promienTejSamejNazwy = 1000.0;
  static const wspolczynnikDrogi = 1.3;
  static const predkoscPieszo = 1.25; // m/s
  static const przesiadkaTenSamSlupek = 1; // min
  static const przesiadkaMinimalna = 2; // min

  /// Domyślne okno odjazdów (minuty od teraz); gdy w nim nic nie ma (noc) – szukamy w dłuższym.
  static const oknoOdjazdow = 90;
  static const oknoRozszerzone = 240;

  /// Okno sieci: kursy na tyle minut od zbudowania; po `swiezoscSieci` minutach budujemy od nowa.
  static const dlugoscSieci = 420;
  static const swiezoscSieci = 45;

  SiecStala? _stala;
  SiecOkna? _okno;

  // MARK: Zapytania

  /// Podróże z `skad` do `dokad` odjeżdżające w ciągu `okno` minut od `teraz` (zbiór Pareto, posortowany
  /// po odjeździe). Gdy w oknie nic nie ma, szuka w oknie rozszerzonym (noc).
  /// `pomijaneLinie` – numery linii, do których nie wsiadamy (np. trasa omijająca linię z awarią).
  List<PodrozZTP> podroze(
    List<RozkladZTP> rozklady,
    String skad,
    String dokad,
    DateTime teraz, {
    int okno = oknoOdjazdow,
    Set<RodzajPojazdu>? rodzaje,
    Set<String> pomijaneLinie = const {},
    String? glownyStart,
  }) {
    if (skad == dokad || rozklady.isEmpty) return const [];
    final r = rodzaje ?? RodzajPojazdu.values.toSet();
    final wynik = _szukaj(rozklady, skad, dokad, teraz, okno, r, pomijaneLinie, glownyStart);
    if (glownyStart == null && wynik.isEmpty && okno < oknoRozszerzone) {
      return _szukaj(rozklady, skad, dokad, teraz, oknoRozszerzone, r, pomijaneLinie, glownyStart);
    }
    return wynik;
  }

  /// To samo „w tle”: najpierw oddajemy klatkę ekranowi, potem liczymy.
  static Future<List<PodrozZTP>> podrozeAsync(
    List<RozkladZTP> rozklady,
    String skad,
    String dokad,
    DateTime teraz, {
    int okno = oknoOdjazdow,
    Set<RodzajPojazdu>? rodzaje,
    Set<String> pomijaneLinie = const {},
    String? glownyStart,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    return wspolny.podroze(rozklady, skad, dokad, teraz,
        okno: okno, rodzaje: rodzaje, pomijaneLinie: pomijaneLinie, glownyStart: glownyStart);
  }

  List<PodrozZTP> _szukaj(List<RozkladZTP> rozklady, String skad, String dokad, DateTime teraz, int okno,
      Set<RodzajPojazdu> rodzaje, Set<String> pomijaneLinie, String? glownyStart) {
    final s = siec(rozklady, teraz, potrzebneMinuty: okno + 150);
    return s.szukaj(skad, dokad, teraz, okno, rodzaje, pomijaneLinie, glownyStart);
  }

  /// Sieć dla chwili `teraz` – z pamięci albo zbudowana od nowa.
  SiecOkna siec(List<RozkladZTP> rozklady, DateTime teraz, {int potrzebneMinuty = 240}) {
    final posortowane = RozkladZTP.tramwajePierwsze(rozklady);
    SiecStala stala;
    final s = _stala;
    if (s != null && s.zgodna(posortowane)) {
      stala = s;
    } else {
      stala = SiecStala(posortowane);
      _stala = stala;
      _okno = null;
    }
    final o = _okno;
    if (o != null && identical(o.stala, stala)) {
      final m = o.minuty(teraz);
      if (m >= o.poczatek && m <= o.poczatek + swiezoscSieci && m + potrzebneMinuty <= o.koniec) return o;
    }
    final nowe = SiecOkna(stala, teraz, math.max(dlugoscSieci, potrzebneMinuty + swiezoscSieci));
    _okno = nowe;
    return nowe;
  }

  // MARK: Pomocnicze

  /// Odległość w metrach (przybliżenie równoodległościowe – na obszarze miasta błąd jest pomijalny).
  static double odleglosc(Wspolrzedna a, Wspolrzedna b) {
    final kx = 111320 * math.cos((a.szerokosc + b.szerokosc) / 2 * math.pi / 180), ky = 110540.0;
    final dx = (b.dlugosc - a.dlugosc) * kx, dy = (b.szerokosc - a.szerokosc) * ky;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Minuty przejścia między różnymi słupkami (droga = 1,3 × linia prosta, 1,25 m/s, min. 2 min).
  static int minutyPrzejscia(double metry) =>
      math.max(przesiadkaMinimalna, (metry * wspolczynnikDrogi / predkoscPieszo / 60).ceil());
}

// MARK: - Część stała sieci (na wersję rozkładu)

class SiecStala {
  SiecStala(this.rozklady) {
    final przes = <int>[];
    final p = <PrzystanekZTP>[];
    for (final r in rozklady) {
      przes.add(p.length);
      p.addAll(r.przystankiPoNumerze);
    }
    przesuniecia = przes;
    przystanki = p;
    final liczba = p.length;

    final numer = <String, int>{};
    final naz = Int32List(liczba);
    final slupkiNazwy = <List<int>>[];
    for (var i = 0; i < liczba; i++) {
      final n = numer.putIfAbsent(p[i].nazwa, () {
        slupkiNazwy.add(<int>[]);
        return slupkiNazwy.length - 1;
      });
      naz[i] = n;
      slupkiNazwy[n].add(i);
    }
    nazwa = naz;
    numerNazwy = numer;

    // Przejścia: siatka ~550 m, sprawdzamy sąsiednie komórki; plus słupki tej samej nazwy do 1 km.
    final sasiedziCel = List.generate(liczba, (_) => <int>[]);
    final sasiedziMin = List.generate(liczba, (_) => <int>[]);
    const komorkaSzer = 0.005, komorkaDl = 0.008;
    int kluczKomorki(int a, int b) => a * 100000 + b;
    final siatka = <int, List<int>>{};
    for (var i = 0; i < liczba; i++) {
      final w = p[i].polozenie;
      if (w.szerokosc == 0) continue;
      siatka
          .putIfAbsent(kluczKomorki((w.szerokosc / komorkaSzer).floor(), (w.dlugosc / komorkaDl).floor()), () => [])
          .add(i);
    }
    for (var i = 0; i < liczba; i++) {
      final w = p[i].polozenie;
      if (w.szerokosc == 0) continue;
      final a = (w.szerokosc / komorkaSzer).floor(), b = (w.dlugosc / komorkaDl).floor();
      final dodane = <int>{};
      for (var da = -1; da <= 1; da++) {
        for (var db = -1; db <= 1; db++) {
          for (final j in siatka[kluczKomorki(a + da, b + db)] ?? const <int>[]) {
            if (j == i) continue;
            final d = PlanerPodrozy.odleglosc(w, p[j].polozenie);
            final tenSam = naz[j] == naz[i];
            if (d <= PlanerPodrozy.promienPrzesiadki || (tenSam && d <= PlanerPodrozy.promienTejSamejNazwy)) {
              dodane.add(j);
              sasiedziCel[i].add(j);
              sasiedziMin[i].add(PlanerPodrozy.minutyPrzejscia(d));
            }
          }
        }
      }
      // ta sama nazwa dalej niż sąsiednie komórki siatki (do 1 km)
      for (final j in slupkiNazwy[naz[i]]) {
        if (j == i || dodane.contains(j)) continue;
        final q = p[j].polozenie;
        if (q.szerokosc == 0) continue;
        final d = PlanerPodrozy.odleglosc(w, q);
        if (d <= PlanerPodrozy.promienTejSamejNazwy) {
          sasiedziCel[i].add(j);
          sasiedziMin[i].add(PlanerPodrozy.minutyPrzejscia(d));
        }
      }
    }
    final start = Int32List(liczba + 1);
    final cel = <int>[], minuty = <int>[];
    for (var s = 0; s < liczba; s++) {
      cel.addAll(sasiedziCel[s]);
      minuty.addAll(sasiedziMin[s]);
      start[s + 1] = cel.length;
    }
    pieszoStart = start;
    pieszoCel = Int32List.fromList(cel);
    pieszoMinuty = Int32List.fromList(minuty);

    // Wzorce tras: kursy o identycznym ciągu (globalnych) przystanków.
    // Klucz ciągu: przystanki jako znaki tekstu (szybkie porównanie i haszowanie).
    final numerWzorca = <String, int>{};
    final wz = <Int32List>[];
    final paczka = <int>[];
    final wk = <Int32List>[];
    for (var f = 0; f < rozklady.length; f++) {
      final r = rozklady[f];
      final p0 = przes[f];
      final plany = r.planKursu;
      final wkf = Int32List(plany.length)..fillRange(0, plany.length, -1);
      for (var k = 0; k < plany.length; k++) {
        final ciag = <int>[];
        for (final w in plany[k]) {
          if (planMinuty(w) >= 0) ciag.add(p0 + planPrzystanek(w));
        }
        if (ciag.length < 2) continue;
        final klucz = String.fromCharCodes(ciag);
        final n = numerWzorca[klucz];
        if (n != null) {
          wkf[k] = n;
        } else {
          numerWzorca[klucz] = wz.length;
          wkf[k] = wz.length;
          wz.add(Int32List.fromList(ciag));
          paczka.add(f);
        }
      }
      wk.add(wkf);
    }
    wzorzecKursu = wk;
    wzorce = wz;
    paczkaWzorca = paczka;
  }

  final List<RozkladZTP> rozklady;

  /// Pierwszy globalny numer przystanku każdej paczki.
  late final List<int> przesuniecia;
  late final List<PrzystanekZTP> przystanki;

  /// Numer nazwy przystanku (ten sam dla słupków o tej samej nazwie w obu paczkach).
  late final Int32List nazwa;
  late final Map<String, int> numerNazwy;

  /// Przejścia piesze (CSR): z przystanku s do pieszoCel[pieszoStart[s]..<pieszoStart[s+1]].
  late final Int32List pieszoStart;
  late final Int32List pieszoCel;
  late final Int32List pieszoMinuty;

  /// Wzorzec (ciąg przystanków) każdego kursu każdej paczki; -1 = kurs bez co najmniej 2 postojów.
  late final List<Int32List> wzorzecKursu;
  late final List<Int32List> wzorce;
  late final List<int> paczkaWzorca;

  int get liczbaPrzystankow => przystanki.length;

  bool zgodna(List<RozkladZTP> inne) {
    if (inne.length != rozklady.length) return false;
    for (var i = 0; i < inne.length; i++) {
      if (!identical(inne[i], rozklady[i])) return false;
    }
    return true;
  }
}

// MARK: - Sieć w oknie czasu (kursy z godzinami)

class SiecOkna {
  SiecOkna(this.stala, DateTime teraz, int minut) {
    final p = RozkladZTP.poczatekDnia(teraz);
    polnoc = p;
    poczatek = teraz.difference(p).inSeconds ~/ 60;
    koniec = poczatek + minut;

    // Kursy w oknie, pogrupowane po wzorcu: (kurs, przesunięcie dnia w minutach, start).
    final kursyWzorca = List.generate(stala.wzorce.length, (_) => <({int kurs, int przes, int start})>[]);
    for (var f = 0; f < stala.rozklady.length; f++) {
      final r = stala.rozklady[f];
      for (var dni = -1; dni <= 1; dni++) {
        final dzien = RozkladZTP.dodajDni(p, dni);
        final przes = (dzien.difference(p).inSeconds / 60).round();
        if (przes > koniec || przes + 48 * 60 < poczatek) continue;
        final aktywne = r.aktywneSerwisy(dzien);
        final wk = stala.wzorzecKursu[f];
        final plany = r.planKursu;
        final serwisy = r.serwisKursu;
        for (var kurs = 0; kurs < plany.length; kurs++) {
          if (wk[kurs] < 0 || !aktywne.contains(serwisy[kurs])) continue;
          int? pierwszy, ostatni;
          for (final w in plany[kurs]) {
            final m = planMinuty(w);
            if (m < 0) continue;
            pierwszy ??= m;
            ostatni = m;
          }
          if (pierwszy == null || ostatni == null) continue;
          if (przes + pierwszy > koniec || przes + ostatni < poczatek) continue;
          kursyWzorca[wk[kurs]].add((kurs: kurs, przes: przes, start: przes + pierwszy));
        }
      }
    }

    final tPrzystStart = <int>[0], tPrzyst = <int>[];
    final tKursyStart = <int>[0], tCzasyStart = <int>[];
    final cz = <int>[], paczkaT = <int>[], nrKursu = <int>[];

    for (var w = 0; w < kursyWzorca.length; w++) {
      final lista = kursyWzorca[w];
      if (lista.isEmpty) continue;
      final f = stala.paczkaWzorca[w];
      final r = stala.rozklady[f];
      final ciag = stala.wzorce[w];
      final n = ciag.length;
      lista.sort((a, b) => a.start.compareTo(b.start));
      // godziny każdego kursu (minuty od `polnoc`) w kolejności odjazdu z pierwszego przystanku
      final kursy = <({int kurs, List<int> czasy})>[];
      for (final e in lista) {
        final c = <int>[];
        for (final x in r.planKursu[e.kurs]) {
          final m = planMinuty(x);
          if (m >= 0) c.add(e.przes + m);
        }
        // godziny w kursie nie mogą maleć (dla pewności – dane bywają nieidealne)
        for (var j = 1; j < c.length; j++) {
          if (c[j] < c[j - 1]) c[j] = c[j - 1];
        }
        kursy.add((kurs: e.kurs, czasy: c));
      }
      // podział na trasy bez wyprzedzania: kurs trafia do pierwszej trasy, której ostatni kurs
      // jest na każdym przystanku nie później
      final podtrasy = <List<int>>[];
      for (var i = 0; i < kursy.length; i++) {
        final kc = kursy[i].czasy;
        var dodany = false;
        for (final tr in podtrasy) {
          final ostatni = kursy[tr.last].czasy;
          var pasuje = true;
          for (var j = 0; j < n; j++) {
            if (ostatni[j] > kc[j]) {
              pasuje = false;
              break;
            }
          }
          if (pasuje) {
            tr.add(i);
            dodany = true;
            break;
          }
        }
        if (!dodany) podtrasy.add([i]);
      }
      for (final tr in podtrasy) {
        tPrzyst.addAll(ciag);
        tPrzystStart.add(tPrzyst.length);
        tCzasyStart.add(cz.length);
        for (final i in tr) {
          cz.addAll(kursy[i].czasy);
          nrKursu.add(kursy[i].kurs);
        }
        tKursyStart.add(nrKursu.length);
        paczkaT.add(f);
      }
    }

    // przystanek → (trasa, pozycja)
    final liczbaS = stala.liczbaPrzystankow;
    final licznik = Int32List(liczbaS + 1);
    final liczbaR = paczkaT.length;
    for (var t = 0; t < liczbaR; t++) {
      for (var j = tPrzystStart[t]; j < tPrzystStart[t + 1] - 1; j++) {
        licznik[tPrzyst[j] + 1] += 1;
      }
    }
    for (var s = 0; s < liczbaS; s++) {
      licznik[s + 1] += licznik[s];
    }
    final wolne = Int32List.fromList(licznik);
    final pTrasa = Int32List(licznik[liczbaS]);
    final pPozycja = Int32List(licznik[liczbaS]);
    for (var t = 0; t < liczbaR; t++) {
      final a = tPrzystStart[t];
      for (var j = a; j < tPrzystStart[t + 1] - 1; j++) {
        final s = tPrzyst[j];
        pTrasa[wolne[s]] = t;
        pPozycja[wolne[s]] = j - a;
        wolne[s] += 1;
      }
    }

    trasaPrzystankiStart = Int32List.fromList(tPrzystStart);
    trasaPrzystanki = Int32List.fromList(tPrzyst);
    trasaKursyStart = Int32List.fromList(tKursyStart);
    trasaCzasyStart = Int32List.fromList(tCzasyStart);
    czasy = Int32List.fromList(cz);
    paczkaTrasy = Uint8List.fromList(paczkaT);
    numerKursu = Int32List.fromList(nrKursu);
    przystanekTrasyStart = licznik;
    przystanekTrasa = pTrasa;
    przystanekPozycja = pPozycja;
  }

  final SiecStala stala;

  /// Północ dnia, od której liczymy minuty (czas lokalny).
  late final DateTime polnoc;

  /// Okno w minutach od `polnoc`.
  late final int poczatek;
  late final int koniec;

  // Trasy RAPTOR: kursy jednego wzorca bez wyprzedzania (posortowane – na każdym przystanku kolejno).
  late final Int32List trasaPrzystankiStart; // R+1 → trasaPrzystanki
  late final Int32List trasaPrzystanki;
  late final Int32List trasaKursyStart; // R+1 → numerKursu
  late final Int32List trasaCzasyStart; // R → czasy (kurs × długość trasy)
  late final Int32List czasy; // minuty od `polnoc`
  late final Uint8List paczkaTrasy;
  late final Int32List numerKursu; // numer kursu w swojej paczce (RozkladZTP.planKursu)
  // Przystanek → trasy (CSR): które trasy i na której pozycji (bez ostatniej – tam się nie wsiada).
  late final Int32List przystanekTrasyStart;
  late final Int32List przystanekTrasa;
  late final Int32List przystanekPozycja;

  int get liczbaTras => paczkaTrasy.length;

  int minuty(DateTime data) => (data.difference(polnoc).inSeconds / 60).floor();
  DateTime data(int minuty) => polnoc.add(Duration(minutes: minuty));

  // MARK: rRAPTOR

  static const _brak = 0x3fffffff;

  /// Numer linii kursu `i` trasy `t`.
  String _numerLinii(int t, int i) {
    final r = stala.rozklady[paczkaTrasy[t]];
    final k = numerKursu[trasaKursyStart[t] + i];
    return r.numerKierunku[r.kierunekKursu[k]];
  }

  /// Zbiór Pareto podróży z `skad` do `dokad` z odjazdem w [teraz, teraz + okno] minut.
  /// Do kursów linii z `pomijaneLinie` nie wsiadamy (trasa nie może z nich korzystać).
  List<PodrozZTP> szukaj(String skad, String dokad, DateTime terazData, int okno, Set<RodzajPojazdu> rodzaje,
      [Set<String> pomijaneLinie = const {}, String? glownyStart]) {
    final nSkad = stala.numerNazwy[skad], nDokad = stala.numerNazwy[dokad];
    if (skad == dokad || nSkad == null || nDokad == null) return const [];
    final liczbaS = stala.liczbaPrzystankow, kMax = PlanerPodrozy.maksPrzejazdow, liczbaR = liczbaTras;
    const brak = _brak;
    final nazwa = stala.nazwa;
    final poczatki = <int>[];
    final jestStart = List<bool>.filled(liczbaS, false);
    final jestCel = List<bool>.filled(liczbaS, false);
    final cele = <int>[];
    for (var s = 0; s < liczbaS; s++) {
      if (nazwa[s] == nSkad) {
        poczatki.add(s);
        jestStart[s] = true;
      }
      if (nazwa[s] == nDokad) {
        jestCel[s] = true;
        cele.add(s);
      }
    }
    final dozwolona = [for (final r in stala.rozklady) rodzaje.contains(r.rodzaj)];
    // kursy pominiętych linii (indeks jak w numerKursu); null = żadna linia nie jest pomijana
    List<bool>? pominietyKurs;
    if (pomijaneLinie.isNotEmpty) {
      final pk = List<bool>.filled(numerKursu.length, false);
      for (var t = 0; t < liczbaR; t++) {
        final k0 = trasaKursyStart[t];
        for (var i = 0; i < trasaKursyStart[t + 1] - k0; i++) {
          if (pomijaneLinie.contains(_numerLinii(t, i))) pk[k0 + i] = true;
        }
      }
      pominietyKurs = pk;
    }
    final teraz = minuty(terazData);
    final doMinuty = teraz + okno;

    // godziny odjazdu z przystanków początkowych w oknie (od najpóźniejszej)
    // Na drugim starcie pomijamy wspólne trasy przed optymalizacją,
    // żeby szybszy wspólny kurs nie przesłonił niezależnej alternatywy.
    final wspolneTrasy = <int>{};
    final numerGlownego = glownyStart == null ? null : stala.numerNazwy[glownyStart];
    if (numerGlownego != null) {
      for (var s = 0; s < liczbaS; s++) {
        if (nazwa[s] != numerGlownego) continue;
        for (var e = przystanekTrasyStart[s]; e < przystanekTrasyStart[s + 1]; e++) {
          wspolneTrasy.add(przystanekTrasa[e]);
        }
      }
    }
    final godziny = <int>{};
    for (final o in poczatki) {
      for (var e = przystanekTrasyStart[o]; e < przystanekTrasyStart[o + 1]; e++) {
        final t = przystanekTrasa[e], j = przystanekPozycja[e];
        if (wspolneTrasy.contains(t) || !dozwolona[paczkaTrasy[t]]) continue;
        final n = trasaPrzystankiStart[t + 1] - trasaPrzystankiStart[t];
        final c0 = trasaCzasyStart[t], k0 = trasaKursyStart[t];
        for (var i = 0; i < trasaKursyStart[t + 1] - k0; i++) {
          if (pominietyKurs != null && pominietyKurs[k0 + i]) continue;
          final c = czasy[c0 + i * n + j];
          if (c >= teraz && c <= doMinuty) godziny.add(c);
        }
      }
    }
    if (godziny.isEmpty || cele.isEmpty) return const [];

    // etykiety: runda k, przystanek s → indeks k*S+s
    final rozmiar = (kMax + 1) * liczbaS;
    final przyjazd = Int32List(rozmiar)..fillRange(0, rozmiar, brak); // przyjazd pojazdem
    final wsiadanie = Int32List(rozmiar)..fillRange(0, rozmiar, brak); // gotowość do wsiadania (po przesiadce)
    final rodzicTrasa = Int32List(rozmiar)..fillRange(0, rozmiar, -1);
    final rodzicKurs = Int32List(rozmiar)..fillRange(0, rozmiar, -1);
    final rodzicWsiadl = Int32List(rozmiar)..fillRange(0, rozmiar, -1);
    final rodzicPozycja = Int32List(rozmiar)..fillRange(0, rozmiar, -1);
    final rodzicPieszo = Int32List(rozmiar)..fillRange(0, rozmiar, -1); // skąd przyszliśmy do wsiadania
    final najlepszyCel = Int32List(kMax + 1)..fillRange(0, kMax + 1, brak);

    var oznaczone = <int>[]; // przystanki z poprawionym `wsiadanie` w poprzedniej rundzie
    final czyOznaczony = List<bool>.filled(liczbaS, false);
    final poprawione = <int>[]; // przystanki z poprawionym `przyjazd` w tej rundzie
    final czyPoprawiony = List<bool>.filled(liczbaS, false);
    const nieustawiona = 0x7fffffff;
    final pierwszaPozycja = Int32List(liczbaR)..fillRange(0, liczbaR, nieustawiona);
    final trasyDoPrzejrzenia = <int>[];

    final znalezione = <PodrozZTP>[];
    final posortowaneGodziny = godziny.toList()..sort((a, b) => b.compareTo(a));

    for (final godzina in posortowaneGodziny) {
      oznaczone.clear();
      for (final o in poczatki) {
        if (godzina < wsiadanie[o]) {
          wsiadanie[o] = godzina;
          rodzicPieszo[o] = -1;
          oznaczone.add(o);
        }
      }
      final poprawionyCel = List<bool>.filled(kMax + 1, false);

      for (var k = 1; k <= kMax; k++) {
        // granica z celu: przyjazd musi być lepszy niż najlepszy znany z ≤ k przejazdami
        var granicaCelu = brak;
        for (var j = 1; j <= k; j++) {
          granicaCelu = math.min(granicaCelu, najlepszyCel[j]);
        }

        // trasy przez oznaczone przystanki (od najwcześniejszej pozycji)
        for (final p in oznaczone) {
          czyOznaczony[p] = false;
          for (var e = przystanekTrasyStart[p]; e < przystanekTrasyStart[p + 1]; e++) {
            final t = przystanekTrasa[e];
            if (!dozwolona[paczkaTrasy[t]]) continue;
            if (k == 1 && wspolneTrasy.contains(t)) continue;
            final j = przystanekPozycja[e];
            if (pierwszaPozycja[t] == nieustawiona) trasyDoPrzejrzenia.add(t);
            if (j < pierwszaPozycja[t]) pierwszaPozycja[t] = j;
          }
        }
        oznaczone = <int>[];

        final kS = k * liczbaS, poprzS = (k - 1) * liczbaS;
        // pierwszy przejazd musi odjechać w oknie – inaczej podróż spoza okna (odrzucana na końcu)
        // zasłoniłaby etykietami wcześniejsze podróże z tym samym przyjazdem
        final ostatniOdjazd = k == 1 ? doMinuty : brak;
        for (final t in trasyDoPrzejrzenia) {
          final a = trasaPrzystankiStart[t], n = trasaPrzystankiStart[t + 1] - a;
          final c0 = trasaCzasyStart[t];
          final liczbaKursow = trasaKursyStart[t + 1] - trasaKursyStart[t];
          var kurs = -1, wsiadl = -1;
          for (var j = pierwszaPozycja[t]; j < n; j++) {
            final s = trasaPrzystanki[a + j];
            if (kurs >= 0) {
              final c = czasy[c0 + kurs * n + j];
              // lepiej niż z ≤ k przejazdami na tym przystanku i niż w celu
              var granica = granicaCelu;
              for (var i = 1; i <= k; i++) {
                granica = math.min(granica, przyjazd[i * liczbaS + s]);
              }
              if (c < granica && nazwa[s] != nazwa[trasaPrzystanki[a + wsiadl]]) {
                przyjazd[kS + s] = c;
                rodzicTrasa[kS + s] = t;
                rodzicKurs[kS + s] = kurs;
                rodzicWsiadl[kS + s] = wsiadl;
                rodzicPozycja[kS + s] = j;
                if (!czyPoprawiony[s]) {
                  czyPoprawiony[s] = true;
                  poprawione.add(s);
                }
                if (jestCel[s] && c < najlepszyCel[k]) {
                  najlepszyCel[k] = c;
                  poprawionyCel[k] = true;
                  granicaCelu = math.min(granicaCelu, c);
                }
              }
            }
            // wsiadamy (albo łapiemy wcześniejszy kurs) – nie na ostatnim przystanku i nie w celu
            final b = wsiadanie[poprzS + s];
            if (b >= brak || j >= n - 1 || jestCel[s]) continue;
            if (kurs >= 0 && b > czasy[c0 + kurs * n + j]) continue;
            // najwcześniejszy kurs z godziną ≥ b (trasa bez wyprzedzania → wyszukiwanie binarne)
            final granicaKursow = kurs >= 0 ? kurs : liczbaKursow;
            var lo = 0, hi = granicaKursow;
            while (lo < hi) {
              final m = (lo + hi) >> 1;
              if (czasy[c0 + m * n + j] >= b) {
                hi = m;
              } else {
                lo = m + 1;
              }
            }
            // kursy pominiętych linii przeskakujemy – następny kurs trasy i tak odjeżdża nie wcześniej
            if (pominietyKurs != null) {
              final k0 = trasaKursyStart[t];
              while (lo < granicaKursow && pominietyKurs[k0 + lo]) {
                lo += 1;
              }
            }
            if (lo < liczbaKursow &&
                (kurs < 0 || lo < kurs) &&
                czasy[c0 + lo * n + j] >= b &&
                czasy[c0 + lo * n + j] <= ostatniOdjazd) {
              kurs = lo;
              wsiadl = j;
            }
          }
          pierwszaPozycja[t] = nieustawiona;
        }
        trasyDoPrzejrzenia.clear();

        // przesiadki (w ostatniej rundzie niepotrzebne – nie ma już kolejnego przejazdu)
        if (k < kMax) {
          var granicaDalej = brak;
          for (var j = 1; j <= k + 1; j++) {
            granicaDalej = math.min(granicaDalej, najlepszyCel[j]);
          }
          void popraw(int q, int czas, int z) {
            // nie przesiadamy się na przystanku „dokąd” (już jesteśmy) ani „skąd” (powrót na start)
            if (jestCel[q] || jestStart[q] || czas >= granicaDalej) return;
            for (var i = 0; i <= k; i++) {
              if (wsiadanie[i * liczbaS + q] <= czas) return;
            }
            wsiadanie[kS + q] = czas;
            rodzicPieszo[kS + q] = z;
            if (!czyOznaczony[q]) {
              czyOznaczony[q] = true;
              oznaczone.add(q);
            }
          }

          for (final s in poprawione) {
            final c = przyjazd[kS + s];
            popraw(s, c + PlanerPodrozy.przesiadkaTenSamSlupek, s);
            for (var e = stala.pieszoStart[s]; e < stala.pieszoStart[s + 1]; e++) {
              popraw(stala.pieszoCel[e], c + stala.pieszoMinuty[e], s);
            }
          }
        }
        for (final s in poprawione) {
          czyPoprawiony[s] = false;
        }
        poprawione.clear();
        if (oznaczone.isEmpty && k < kMax) break;
      }
      for (final p in oznaczone) {
        czyOznaczony[p] = false;
      }
      oznaczone = <int>[];

      // podróże poprawione w tym przebiegu
      for (var k = 1; k <= kMax; k++) {
        if (!poprawionyCel[k]) continue;
        var d = cele.first;
        for (final c in cele) {
          if (przyjazd[k * liczbaS + c] < przyjazd[k * liczbaS + d]) d = c;
        }
        if (przyjazd[k * liczbaS + d] != najlepszyCel[k]) continue;
        znalezione.add(_odtworz(d, k, liczbaS, rodzicTrasa, rodzicKurs, rodzicWsiadl, rodzicPozycja, rodzicPieszo));
      }
    }

    final odChwili = data(teraz), doChwili = data(doMinuty);
    return PodrozZTP.wybierzNajlepsze(
        znalezione.where((p) => !p.odjazd.isBefore(odChwili) && !p.odjazd.isAfter(doChwili)).toList());
  }

  /// Podróż z etykiet: od celu wstecz po rodzicach (przejazd ← wsiadanie ← przejście ← przejazd…).
  PodrozZTP _odtworz(int cel, int runda, int liczbaS, Int32List rodzicTrasa, Int32List rodzicKurs,
      Int32List rodzicWsiadl, Int32List rodzicPozycja, Int32List rodzicPieszo) {
    final odcinki = <OdcinekPodrozy>[];
    var s = cel, k = runda;
    while (k > 0) {
      final i = k * liczbaS + s;
      final t = rodzicTrasa[i];
      final przejazd = _odcinekPrzejazdu(t, rodzicKurs[i], rodzicWsiadl[i], rodzicPozycja[i]);
      odcinki.insert(0, OdcinekPrzejazd(przejazd));
      final p = trasaPrzystanki[trasaPrzystankiStart[t] + rodzicWsiadl[i]];
      k -= 1;
      if (k <= 0) break;
      final z = rodzicPieszo[k * liczbaS + p];
      if (z != p) {
        final a = stala.przystanki[z], b = stala.przystanki[p];
        final metry = PlanerPodrozy.odleglosc(a.polozenie, b.polozenie);
        odcinki.insert(
            0,
            OdcinekPrzejscie(PrzejscieOdcinek(
                skad: a, dokad: b, metry: metry.round(), minuty: PlanerPodrozy.minutyPrzejscia(metry))));
      }
      s = z;
    }
    return PodrozZTP(odcinki);
  }

  PrzejazdOdcinek _odcinekPrzejazdu(int t, int kurs, int od, int do_) {
    final f = paczkaTrasy[t];
    final r = stala.rozklady[f];
    final k = numerKursu[trasaKursyStart[t] + kurs];
    final kierunek = r.kierunekKursu[k];
    final a = trasaPrzystankiStart[t], n = trasaPrzystankiStart[t + 1] - a;
    final c0 = trasaCzasyStart[t] + kurs * n;
    final p = stala.przystanki;
    return PrzejazdOdcinek(
      kurs: r.idKursow[k],
      numerLinii: r.numerKierunku[kierunek],
      rodzaj: r.rodzaj,
      cel: r.cele[r.celKursu[k]],
      kierunekId: r.idKierunkow[kierunek],
      skad: p[trasaPrzystanki[a + od]],
      dokad: p[trasaPrzystanki[a + do_]],
      odjazd: data(czasy[c0 + od]),
      przyjazd: data(czasy[c0 + do_]),
      posrednie: [
        for (var j = od + 1; j < do_; j++)
          () {
            final q = p[trasaPrzystanki[a + j]];
            return PostojPosredni(
                polozenie: q.polozenie, nazwa: q.nazwa, numerSlupka: q.numerSlupka, czas: data(czasy[c0 + j]));
          }()
      ],
    );
  }
}
