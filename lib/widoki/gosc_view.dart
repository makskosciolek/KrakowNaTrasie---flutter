import 'package:flutter/material.dart';

import 'podpowiedzi.dart';

import 'kolory.dart';
import 'logowanie_view.dart';
import 'mapa_view.dart';
import 'rejestracja_view.dart';
import 'rozklad_view.dart';
import 'tablica_alertow_view.dart';
import 'wspolne.dart';

/// Menu dla gościa (bez konta = Pasażer): rozkład jazdy, mapa z pojazdami na żywo
/// i tablica alertów. Zgłaszać i głosować można dopiero po zalogowaniu.
class GoscView extends StatelessWidget {
  const GoscView({super.key});

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'ekran_startowy', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context, tytul: 'Kraków na Trasie'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Cześć, pasażerze!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('Przeglądasz bez konta – rozkłady, mapa i alerty są dostępne dla wszystkich.',
              style: TextStyle(fontSize: 15, color: Kolory.drugorzedny(context))),
          const SizedBox(height: 20),
          _pozycja(context, 'Rozkład jazdy', 'Tramwaje i autobusy ZTP – odjazdy, trasy, tabliczki', Icons.tram,
              KoloryZTP.tramwaj(context), (_) => const RozkladView()),
          const SizedBox(height: 14),
          _pozycja(context, 'Mapa na żywo', 'Gdzie teraz jest tramwaj i autobus, kto się spóźnia', Icons.map,
              KoloryZTP.autobus(context), (_) => const MapaView()),
          const SizedBox(height: 14),
          _pozycja(context, 'Tablica alertów', 'Awarie, wypadki, opóźnienia i objazdy zgłoszone przez pasażerów',
              Icons.view_list, KoloryZTP.opoznienie(context), (_) => const TablicaAlertowView()),
          const SizedBox(height: 24),
          _zachetaDoKonta(context),
        ],
      ),
    );
  }

  Widget _pozycja(BuildContext context, String tytul, String opis, IconData ikona, Color kolor, WidgetBuilder cel) {
    final id = tytul.startsWith('Rozkład') ? 'rozklad' : (tytul.startsWith('Mapa') ? 'mapa' : 'alerty');
    return Podpowiedz(id: id, child: _pozycjaTresc(context, tytul, opis, ikona, kolor, cel));
  }

  Widget _pozycjaTresc(BuildContext context, String tytul, String opis, IconData ikona, Color kolor, WidgetBuilder cel) {
    return Container(
      decoration: BoxDecoration(
        color: Kolory.tloKarty(context),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => przejdz(context, cel),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: kolor, borderRadius: BorderRadius.circular(14)),
                  child: Icon(ikona, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tytul, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(opis,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context))),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 20, color: Kolory.drugorzedny(context).withValues(alpha: 0.6)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Karta zachęty: konto daje zgłaszanie, głosowanie i osiągnięcia.
  Widget _zachetaDoKonta(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Kolory.markaCiemny, Kolory.markaGradient],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.feedback, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text('Widzisz utrudnienie?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
            ],
          ),
          const SizedBox(height: 12),
          Text('Załóż konto, żeby dodawać zgłoszenia, potwierdzać cudze i zdobywać osiągnięcia.',
              style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Kolory.markaCiemny,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => przejdz(context, (_) => const LogowanieView()),
                  child: const Text('Zaloguj się', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.7), width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => przejdz(context, (_) => const RejestracjaView()),
                  child: const Text('Załóż konto', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
