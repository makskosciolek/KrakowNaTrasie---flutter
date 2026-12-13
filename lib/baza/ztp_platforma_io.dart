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

/// Ile czasu temu zapisano paczkę na dysku (null – nie ma jej).
Future<Duration?> wiekWPamieci(String nazwa) async {
  try {
    final plik = await _plik(nazwa);
    if (!await plik.exists()) return null;
    return DateTime.now().difference(await plik.lastModified());
  } catch (_) {
    return null;
  }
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

/// Zapis paczki (najpierw do pliku tymczasowego – jak `.atomic` w Swifcie). false – nie udało się.
Future<bool> zapiszWPamieci(String nazwa, Uint8List dane) async {
  try {
    final plik = await _plik(nazwa);
    await plik.parent.create(recursive: true);
    final tymczasowy = File('${plik.path}.tmp');
    await tymczasowy.writeAsBytes(dane, flush: true);
    await tymczasowy.rename(plik.path);
    return true;
  } catch (_) {
    return false;
  }
}

/// Znacznik wersji zapisanej paczki (Last-Modified / ETag z serwera) – obok paczki.
Future<String?> wczytajZnacznik(String nazwa) async {
  try {
    final plik = await _plik('$nazwa.znacznik');
    return await plik.exists() ? await plik.readAsString() : null;
  } catch (_) {
    return null;
  }
}

Future<void> zapiszZnacznik(String nazwa, String? znacznik) async {
  try {
    final plik = await _plik('$nazwa.znacznik');
    if (znacznik == null) {
      if (await plik.exists()) await plik.delete();
    } else {
      await plik.parent.create(recursive: true);
      await plik.writeAsString(znacznik, flush: true);
    }
  } catch (_) {}
}

Future<RozkladZTP> zbudujRozklad(Uint8List zip, RodzajPojazdu rodzaj) =>
    Isolate.run(() => RozkladZTP.zZipa(zip, rodzaj));
