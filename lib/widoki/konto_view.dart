//
//  konto_view.dart
//  Kraków na Trasie (Flutter) – przepisane z KontoView.swift.
//
//  Ekran "Moje konto" po zalogowaniu: rozwijane sekcje z danymi konta,
//  liczbą zgłoszeń i aktywnością użytkownika.
//

import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import 'podpowiedzi.dart';

import '../baza/baza.dart';
import '../model/enumy.dart';
import '../model/formatowanie_daty.dart';
import '../model/osiagniecia.dart';
import '../model/uzytkownicy.dart';
import 'kolory.dart';
import 'stan_aplikacji.dart';
import 'profil_konta.dart';
import 'szczegoly_zgloszenia_view.dart';
import 'ustawienia_powiadomien_view.dart';
import 'wspolne.dart';
import '../model/zgloszenie.dart';

// Dane pobiera BazaKonta (baza.dart), statystyki liczy model.

// MARK: - Widok konta

class KontoView extends StatefulWidget {
  const KontoView({super.key, required this.uzytkownik});

  final Uzytkownik uzytkownik;

  @override
  State<KontoView> createState() => _KontoViewState();
}

class _KontoViewState extends State<KontoView> {
  DaneKonta? _dane;
  bool _ladowanie = true;
  String? _blad;

  // stan rozwinięcia sekcji
  bool _pokazDane = true;
  bool _pokazZgloszenia = false;
  bool _pokazAktywnosc = false;
  bool _pokazOsiagniecia = true;

  @override
  void initState() {
    super.initState();
    _zaladuj(); // przy wejściu na ekran
  }

  // MARK: Pomocnicze

  /// Świeży profil z bazy, a do czasu pobrania – użytkownik z logowania.
  Uzytkownik get _konto => _dane?.uzytkownik ?? widget.uzytkownik;

  int get _reputacja {
    final k = _konto;
    return k is Zglaszajacy ? k.reputacja : 0;
  }

  StatystykiUzytkownika get _statystyki =>
      _dane?.statystyki ?? StatystykiUzytkownika(reputacja: _reputacja);

  int get _zdobyte => Osiagniecie.wszystkie.where((o) => o.czySpelnione(_statystyki)).length;

  @override
  Widget build(BuildContext context) => Podpowiedz(id: 'konto', child: _buduj(context));

