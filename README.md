# 🚋 Kraków na Trasie

## O co chodzi?

Stoisz na przystanku, tramwaju nie ma, nikt nic nie wie. Znasz to? No właśnie.

**Kraków na Trasie** to aplikacja, w której ludzie sami zgłaszają, co się dzieje
w komunikacji miejskiej w Krakowie: **awarie, wypadki, opóźnienia i objazdy**.
Ty widzisz to od razu i wiesz, czy czekać, czy iść na piechotę.

## Kto może z tego korzystać?

| Rola | Opis |
|---|---|
| 🚶 **Pasażer** | Wchodzisz bez konta („Przeglądaj bez logowania”) i masz menu z rozkładem jazdy, mapą pojazdów na żywo i tablicą alertów. |
| 📣 **Zgłaszający** | Zakładasz konto i możesz dodawać zgłoszenia, głosować i komentować. |
| 🚌 **Kierowca** | Zweryfikowane konto kierowcy. Oni wiedzą najlepiej, co jest na trasie, więc ich głos liczy się **za trzech**. |
| 🏅 **Ekspert** | Jak zdobędziesz wszystkie osiągnięcia, dostajesz ten status, a twój głos liczy się **podwójnie**. |

## Co można robić?

- ➕ **Dodawać zgłoszenia** – coś się stało? Wybierasz typ (awaria, wypadek, opóźnienie, objazd),
  zaznaczasz miejsce na mapie, dopisujesz parę słów i gotowe.
- 🗺️ **Przeglądać mapę** – wszystkie aktywne utrudnienia widać na mapie Krakowa, więc od razu wiesz,
  gdzie jest problem.
- 👍 **Głosować** – widzisz czyjeś zgłoszenie i potwierdzasz je („tak, stoi”) albo podważasz
  („nieprawda, już jeździ”). Dzięki temu bzdury szybko odpadają, a prawdziwe zgłoszenia są wyżej.
- 📈 **Zbierać reputację** – twoje zgłoszenia są potwierdzane przez innych? Rośnie ci reputacja.
  Wrzucasz fejki? No to spada.
- 🏆 **Zdobywać osiągnięcia** – pierwsze zgłoszenie, pięć zgłoszeń, aktywne głosowanie, bycie zaufanym…
  W „Moim koncie” widzisz pasek postępu i nagrody. Zbierzesz wszystko, to zostajesz Ekspertem.
- 🔔 **Dostawać powiadomienia i alerty** – ważne komunikaty i nowe utrudnienia wpadają do powiadomień
  i na tablicę alertów, więc nic cię nie ominie.
- 🚋 **Rozkład jazdy (dane ZTP Kraków)** – pole „Rozkład jazdy” na ekranie Start: wybierasz tramwaj albo
  autobus, numer linii i przystanek. Widzisz trasę na mapie (wybrany przystanek jest podświetlony), możesz
  zmienić kierunek jednym przyciskiem, a pod spodem masz najbliższe odjazdy („za 5 min”) i cały rozkład na dziś.
  Możesz też wybrać dowolny dzień i godzinę albo otworzyć pełną tabliczkę przystankową (dni robocze, soboty,
  niedziele). Dane to oficjalny rozkład GTFS z gtfs.ztp.krakow.pl, odświeżany raz na dobę.
