// Komputer (.exe): paczki ZIP w folderze pamięci podręcznej (Caches/ZTP),
// parsowanie w osobnym wątku (Isolate), żeby aplikacja nie zamarzała.

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../model/rozklad_jazdy.dart';
import 'ztp.dart';

Future<File> _plik(String nazwa) async {
  final katalog = Directory('${(await getApplicationCacheDirectory()).path}${Platform.pathSeparator}ZTP');
  return File('${katalog.path}${Platform.pathSeparator}$nazwa');
}

/// Paczka z dysku. `maksWiek` – tylko jeśli nie starsza niż tyle (null = dowolna).
Future<Uint8List?> wczytajZPamieci(String nazwa, {Duration? maksWiek}) async {
  try {
    final plik = await _plik(nazwa);
    if (!await plik.exists()) return null;
    if (maksWiek != null && DateTime.now().difference(await plik.lastModified()) >= maksWiek) return null;
    return await plik.readAsBytes();
  } catch (_) {
    return null;
  }
}

Future<void> zapiszWPamieci(String nazwa, Uint8List dane) async {
  try {
    final plik = await _plik(nazwa);
    await plik.parent.create(recursive: true);
    await plik.writeAsBytes(dane, flush: true);
  } catch (_) {}
}

Future<RozkladZTP> zbudujRozklad(Uint8List zip, RodzajPojazdu rodzaj) =>
    Isolate.run(() => RozkladZTP.zZipa(zip, rodzaj));