  Widget _buduj(BuildContext context) {
    final konto = _konto;
    final dane = _dane;
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context, tytul: 'Moje konto'),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _zaladuj, // przeciągnij w dół = odśwież
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 16),
              children: [
                _naglowek(context, konto),

                if (_blad != null)
                  SekcjaListy(children: [
                    Row(
                      children: [
                        Icon(Icons.warning_rounded, color: Kolory.czerwony(context)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(_blad!,
                              style: TextStyle(fontSize: 17, color: Kolory.czerwony(context))),
                        ),
                      ],
                    ),
                  ]),

                // Powiadomienia
                SekcjaListy(children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.notifications_active, color: Kolory.marka(context)),
                    title: const Text('Powiadomienia', style: TextStyle(fontWeight: FontWeight.w600)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => przejdz(context, (_) => const UstawieniaPowiadomienView()),
                  ),
                ]),

                // Weryfikacja zawodowa (kierowca / motorniczy)
                if (konto.id != null && konto is! Kierowca)
                  SekcjaListy(children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.badge, size: 28, color: Kolory.marka(context)),
                      title: const Text('Jesteś kierowcą lub motorniczym?', style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text('Wypełnij formularz lub sprawdź status wniosku'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => przejdz(context, (_) => WeryfikacjaKierowcy(id: konto.id!)),
                    ),
                  ]),

                // 2. Moje zgłoszenia
                _sekcjaRozwijana(
                  context,
                  tytul: 'Moje zgłoszenia',
                  ikona: Icons.feedback,
                  podsumowanie: '${dane?.zgloszenia.length ?? 0}',
                  rozwinieta: _pokazZgloszenia,
                  zmiana: (v) => setState(() => _pokazZgloszenia = v),
                  wiersze: [
                    _linkHistorii(context, 'Wszystkie', Icons.history, Kolory.marka(context), dane?.zgloszenia ?? const []),
                    _linkHistorii(context, 'Aktywne teraz', Icons.sensors, Kolory.marka(context),
                        (dane?.zgloszenia ?? const <Zgloszenie>[]).where((z) => z.jestAktywne).toList()),
                    for (final typ in TypUtrudnienia.values)
                      _linkHistorii(context, typ.nazwa, typ.ikona, typ.kolor(context),
                          (dane?.zgloszenia ?? const <Zgloszenie>[]).where((z) => z.typ == typ).toList()),
                  ],
                ),

                // 3. Aktywność
                _sekcjaRozwijana(
                  context,
                  tytul: 'Aktywność',
                  ikona: Icons.bar_chart,
                  rozwinieta: _pokazAktywnosc,
                  zmiana: (v) => setState(() => _pokazAktywnosc = v),
                  wiersze: [
                    WierszEtykiety(
                        tytul: 'Oddane głosy', wartosc: '${dane?.liczbaGlosow ?? 0}', ikona: Icons.thumb_up),
                    WierszEtykiety(
                        tytul: 'Komentarze', wartosc: '${dane?.liczbaKomentarzy ?? 0}', ikona: Icons.chat),
                    WierszEtykiety(tytul: 'Reputacja', wartosc: '$_reputacja pkt', ikona: Icons.star),
                  ],
                ),

                // 4. Osiągnięcia
                _sekcjaRozwijana(
                  context,
                  tytul: 'Osiągnięcia',
                  ikona: Icons.emoji_events,
                  podsumowanie: '$_zdobyte/${Osiagniecie.wszystkie.length}',
                  rozwinieta: _pokazOsiagniecia,
                  zmiana: (v) => setState(() => _pokazOsiagniecia = v),
                  wiersze: [
                    _kartaEksperta(context),
                    for (final o in Osiagniecie.wszystkie) _wierszOsiagniecia(context, o),
                  ],
                ),

                // 5. Wylogowanie – na samym dole
                SekcjaListy(bezOdstepow: true, children: [
                  InkWell(
                    onTap: () => StanScope.read(context).wyloguj(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.logout, color: Kolory.czerwony(context)),
                          const SizedBox(width: 8),
                          Text('Wyloguj się',
                              style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: Kolory.czerwony(context))),
                        ],
                      ),
                    ),
                  ),
                ]),
              ],
            ),
          ),
          if (_ladowanie && dane == null)
            const IgnorePointer(child: Ladowanie(tekst: 'Pobieranie danych konta…')),
        ],
      ),
    );
  }

  /// `DisclosureGroup` w sekcji listy.
  Widget _sekcjaRozwijana(
    BuildContext context, {
    required String tytul,
    required IconData ikona,
    String? podsumowanie,
    required bool rozwinieta,
    required ValueChanged<bool> zmiana,
    required List<Widget> wiersze,
  }) {
    final linia = Divider(
        height: 1, thickness: 0.5, indent: 16, color: Kolory.drugorzedny(context).withValues(alpha: 0.3));
    return SekcjaListy(bezOdstepow: true, children: [
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey<String>(tytul),
          initiallyExpanded: rozwinieta,
          onExpansionChanged: zmiana,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: EdgeInsets.zero,
          iconColor: Kolory.marka(context),
          collapsedIconColor: Kolory.marka(context),
          shape: const Border(),
          collapsedShape: const Border(),
          title: Row(
            children: [
              Icon(ikona, color: Kolory.marka(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tytul, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ),
              if (podsumowanie != null)
                Text(podsumowanie,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Kolory.drugorzedny(context))),
            ],
          ),
          children: [
            for (final w in wiersze) ...[
              linia,
              Padding(padding: const EdgeInsets.fromLTRB(32, 11, 16, 11), child: w),
            ],
          ],
        ),
      ),
    ]);
  }

  // MARK: Nagłówek

  Widget _linkHistorii(BuildContext context, String nazwa, IconData ikona, Color kolor, List<Zgloszenie> lista) {
    return InkWell(
      onTap: _dane == null
          ? null
          : () => przejdz(
              context,
              (c) => Scaffold(
                    appBar: pasekTytulu(c, tytul: nazwa == 'Wszystkie' ? 'Historia zgłoszeń' : nazwa),
                    body: lista.isEmpty
                        ? PustyWidok(tytul: 'Brak zgłoszeń', ikona: ikona)
                        : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
                            for (final z in (List.of(lista)..sort((a, b) => b.dataDodania.compareTo(a.dataDodania))))
                              Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: InkWell(
                                  onTap: () => przejdz(c, (_) => SzczegolyZgloszeniaView(zgloszenie: z)),
                                  child: Padding(padding: const EdgeInsets.all(12), child: _wierszHistorii(c, z)),
                                ),
                              ),
                          ]),
                  )),
      child: WierszEtykiety(tytul: nazwa, wartosc: '${lista.length}', ikona: ikona, kolorIkony: kolor),
    );
  }

  Widget _wierszHistorii(BuildContext context, Zgloszenie z) {
    final drugorzedny = TextStyle(fontSize: 11, color: Kolory.drugorzedny(context));
    final kolorStatusu = z.jestAktywne ? Kolory.statusAktywne(context) : Kolory.statusWygasle(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(color: z.typ.kolor(context), borderRadius: BorderRadius.circular(8)),
        child: Icon(z.typ.ikona, color: Colors.white, size: 18),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text('${z.typ.nazwa} · linia ${z.linia}', style: const TextStyle(fontWeight: FontWeight.bold))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: kolorStatusu.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
              child: Text(z.jestAktywne ? 'Aktywne' : z.status.nazwa,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: kolorStatusu)),
            ),
          ]),
          Text(z.adres, maxLines: 1, style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context))),
          if (z.opis.isNotEmpty) Text(z.opis, maxLines: 2, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
          Wrap(spacing: 10, children: [
            Text('📅 ${dataICzas(z.dataDodania)}', style: drugorzedny),
            Text('👍 ${z.liczbaPotwierdzen}', style: drugorzedny),
            Text('👎 ${z.liczbaPodwazen}', style: drugorzedny),
            if (z.jestZweryfikowane) Icon(Icons.verified, size: 12, color: Kolory.marka(context)),
          ]),
        ]),
      ),
    ]);
  }

  Widget _naglowek(BuildContext context, Uzytkownik konto) {
    final marka = Kolory.marka(context);
    return SekcjaListy(children: [
      InkWell(
        onTap: () => przejdz(
            context, (_) => ProfilKonta(konto: konto, email: _dane?.email ?? '', odswiez: _zaladuj)),
        child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            AwatarKonta(konto: konto, rozmiar: 60),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(konto.login,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      ),
                      if (konto.jestZweryfikowany) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.verified, size: 20, color: marka),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: marka.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(konto.etykietaRoli(),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: marka)),
                      ),
                      const SizedBox(width: 8),
                      OdznakiOsiagniec(uzytkownik: konto),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    ]);
  }

  /// Nagroda za komplet: status „Ekspert” (głos ×2, Kierowca nadal ×3).
  Widget _kartaEksperta(BuildContext context) {
    final wszystkie = Osiagniecie.wszystkie.length;
    final zdobyte = _zdobyte;
    final komplet = zdobyte == wszystkie;
    final zloto = Kolory.zloto(context);
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: zloto.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: komplet ? zloto : zloto.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(komplet ? Icons.workspace_premium : Icons.workspace_premium_outlined,
                size: 24, color: komplet ? Colors.white : zloto),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(komplet ? 'Jesteś Ekspertem!' : 'Status Ekspert',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  komplet
                      ? Osiagniecie.nagrodaZaKomplet
                      : 'Zdobądź wszystkie osiągnięcia: ${Osiagniecie.nagrodaZaKomplet.toLowerCase()}',
                  style: TextStyle(fontSize: 12, color: Kolory.drugorzedny(context)),
                ),
                if (!komplet) ...[
                  const SizedBox(height: 4),
                  _pasekPostepu(zdobyte / wszystkie, zloto),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('$zdobyte/$wszystkie',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: zloto,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }

  Widget _pasekPostepu(double wartosc, Color kolor) => ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(
          value: wartosc,
          minHeight: 4,
          color: kolor,
          backgroundColor: kolor.withValues(alpha: 0.2),
        ),
      );

  Widget _wierszOsiagniecia(BuildContext context, Osiagniecie o) {
    final zdobyte = o.czySpelnione(_statystyki);
    final p = o.postep(_statystyki);
    final zloto = Kolory.zloto(context);
    final szary = Kolory.drugorzedny(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Icon(zdobyte ? o.ikona : Icons.lock, size: 26, color: zdobyte ? zloto : szary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(o.nazwa, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(o.opis, style: TextStyle(fontSize: 12, color: szary)),
                const SizedBox(height: 4),
                // Co daje osiągnięcie – zdobyta nagroda na złoto, niezdobyta na szaro
                Row(
                  children: [
                    Icon(zdobyte ? Icons.card_giftcard : Icons.card_giftcard_outlined,
                        size: 14, color: zdobyte ? zloto : szary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(o.nagroda,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: zdobyte ? zloto : szary)),
                    ),
                  ],
                ),
                if (!zdobyte) ...[
                  const SizedBox(height: 4),
                  _pasekPostepu(p.cel == 0 ? 0 : p.aktualnie / p.cel, zloto),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (zdobyte)
            Icon(Icons.check_circle, color: Kolory.statusAktywne(context))
          else
            Text('${p.aktualnie}/${p.cel}',
                style: TextStyle(
                    fontSize: 12, color: szary, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }

  // MARK: Ładowanie

  Future<void> _zaladuj() async {
    final id = widget.uzytkownik.id;
    if (id == null) {
      setState(() {
        _ladowanie = false;
        _blad = 'Konto lokalne – brak danych w bazie.';
      });
      return;
    }
    if (!_ladowanie) setState(() => _ladowanie = true);
    try {
      final d = await BazaKonta.pobierz(id);
      if (!mounted) return;
      setState(() {
        _dane = d;
        _blad = null;
      });
      final stan = StanScope.read(context);
      if (stan.zalogowany?.id == id) stan.zalogowany = d.uzytkownik;
    } catch (error) {
      if (mounted) setState(() => _blad = komunikatBledu(error)); // z baza.dart
    }
    if (mounted) setState(() => _ladowanie = false);
  }
}