- 🚌 **Pojazdy na żywo** – na mapie widać wszystkie tramwaje i autobusy ZTP: pozycje co 4 sekundy,
  a między nimi pojazdy jadą płynnie wzdłuż trasy. Opóźnienie liczone według przystanków (z pozycji GPS),
  pojazd z błędnym kursem jest dopasowywany po położeniu, a stojący na pętli nie dostaje fałszywego opóźnienia.
  Z daleka to kropki, po przybliżeniu numer linii. Opóźnione mają inny kolor i ikonę zegara (bursztyn 3–9 min,
  czerwień 10+ min) oraz „+X”. Pojazdy bez GPS też są – pozycja liczona z rozkładu i opóźnienia (przerywana
  ramka). Pozycje są przyciągane do trasy, więc pojazdy nie uciekają na boki. Stuknij pojazd, żeby zobaczyć
  jego trasę i opóźnienie – odcinek już przejechany jest wyblakły w białe paski, pozostały w pełnym kolorze.
  Na górze mapy wybierasz: Wszystko / Pojazdy / Utrudnienia. Po przybliżeniu widać przystanki – stuknięcie
  pokazuje najbliższe odjazdy wszystkich linii. Jak zgodzisz się na lokalizację, mapa sama przybliża się
  na Twoją okolicę.
- 🏠 **Ekran główny** – po zalogowaniu od razu widzisz najważniejsze rzeczy: ile jest teraz utrudnień
  i szybkie skróty do najczęściej używanych funkcji.

> Tyle. Wchodzisz, patrzysz, zgłaszasz, głosujesz.
> Im więcej osób korzysta, tym lepiej działa. **Miłego testowania!**

---

## Dla programistów

