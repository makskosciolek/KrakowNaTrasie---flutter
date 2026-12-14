// Udostępnianie zgłoszenia: krótki tekst (typ, linia, miejsce, godzina, potwierdzenia) do wklejenia w komunikatorze.
// W wersji Swift także karta-obrazek z mapą i systemowe „Udostępnij”; tu – kopiowanie tekstu do schowka.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model/enumy.dart';
import '../model/zgloszenie.dart';
import 'trasy_wspolne.dart';

class DaneUdostepnienia {
  DaneUdostepnienia(Zgloszenie z)
      : id = z.id,
        linia = z.linia,
        typNazwa = z.typ.nazwa,
        adres = z.adres,
        dodano = z.dataDodania,
        potwierdzenia = z.glosy.where((g) => g.typ == TypGlosu.potwierdzenie).length;

  final String id;
  final String linia;
  final String typNazwa;
  final String adres;
  final DateTime dodano;
  final int potwierdzenia;

  String get tekst {
    var szczegoly = 'dodano ${godzinaMinuta(dodano)}';
    if (potwierdzenia > 0) {
      szczegoly += ', potwierdzone przez $potwierdzenia ${odmiana(potwierdzenia, 'osobę', 'osoby', 'osób')}';
    }
    return '⚠️ $typNazwa – linia $linia, $adres ($szczegoly). Kraków na Trasie';
  }
}

/// Kopiuje tekst zgłoszenia do schowka i pokazuje potwierdzenie.
Future<void> udostepnijZgloszenie(BuildContext context, Zgloszenie z) async {
  await Clipboard.setData(ClipboardData(text: DaneUdostepnienia(z).tekst));
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Skopiowano opis zgłoszenia – wklej go w wiadomości.')));
  }
}

/// Przycisk „Udostępnij” w pasku tytułu szczegółów zgłoszenia.
class PrzyciskUdostepnijZgloszenie extends StatelessWidget {
  const PrzyciskUdostepnijZgloszenie({super.key, required this.zgloszenie});

  final Zgloszenie zgloszenie;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Udostępnij (kopiuj tekst)',
        icon: const Icon(Icons.ios_share),
        onPressed: () => udostepnijZgloszenie(context, zgloszenie),
      );
}
