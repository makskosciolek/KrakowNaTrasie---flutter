import 'package:flutter/material.dart';

import 'podpowiedzi.dart';

import '../baza/baza.dart';
import '../model/enumy.dart';
import '../model/rozklad_jazdy.dart';
import '../model/uzytkownicy.dart';
import '../model/zgloszenie.dart';
import 'konto_view.dart';
import 'kolory.dart';
import 'nowe_zgloszenie_view.dart';
import 'rozklad_view.dart';
import 'stan_aplikacji.dart';
import 'tablica_alertow_view.dart';
import 'wspolne.dart';

/// Ekran główny po zalogowaniu (wg projektu w Figmie „04 Ekran główny”):
/// powitanie, podsumowanie aktywnych utrudnień, skróty i wylogowanie.
class ZalogowanyView extends StatefulWidget {
  const ZalogowanyView({super.key, required this.uzytkownik});

  final Uzytkownik uzytkownik;

  @override
  State<ZalogowanyView> createState() => _ZalogowanyViewState();
}

class _ZalogowanyViewState extends State<ZalogowanyView> {
  // Zgłoszenia z bazy – do podsumowania na karcie.
  List<Zgloszenie> _zgloszenia = [];
  bool _ladowanie = true;
  String? _blad;

  /// Tylko te, które jeszcze nie wygasły.
  List<Zgloszenie> get _aktywne => _zgloszenia.where((z) => z.jestAktywne).toList();

  @override
  void initState() {
    super.initState();
    _pobierz(); // przy wejściu na ekran
  }