Utrudnienia w komunikacji miejskiej w Krakowie na żywo. To jest wersja **Flutter** aplikacji
z repozytorium [Krakow-na-Trasie-Swift](https://github.com/KrystianDlugosz/Krakow-na-Trasie-Swift) –
te same funkcje, ten sam model obiektowy i ta sama baza Supabase (skrypty SQL są w repo Swift, w folderze `sql/`).

### Pobranie gotowej aplikacji (.exe)

Po każdym pushu GitHub Actions buduje wersję na Windows:

1. Wejdź w **Releases** (prawa kolumna repozytorium) i pobierz `KrakowNaTrasie-Windows.zip`
   (albo: zakładka **Actions** → ostatni przebieg → artefakt `KrakowNaTrasie-Windows`).
2. Rozpakuj **cały** folder.
3. Uruchom `KrakowNaTrasie.exe` (pliki `.dll` i folder `data` muszą zostać obok exe).

**Błąd „Zły obraz” / 0xc0e90002:** to Windows *Inteligentna kontrola aplikacji* (Smart App Control),
która blokuje programy bez płatnego podpisu cyfrowego. Wtedy użyj wersji przeglądarkowej poniżej
albo wyłącz tę funkcję (Zabezpieczenia Windows → Kontrola aplikacji i przeglądarki).

### Wersja przeglądarkowa (bez instalacji)

Ta sama aplikacja działa w przeglądarce – Windows niczego nie blokuje.

- **GitHub Pages:** *Settings → Pages → Source: GitHub Actions* (na darmowym koncie repo musi być publiczne).
  Adres: `https://makskosciolek.github.io/KrakowNaTrasie---flutter/`
- **Bez Pages:** pobierz `KrakowNaTrasie-Web.zip` z Releases (wydania `web-…`), rozpakuj
  i przeciągnij folder na <https://app.netlify.com/drop> – dostaniesz link do udostępnienia.

### Feedback od testerów (wersja WWW)

Pod opisem aplikacji (obok telefonu) jest przycisk **Feedback** – formularz pojawia się z boku, w miejscu opisu
(na telefonie – na dole strony „O aplikacji”). Tester wybiera typ (**UI / Bug / Pomysł / Inny**),
wpisuje nazwę w skrócie i opis, opcjonalnie dodaje zdjęcie.

Przed pierwszym użyciem uruchom w Supabase (*SQL Editor*) skrypt `sql/04_feedback.sql` –
tworzy tabelę `feedback` (aplikacja może tylko dopisywać) i bucket `feedback` na zdjęcia.
Odczyt: *Table Editor → feedback* (kolumna `zdjecie_url` to link do zdjęcia).

Konta testowe (z `sql/03_konta_testowe.sql`):

| Login | Hasło | Rola |
|---|---|---|
| `kierowca` | `Kierowca123` | Kierowca (zweryfikowany, głos ×3) |
| `zglaszajacy` | `Zglaszajacy123` | Zgłaszający |

Pasażer = gość bez konta („Przeglądaj bez logowania”).

### Dane ZTP (rozkład i pojazdy na żywo)

Źródło: otwarte dane ZTP Kraków (<https://gtfs.ztp.krakow.pl>, licencja CC BY 4.0).

- **Wersja .exe** pobiera wszystko bezpośrednio z serwera ZTP (paczki rozkładu trzyma na dysku przez dobę).
- **Wersja WWW**: serwer ZTP nie pozwala przeglądarkom pobierać plików (brak nagłówków CORS), więc:
  - **rozkład** (`GTFS_KRK_T.zip`, `GTFS_KRK_A.zip`) GitHub Actions kopiuje na stronę przy każdym budowaniu
    i codziennie w nocy (folder `ztp/` obok aplikacji),
  - **pojazdy na żywo** idą przez funkcję **`ztp`** w Supabase – kod jest w
    [`supabase/functions/ztp/index.ts`](supabase/functions/ztp/index.ts). Wdrożenie w panelu Supabase:
    *Edge Functions → Deploy a new function → Via Editor*, nazwa **`ztp`**, wklej plik, *Deploy*,
    a w ustawieniach funkcji wyłącz *Verify JWT* (dane ZTP są publiczne). Bez tej funkcji rozkład działa,
    a mapa pokazuje komunikat zamiast pojazdów.

### Klucze Supabase

Klucze nie są w repozytorium (jak `Sekrety.swift` w wersji iOS).

- **GitHub Actions**: *Settings → Secrets and variables → Actions → New repository secret*:
  `SUPABASE_URL` (np. `https://xxxx.supabase.co`) i `SUPABASE_KEY` (klucz **publishable**, nigdy *secret*).
- **Lokalnie**: skopiuj `sekrety.example.json` do `sekrety.json` (jest w `.gitignore`) i wpisz klucze.

### Uruchamianie lokalnie

```bash
flutter create --platforms=windows --project-name krakow_na_trasie .   # tylko za pierwszym razem
flutter pub get
flutter run -d windows --dart-define-from-file=sekrety.json
```

Własny plik exe: `flutter build windows --release --dart-define-from-file=sekrety.json`
→ `build/windows/x64/runner/Release/`.

Wersja konsolowa (bez bazy, dane testowe w pamięci – odpowiednik `swift run`):

```bash
dart run bin/konsola.dart
```

### Co jest czym (Swift → Flutter)

| Swift | Flutter |
|---|---|
| `Model/*.swift` | `lib/model/*.dart` |
| `Baza/Baza.swift` (supabase-swift) | `lib/baza/baza.dart` (supabase_flutter) |
| `Widoki/StanAplikacji.swift` (`@Observable`) | `lib/widoki/stan_aplikacji.dart` (`ChangeNotifier`) |
| `Widoki/*View.swift` (SwiftUI) | `lib/widoki/*_view.dart` |
| MapKit | flutter_map + OpenStreetMap |
| CoreLocation / CLGeocoder | geolocator / OpenStreetMap Nominatim |
| `Konsola/*.swift` | `bin/konsola.dart`, `lib/konsola/*.dart` |
| `Model/RozkladJazdy.swift`, `Model/Mapa.swift` | `lib/model/rozklad_jazdy.dart`, `lib/model/mapa.dart` |
| `Baza/ZTP.swift`, `Baza/ZTPNaZywo.swift` | `lib/baza/ztp.dart`, `lib/baza/ztp_na_zywo.dart` |
| `Widoki/RozkladView.swift`, `PojazdyNaZywo.swift`, `GoscView.swift` | `lib/widoki/rozklad_view.dart`, `pojazdy_na_zywo.dart`, `gosc_view.dart` |
