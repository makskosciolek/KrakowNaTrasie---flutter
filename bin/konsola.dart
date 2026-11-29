// Punkt startowy – menu główne jak w content_view.dart, tylko w konsoli.
// Uruchom w terminalu (w głównym folderze repo) poleceniem:  dart run bin/konsola.dart

// ignore_for_file: avoid_print

import 'dart:io';

import 'package:krakow_na_trasie/konsola/dane_testowe.dart';
import 'package:krakow_na_trasie/konsola/moje_konto.dart';

void main() {
  if (Platform.isWindows) {
    // UTF-8 w konsoli Windows (polskie znaki)
    try {
      Process.runSync('chcp', ['65001'], runInShell: true);
    } catch (_) {}
  }

  final dane = DaneTestowe();

  print('=== Kraków na Trasie – wersja konsolowa ===');

  menu:
  while (true) {
    print('''

1 – Zaloguj się
2 – Załóż konto
0 – Wyjście''');

    final wybor = czytajLinie();
    if (wybor == null) break;

    switch (wybor.trim()) {
      case '1':
        logowanie(dane);
      case '2':
        rejestracja(dane);
      case '0':
        break menu;
      default:
        print('Nieznana opcja.');
    }
  }

  print('Do zobaczenia!');
}
