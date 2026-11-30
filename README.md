# 🚋 Kraków na Trasie

## O co chodzi?

Stoisz na przystanku, tramwaju nie ma, nikt nic nie wie. Znasz to? No właśnie.

**Kraków na Trasie** to aplikacja, w której ludzie sami zgłaszają, co się dzieje
w komunikacji miejskiej w Krakowie: **awarie, wypadki, opóźnienia i objazdy**.
Ty widzisz to od razu i wiesz, czy czekać, czy iść na piechotę.

## Kto może z tego korzystać?

| Rola | Opis |
|---|---|
| 🚶 **Pasażer** | Wchodzisz bez konta („Przeglądaj bez logowania”) i po prostu patrzysz, co się dzieje. |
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

Konta testowe (z `sql/03_konta_testowe.sql`):

| Login | Hasło | Rola |
|---|---|---|
| `kierowca` | `Kierowca123` | Kierowca (zweryfikowany, głos ×3) |
| `zglaszajacy` | `Zglaszajacy123` | Zgłaszający |

Pasażer = gość bez konta („Przeglądaj bez logowania”).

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
