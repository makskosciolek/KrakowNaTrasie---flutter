// Przeglądarka: paczki trzyma pamięć podręczna przeglądarki (zwykły HTTP),
// parsowanie co chwilę oddaje sterowanie, żeby strona nie zamarzła.

import 'dart:typed_data';

import '../model/rozklad_jazdy.dart';
import 'ztp.dart';

Future<Uint8List?> wczytajZPamieci(String nazwa, {Duration? maksWiek}) async => null;

Future<void> zapiszWPamieci(String nazwa, Uint8List dane) async {}

Future<RozkladZTP> zbudujRozklad(Uint8List zip, RodzajPojazdu rodzaj) =>
    RozkladZTP.zZipa(zip, rodzaj, odpocznij: () => Future<void>.delayed(Duration.zero));