  Future<void> _pobierz() async {
    if (!_ladowanie) setState(() => _ladowanie = true);
    try {
      final wynik = await BazaZgloszen.pobierzWszystkie();
      if (!mounted) return;
      setState(() {
        _zgloszenia = wynik;
        _blad = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _blad = komunikatBledu(error)); // z baza.dart
    } finally {
      if (mounted) setState(() => _ladowanie = false);
    }
  }

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'ekran_start', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    final uzytkownik = widget.uzytkownik;
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context, tytul: 'Kraków na Trasie'),
      body: RefreshIndicator(
        onRefresh: _pobierz, // przeciągnij w dół = odśwież
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _naglowek(context, uzytkownik),
            const SizedBox(height: 20),
            _podsumowanie(context),
            const SizedBox(height: 20),
            _poleRozkladu(context),
            const SizedBox(height: 20),
            const Text('Na skróty', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            _skroty(context, uzytkownik),

            // Powiadomienia – ukryte na czas prezentacji. Żeby włączyć, odkomentuj.
            // ListTile(
            //   leading: const Icon(Icons.notifications_none),
            //   title: Text('Powiadomienia (${StanScope.of(context).liczbaNieprzeczytanych})'),
            //   onTap: () => przejdz(context, (_) => const PowiadomieniaView()),
            // ),

            // Wylogowanie przeniesione na dół ekranu „Moje konto”.
          ],
        ),
      ),
    );
  }

  // MARK: - Nagłówek

  Widget _naglowek(BuildContext context, Uzytkownik uzytkownik) {
    final marka = Kolory.marka(context);
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: marka, shape: BoxShape.circle),
          child: Text(
            uzytkownik.login.isEmpty ? '' : String.fromCharCode(uzytkownik.login.runes.first).toUpperCase(),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cześć,', style: TextStyle(fontSize: 15, color: Kolory.drugorzedny(context))),
              const SizedBox(height: 2),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(uzytkownik.login,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  if (uzytkownik.jestZweryfikowany) Icon(Icons.verified, size: 20, color: marka),
                  OdznakiOsiagniec(uzytkownik: uzytkownik),
                ],
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: marka.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(uzytkownik.etykietaRoli(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: marka)),
        ),
      ],
    );
  }

  // MARK: - Karta z podsumowaniem

  Widget _podsumowanie(BuildContext context) {
    final aktywne = _aktywne;
    Widget kafelTypu(TypUtrudnienia typ) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(typ.ikona, size: 18, color: Colors.white),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('${aktywne.where((z) => z.typ == typ).length}',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(typ.nazwa,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.8))),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

    final typy = TypUtrudnienia.values;
    return GestureDetector(
      onTap: () => przejdz(context, (_) => const TablicaAlertowView()),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Kolory.markaCiemny, Kolory.markaGradient],
            ),
            boxShadow: [
              BoxShadow(
                color: Kolory.markaCiemny.withValues(alpha: 0.25),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Opacity(
                      opacity: 0.75,
                      child: const Text('TERAZ W KRAKOWIE',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                              color: Colors.white)),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                                color: Kolory.zielony, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          const Text('Na żywo',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_ladowanie && _zgloszenia.isEmpty)
                  const SizedBox(
                    height: 52,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      ),
                    ),
                  )
                else
                  Text('${aktywne.length}',
                      style: const TextStyle(
                          fontSize: 44, fontWeight: FontWeight.w900, color: Colors.white, height: 1.15)),
                const SizedBox(height: 2),
                Text(_blad ?? 'aktywnych utrudnień na trasach',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w500, color: Colors.white)),
                const SizedBox(height: 16),

                // 4 typy → siatka 2×2
                Row(
                  children: [
                    Expanded(child: kafelTypu(typy[0])),
                    const SizedBox(width: 8),
                    Expanded(child: kafelTypu(typy[1])),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: kafelTypu(typy[2])),
                    const SizedBox(width: 8),
                    Expanded(child: kafelTypu(typy[3])),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // MARK: - Rozkład jazdy

  /// Pole „Rozkład jazdy” (dane ZTP) – na razie tutaj zamiast zakładki w dolnym pasku.
  Widget _poleRozkladu(BuildContext context) => Podpowiedz(id: 'rozklad', child: _poleRozkladuTresc(context));

  Widget _poleRozkladuTresc(BuildContext context) {
    Widget ikonaPojazdu(IconData ikona, Color kolor) => Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: kolor,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: Kolory.tloKarty(context), width: 2),
          ),
          child: Icon(ikona, color: Colors.white, size: 22),
        );

    return Container(
      decoration: BoxDecoration(
        color: Kolory.tloKarty(context),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => przejdz(context, (_) => const RozkladView()),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox(
                  width: 80,
                  height: 44,
                  child: Stack(children: [
                    ikonaPojazdu(RodzajPojazdu.tramwaj.ikona, KoloryZTP.tramwaj(context)),
                    Positioned(left: 36, child: ikonaPojazdu(RodzajPojazdu.autobus.ikona, KoloryZTP.autobus(context))),
                  ]),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Rozkład jazdy', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('Tramwaje i autobusy ZTP – odjazdy, trasy na mapie',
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

  // MARK: - Skróty

  Widget _skroty(BuildContext context, Uzytkownik uzytkownik) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Podpowiedz(id: 'alerty', child: _kafel(context, 'Tablica alertów', Icons.view_list_outlined, Kolory.marka(context),
                () => przejdz(context, (_) => const TablicaAlertowView()))),
          ),

          // Zgłaszać może tylko Zgłaszający / Kierowca.
          if (uzytkownik.mozeZglaszac()) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Podpowiedz(id: 'nowe_zgloszenie', child: _kafel(context, 'Nowe zgłoszenie', Icons.add, Kolory.akcent(context),
                  () => pokazArkusz(context, (_) => NoweZgloszenieView(poDodaniu: _pobierz)))),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: Podpowiedz(id: 'konto', child: _kafel(
                context,
                'Moje konto',
                Icons.person,
                Kolory.zloto(context),
                () => przejdz(
                    context,
                    (c) => KontoView(
                        uzytkownik: StanScope.of(c).zalogowany ?? widget.uzytkownik)))),
          ),
        ],
      ),
    );
  }

  Widget _kafel(BuildContext context, String tytul, IconData ikona, Color kolor, VoidCallback akcja) {
    return Container(
      decoration: BoxDecoration(
        color: Kolory.tloKarty(context),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: akcja,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: kolor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(ikona, size: 22, color: kolor),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36, // .lineLimit(2, reservesSpace: true)
                  child: Text(
                    tytul,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
