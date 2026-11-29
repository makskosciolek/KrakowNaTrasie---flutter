// Klucze Supabase – NIE są w repozytorium (jak Sekrety.swift w wersji iOS).
//
// Podaje się je przy uruchamianiu / budowaniu:
//   flutter run --dart-define-from-file=sekrety.json
//   flutter build windows --dart-define-from-file=sekrety.json
//
// sekrety.json (w .gitignore):
//   { "SUPABASE_URL": "https://xxxx.supabase.co", "SUPABASE_KEY": "sb_publishable_..." }
//
// W GitHub Actions wartości pochodzą z sekretów repozytorium SUPABASE_URL i SUPABASE_KEY.
// Używaj tylko klucza *publishable* (anon), nigdy *secret*.

class Sekrety {
  static const supabaseURL = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY');

  static bool get ustawione => supabaseURL.isNotEmpty && supabaseKey.isNotEmpty;
}
