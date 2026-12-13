// Przeglądarka: paczki trzyma pamięć podręczna przeglądarki (zwykły HTTP),
// parsowanie co chwilę oddaje sterowanie, żeby strona nie zamarzła.

import 'dart:typed_data';

import '../model/rozklad_jazdy.dart';
import 'ztp.dart';

Future<Duration?> wiekWPamieci(String nazwa) async => null;

Future<Uint8List?> wczytajZPamieci(String nazwa, {Duration? maksWiek}) async => null;

/// Przeglądarka nie zapisuje paczki – zwracamy true, żeby zapamiętać znacznik wersji (w pamięci strony).
Future<bool> zapiszWPamieci(String nazwa, Uint8List dane) async => true;

final Map<String, String?> _znaczniki = {};

Future<String?> wczytajZnacznik(String nazwa) async => _znaczniki[nazwa];

Future<void> zapiszZnacznik(String nazwa, String? znacznik) async => _znaczniki[nazwa] = znacznik;

Future<RozkladZTP> zbudujRozklad(Uint8List zip, RodzajPojazdu rodzaj) =>
    RozkladZTP.zZipa(zip, rodzaj, odpocznij: () => Future<void>.delayed(Duration.zero));
