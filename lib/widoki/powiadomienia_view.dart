import 'package:flutter/material.dart';

import '../model/formatowanie_daty.dart';
import 'kolory.dart';
import 'stan_aplikacji.dart';
import 'wspolne.dart';

/// Lista powiadomień zalogowanego użytkownika (UC12), pobierana z bazy.
/// (Na ekranie głównym link jest ukryty na czas prezentacji – jak w wersji Swift.)
class PowiadomieniaView extends StatelessWidget {
  const PowiadomieniaView({super.key});

  @override
  Widget build(BuildContext context) {
    final stan = StanScope.of(context);
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(
        context,
        tytul: 'Powiadomienia',
        akcje: [
          if (stan.liczbaNieprzeczytanych > 0)
            TextButton(
              onPressed: () => stan.oznaczWszystkieJakoPrzeczytane(),
              child: const Text('Przeczytane'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: stan.odswiezPowiadomienia, // przeciągnij w dół = odśwież
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 16),
          children: [
            if (stan.powiadomienia.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: PustyWidok(
                  tytul: 'Brak powiadomień',
                  ikona: Icons.notifications_off,
                  opis: 'Tu pojawią się informacje o Twoich zgłoszeniach.',
                ),
              )
            else
              SekcjaListy(children: [
                for (final p in stan.powiadomienia)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // kropka = nieprzeczytane
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: p.przeczytane ? Colors.transparent : Kolory.akcent(context),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.tresc,
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight:
                                        p.przeczytane ? FontWeight.normal : FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text(wzglednie(p.data),
                                style:
                                    TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
                          ],
                        ),
                      ),
                    ],
                  ),
              ]),
          ],
        ),
      ),
    );
  }
}
