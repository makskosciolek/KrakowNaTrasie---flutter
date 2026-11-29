import 'package:flutter/material.dart';

import '../model/enumy.dart';
import 'kolory.dart';

// Wspólne elementy ekranów logowania i rejestracji.

/// Logo zależne od trybu (Assets: Logo – jasne / ciemne).
Widget logoAplikacji(BuildContext context, {required double rozmiar, required double promien}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(promien),
    child: Image.asset(
      Kolory.ciemny(context) ? 'assets/obrazy/logo_biale.png' : 'assets/obrazy/logo.png',
      width: rozmiar,
      height: rozmiar,
      fit: BoxFit.contain,
    ),
  );
}

/// Nagłówek: logo, tytuł i podtytuł.
class NaglowekFormularza extends StatelessWidget {
  const NaglowekFormularza({super.key, required this.tytul, required this.podtytul});

  final String tytul;
  final String podtytul;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Kolory.markaCiemny.withValues(alpha: 0.18),
                  blurRadius: 10,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: logoAplikacji(context, rozmiar: 76, promien: 20),
          ),
          const SizedBox(height: 12),
          Text(tytul,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(podtytul,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: Kolory.drugorzedny(context))),
        ],
      ),
    );
  }
}

/// Pole tekstowe z ikoną, zaokrąglone; dla hasła – przycisk pokaż/ukryj.
/// Fokus ustawia rodzic przez `focusNode`, a aktywne pole ma podświetloną ramkę.
class PoleFormularza extends StatefulWidget {
  const PoleFormularza({
    super.key,
    required this.tytul,
    required this.ikona,
    required this.kontroler,
    required this.fokus,
    this.haslo = false,
    this.bledne = false,
    this.klawiatura = TextInputType.text,
    this.autofill,
    this.akcjaKlawiatury = TextInputAction.next,
    this.poZatwierdzeniu,
    this.poZmianie,
  });

  final String tytul;
  final IconData ikona;
  final TextEditingController kontroler;
  final FocusNode fokus;
  final bool haslo;
  final bool bledne;
  final TextInputType klawiatura;
  final String? autofill;
  final TextInputAction akcjaKlawiatury;
  final VoidCallback? poZatwierdzeniu;
  final ValueChanged<String>? poZmianie;

  @override
  State<PoleFormularza> createState() => _PoleFormularzaState();
}

class _PoleFormularzaState extends State<PoleFormularza> {
  bool _pokazHaslo = false;

  @override
  void initState() {
    super.initState();
    widget.fokus.addListener(_odswiez);
  }

  @override
  void didUpdateWidget(covariant PoleFormularza oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fokus != widget.fokus) {
      oldWidget.fokus.removeListener(_odswiez);
      widget.fokus.addListener(_odswiez);
    }
  }

  @override
  void dispose() {
    widget.fokus.removeListener(_odswiez);
    super.dispose();
  }

  void _odswiez() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final aktywne = widget.fokus.hasFocus;
    final Color kolorRamki;
    if (widget.bledne) {
      kolorRamki = TypUtrudnienia.awaria.kolor(context);
    } else {
      kolorRamki = aktywne ? Kolory.marka(context) : Kolory.drugorzedny(context).withValues(alpha: 0.2);
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Kolory.tloKarty(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kolorRamki, width: aktywne || widget.bledne ? 1.5 : 1),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Icon(widget.ikona,
                size: 20, color: aktywne ? Kolory.marka(context) : Kolory.drugorzedny(context)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: widget.kontroler,
              focusNode: widget.fokus,
              obscureText: widget.haslo && !_pokazHaslo,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: widget.klawiatura,
              textCapitalization: TextCapitalization.none,
              textInputAction: widget.akcjaKlawiatury,
              autofillHints: widget.autofill == null ? null : [widget.autofill!],
              onSubmitted: (_) => widget.poZatwierdzeniu?.call(),
              onChanged: widget.poZmianie,
              style: const TextStyle(fontSize: 17),
              decoration: InputDecoration(
                hintText: widget.tytul,
                hintStyle: TextStyle(color: Kolory.drugorzedny(context)),
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
          if (widget.haslo)
            ExcludeFocus(
              child: IconButton(
                tooltip: _pokazHaslo ? 'Ukryj hasło' : 'Pokaż hasło',
                onPressed: () => setState(() => _pokazHaslo = !_pokazHaslo),
                icon: Icon(_pokazHaslo ? Icons.visibility_off : Icons.visibility,
                    color: Kolory.drugorzedny(context)),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }
}

/// Duży granatowy przycisk na całą szerokość, z kółkiem ładowania.
class PrzyciskGlowny extends StatelessWidget {
  const PrzyciskGlowny({
    super.key,
    required this.tytul,
    this.trwa = false,
    this.wlaczony = true,
    this.przezroczysty = false,
    required this.akcja,
  });

  final String tytul;
  final bool trwa;
  final bool wlaczony;

  /// `.opacity(0.5)` gdy nie wszystko wpisane.
  final bool przezroczysty;
  final VoidCallback akcja;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: przezroczysty ? 0.5 : 1,
      child: Material(
        color: Kolory.marka(context),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: wlaczony ? akcja : null,
          child: SizedBox(
            height: 54,
            width: double.infinity,
            child: Center(
              child: trwa
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : Text(tytul,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Czerwony komunikat błędu w zaokrąglonej ramce.
class KomunikatBledu extends StatelessWidget {
  const KomunikatBledu({super.key, required this.tekst});

  final String tekst;

  @override
  Widget build(BuildContext context) {
    final kolor = TypUtrudnienia.awaria.kolor(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kolor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error, size: 18, color: kolor),
          const SizedBox(width: 8),
          Expanded(child: Text(tekst, style: TextStyle(fontSize: 15, color: kolor))),
        ],
      ),
    );
  }
}

/// Jeden warunek (np. hasła) z ptaszkiem, gdy spełniony.
class WierszWarunku extends StatelessWidget {
  const WierszWarunku({super.key, required this.tekst, required this.spelniony});

  final String tekst;
  final bool spelniony;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(spelniony ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 16,
            color: spelniony ? Kolory.statusAktywne(context) : Kolory.drugorzedny(context)),
        const SizedBox(width: 8),
        Text(tekst,
            style: TextStyle(
                fontSize: 13,
                color: spelniony ? Kolory.glowny(context) : Kolory.drugorzedny(context))),
      ],
    );
  }
}
