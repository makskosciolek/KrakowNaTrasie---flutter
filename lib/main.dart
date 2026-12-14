import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'baza/baza.dart';
import 'baza/pamiec.dart';
import 'baza/sekrety.dart';
import 'baza/ztp.dart';
import 'model/rozklad_jazdy.dart';
import 'model/ulubione.dart';
import 'widoki/content_view.dart';
import 'widoki/kolory.dart';
import 'widoki/ramka_telefonu.dart';
import 'widoki/stan_aplikacji.dart';
import 'widoki/wspolne.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Połączenie z Supabase (klucze w baza/sekrety.dart, podawane przy budowaniu).
  if (!Sekrety.ustawione) {
    debugPrint('UWAGA: brak SUPABASE_URL / SUPABASE_KEY – uruchom z --dart-define-from-file=sekrety.json');
  }
  try {
    await Supabase.initialize(
      url: Sekrety.ustawione ? Sekrety.supabaseURL : 'https://brak-konfiguracji.supabase.co',
      anonKey: Sekrety.ustawione ? Sekrety.supabaseKey : 'brak-klucza',
    );
  } catch (e) {
    debugPrint('Nie udało się połączyć z Supabase: $e');
  }
  // profil z poprzedniego uruchomienia – zalogowany widzi aplikację od razu, bez ekranu logowania
  await BazaUzytkownikow.przygotujPamiec();
  // ulubione linie i połączenia zapisane na urządzeniu (ekran Start, „Trasy”)
  await Ulubione.wspolne.wczytaj();
  await Pamiec.przygotuj(); // bilety, parkowanie, ustawienia

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _stan = StanAplikacji();

  @override
  void initState() {
    super.initState();
    _stan.przywrocSesje(); // zostań zalogowany po restarcie
    // rozkład ZTP pobiera się od razu w tle – po wejściu w „Rozkład jazdy” jest już gotowy.
    // (W przeglądarce dopiero po wejściu w rozkład lub mapę – parsowanie autobusów
    // trwa tam dłużej i spowolniłoby ekran startowy.)
    if (!kIsWeb) {
      // tramwaje i autobusy równolegle – mała paczka tramwajów nie czeka na 20 MB autobusów
      for (final rodzaj in RodzajPojazdu.values) {
        BazaZTP.rozklad(rodzaj).then((_) {}, onError: (_) {});
      }
    }
  }

  @override
  void dispose() {
    _stan.dispose();
    super.dispose();
  }

  ThemeData _motyw(Brightness jasnosc) {
    final marka = Kolory.markaDla(jasnosc); // kolor przycisków, ikon i linków w całej aplikacji
    final schemat = ColorScheme.fromSeed(seedColor: marka, brightness: jasnosc).copyWith(
      primary: marka,
      onPrimary: Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: jasnosc,
      colorScheme: schemat,
      scaffoldBackgroundColor: Kolory.tloAplikacjiDla(jasnosc),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StanScope(
      stan: _stan,
      child: MaterialApp(
        title: 'Kraków na Trasie',
        debugShowCheckedModeBanner: false,
        theme: _motyw(Brightness.light),
        darkTheme: _motyw(Brightness.dark),
        themeMode: ThemeMode.system,
        scrollBehavior: const ZachowaniePrzewijania(),
        locale: const Locale('pl', 'PL'),
        supportedLocales: const [Locale('pl', 'PL')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // w przeglądarce: cała aplikacja w ramce telefonu na środku strony
        builder: (context, child) => RamkaTelefonu(child: child ?? const SizedBox.shrink()),
        home: const ContentView(),
      ),
    );
  }
}
