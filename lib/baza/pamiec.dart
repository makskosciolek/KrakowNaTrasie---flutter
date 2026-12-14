// Ustawienia zapisane na urządzeniu (odpowiednik UserDefaults / @AppStorage) – wczytywane raz przy starcie,
// potem dostępne od razu (bez czekania) w całej aplikacji.

import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

abstract final class Pamiec {
  static SharedPreferences? _p;

  static Future<void> przygotuj() async {
    try {
      _p ??= await SharedPreferences.getInstance();
    } catch (_) {}
  }

  static String? tekst(String klucz) => _p?.getString(klucz);
  static int? liczba(String klucz) => _p?.getInt(klucz);
  static bool? flaga(String klucz) => _p?.getBool(klucz);

  static void ustawTekst(String klucz, String? wartosc) =>
      wartosc == null ? _p?.remove(klucz) : _p?.setString(klucz, wartosc);
  static void ustawLiczbe(String klucz, int wartosc) => _p?.setInt(klucz, wartosc);
  static void ustawFlage(String klucz, bool wartosc) => _p?.setBool(klucz, wartosc);
  static void usun(String klucz) => _p?.remove(klucz);
}

/// Otwiera stronę albo mapę w przeglądarce / domyślnej aplikacji.
Future<void> otworzLink(String adres) async {
  try {
    await launchUrl(Uri.parse(adres), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Trasa piesza do punktu (Google Maps w przeglądarce – w miejsce Apple Maps).
Future<void> trasaPiesza(double szerokosc, double dlugosc) => otworzLink(
    'https://www.google.com/maps/dir/?api=1&destination=$szerokosc,$dlugosc&travelmode=walking');
