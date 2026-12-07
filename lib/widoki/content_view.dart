import 'package:flutter/material.dart';

import 'podpowiedzi.dart';

import '../model/przypadki.dart';
import 'glowny_view.dart';
import 'kolory.dart';
import 'logowanie_view.dart';
import 'rejestracja_view.dart';
import 'stan_aplikacji.dart';
import 'gosc_view.dart';
import 'wspolne.dart';

/// Menu główne – odpowiednik pętli `while True` z main.py.
class ContentView extends StatelessWidget {
  const ContentView({super.key});

  @override
  Widget build(BuildContext context) {
    final uzytkownik = StanScope.of(context).zalogowany;
    if (uzytkownik != null) {
      return GlownyView(key: const ValueKey('glowny'), uzytkownik: uzytkownik); // zakładki + dolny pasek
    }
    return StosNawigacji(key: const ValueKey('start'), ekran: (_) => const EkranStartowy());
  }
}

/// Ekran startowy (logo, logowanie, rejestracja, przeglądanie bez konta).
class EkranStartowy extends StatefulWidget {
  const EkranStartowy({super.key});

  @override
  State<EkranStartowy> createState() => _EkranStartowyState();
}

class _EkranStartowyState extends State<EkranStartowy> {
  @override
  void initState() {
    super.initState();
    przypadkiEnumy();
    przypadkiPowiadomienia();
    przypadkiUzytkownicy();
    przypadkiZgloszenia();
  }

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'ekran_startowy', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _tlo(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Spacer(),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(36),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(36),
                      child: Image.asset('assets/obrazy/logo_biale.png',
                          width: 160, height: 160, fit: BoxFit.contain),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Kraków na Trasie',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Utrudnienia w komunikacji miejskiej na żywo',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85)),
                  ),
                  const Spacer(),

                  if (StanScope.of(context).sprawdzanieSesji)
                    // Sprawdzamy zapisaną sesję – nie pokazujemy przycisków logowania, żeby nie mignęły
                    const SizedBox(
                      height: 160,
                      child: Center(child: CircularProgressIndicator(color: Colors.white)),
                    )
                  else ...[
                    // Logowanie i rejestracja
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white, // biały przycisk, granatowy napis
                          foregroundColor: Kolory.markaCiemny,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => przejdz(context, (_) => const LogowanieView()),
                        child: const Text('Zaloguj się',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => przejdz(context, (_) => const RejestracjaView()),
                        child: const Text('Załóż konto', style: TextStyle(fontSize: 17)),
                      ),
                    ),

                    // Bez logowania = Pasażer: menu z rozkładem, mapą na żywo i tablicą alertów
                    const SizedBox(height: 16),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      onPressed: () => przejdz(context, (_) => const GoscView()),
                      child: const Text('Przeglądaj bez logowania',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // MARK: - Tło ekranu startowego

  /// Zdjęcie Rynku (assets: tlo_startowe) + przyciemnienie u dołu, żeby przyciski były czytelne.
  Widget _tlo() {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Kolory.markaCiemny), // gdyby zdjęcia nie było
        Image.asset('assets/obrazy/tlo_startowe.jpg',
            fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.center,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black.withValues(alpha: 0.65)],
            ),
          ),
        ),
      ],
    );
  }
}
