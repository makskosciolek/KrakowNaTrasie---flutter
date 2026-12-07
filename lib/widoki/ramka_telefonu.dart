// Podgląd w przeglądarce: cała aplikacja wyświetlana w ramce telefonu na środku strony,
// a na szerokim ekranie obok niej panel z opisem aplikacji (README).
// Pod opisem przycisk „Feedback” – formularz pojawia się z boku, w miejscu opisu.
// Na telefonie aplikacja zajmuje cały ekran, a opis otwiera przycisk „O aplikacji”.
// W .exe bez zmian – aplikacja zajmuje całe okno.

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'feedback_view.dart';
import 'kolory.dart';
import 'opis_aplikacji.dart';
import 'stan_aplikacji.dart';

/// Ekran telefonu (punkty logiczne, jak iPhone 15).
const _szerokoscEkranu = 393.0;
const _wysokoscEkranu = 852.0;
const _ramka = 12.0; // grubość obudowy
const _paskStanu = 50.0; // godzina, zasięg, bateria
const _paskDomowy = 20.0; // miejsce na „home indicator”

class RamkaTelefonu extends StatefulWidget {
  const RamkaTelefonu({super.key, required this.child});

  final Widget child;

  @override
  State<RamkaTelefonu> createState() => _RamkaTelefonuState();
}

/// Od tej szerokości obok telefonu mieści się panel z opisem aplikacji.
const _szerokoscZPanelem = 1000.0;

class _RamkaTelefonuState extends State<RamkaTelefonu> {
  bool _pokazOpis = false;
  bool _pokazFeedback = false;

  /// Wpisany feedback przeżywa zamknięcie panelu i zmianę rozmiaru okna.
  final _szkic = SzkicFeedbacku();

  void _otworzOpis() => setState(() {
        _pokazOpis = true;
        _pokazFeedback = false;
      });
  void _zamknijOpis() => setState(() => _pokazOpis = false);
  void _otworzFeedback() => setState(() {
        _pokazFeedback = true;
        _pokazOpis = false;
      });
  void _zamknijFeedback() => setState(() => _pokazFeedback = false);

  @override
  void dispose() {
    _szkic.dispose();
    super.dispose();
  }

  /// Opis aplikacji, a pod nim przycisk „Feedback”.
  Widget _opisZPrzyciskiem() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Flexible(child: PanelOpisu()),
        const SizedBox(height: 16),
        PrzyciskFeedbacku(onPressed: _otworzFeedback),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    // .exe / aplikacja natywna → bez zmian
    if (!kIsWeb) return child;

    return LayoutBuilder(builder: (context, ograniczenia) {
      final szerokosc = ograniczenia.maxWidth;

      // Telefon / wąskie okno → aplikacja na cały ekran,
      // opis jako osobna strona pod przyciskiem „O aplikacji” (tylko przed zalogowaniem),
      // a na dole opisu przycisk „Feedback”.
      if (szerokosc < 600) {
        final niezalogowany = StanScope.of(context).zalogowany == null;
        return Stack(
          children: [
            child,
            if (niezalogowany && !_pokazOpis && !_pokazFeedback)
              Positioned(
                top: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: PrzyciskOpisu(onPressed: _otworzOpis),
                  ),
                ),
              ),
            if (_pokazOpis)
              Positioned.fill(
                child: StronaOpisu(zamknij: _zamknijOpis, otworzFeedback: _otworzFeedback),
              ),
            if (_pokazFeedback)
              Positioned.fill(child: StronaFeedbacku(szkic: _szkic, zamknij: _zamknijFeedback)),
          ],
        );
      }

      final zPanelem = szerokosc >= _szerokoscZPanelem;
      final wysokoscTresci = ograniczenia.maxHeight - 48; // minus padding
      const proporcje = (_szerokoscEkranu + 2 * _ramka + 8) / (_wysokoscEkranu + 2 * _ramka);
      final telefon = AspectRatio(
        aspectRatio: proporcje,
        child: FittedBox(child: _Telefon(child: child)),
      );

      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.3),
            radius: 1.2,
            colors: [Kolory.markaGradient, Kolory.markaCiemny, const Color(0xFF0A1428)],
            stops: const [0, 0.55, 1],
          ),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: zPanelem
                  // szeroki ekran: po lewej opis + przycisk „Feedback”
                  // (albo formularz w tym samym miejscu), po prawej telefon
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: wysokoscTresci * 0.9,
                              maxWidth: 460,
                            ),
                            child: _pokazFeedback
                                ? PanelFeedbacku(szkic: _szkic, zamknij: _zamknijFeedback)
                                : _opisZPrzyciskiem(),
                          ),
                        ),
                        const SizedBox(width: 56),
                        Flexible(child: SizedBox(height: wysokoscTresci, child: telefon)),
                      ],
                    )
                  : Center(child: telefon),
            ),
            // średnia szerokość: panel się nie mieści → przycisk w rogu strony
            if (!zPanelem && !_pokazOpis && !_pokazFeedback)
              Positioned(
                top: 16,
                left: 16,
                child: PrzyciskOpisu(onPressed: _otworzOpis),
              ),
            if (!zPanelem && _pokazOpis)
              Positioned.fill(
                child: GestureDetector(
                  onTap: _zamknijOpis,
                  child: ColoredBox(
                    color: const Color(0x99000000),
                    child: Center(
                      child: GestureDetector(
                        onTap: () {}, // klik w panel nie zamyka
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: _opisZPrzyciskiem(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // średnia szerokość: formularz wysuwany z lewej, telefon dalej widać obok
            if (!zPanelem && _pokazFeedback)
              Positioned(
                top: 16,
                bottom: 16,
                left: 16,
                width: (szerokosc - 32).clamp(0, 380).toDouble(),
                child: PanelFeedbacku(
                  szkic: _szkic,
                  zamknij: _zamknijFeedback,
                  nieprzezroczysty: true,
                ),
              ),
          ],
        ),
      );
    });
  }
}

class _Telefon extends StatelessWidget {
  const _Telefon({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const szer = _szerokoscEkranu + 2 * _ramka;
    const wys = _wysokoscEkranu + 2 * _ramka;
    final mq = MediaQuery.of(context);

    return SizedBox(
      width: szer + 8, // + przyciski z boku
      height: wys,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // przyciski boczne
          _przycisk(left: 0, top: 150, wysokosc: 32),
          _przycisk(left: 0, top: 210, wysokosc: 62),
          _przycisk(left: 0, top: 285, wysokosc: 62),
          _przycisk(right: 0, top: 235, wysokosc: 96),

          // obudowa
          Positioned(
            left: 4,
            top: 0,
            width: szer,
            height: wys,
            child: Container(
              padding: const EdgeInsets.all(_ramka),
              decoration: BoxDecoration(
                color: const Color(0xFF0B0B0D),
                borderRadius: BorderRadius.circular(62),
                border: Border.all(color: const Color(0xFF3A3D44), width: 2),
                boxShadow: const [
                  BoxShadow(color: Color(0x66000000), blurRadius: 40, offset: Offset(0, 24)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(50),
                // Material: domyślny styl tekstu (bez żółtego podkreślenia nad Navigatorem)
                child: Material(
                  type: MaterialType.transparency,
                  child: SizedBox(
                  width: _szerokoscEkranu,
                  height: _wysokoscEkranu,
                  child: Column(
                    children: [
                      const _PasekStanu(),
                      Expanded(
                        child: Stack(
                          children: [
                            // aplikacja widzi ekran telefonu jako całe okno
                            MediaQuery(
                              data: mq.copyWith(
                                size: const Size(_szerokoscEkranu, _wysokoscEkranu - _paskStanu),
                                padding: const EdgeInsets.only(bottom: _paskDomowy),
                                viewPadding: const EdgeInsets.only(bottom: _paskDomowy),
                                viewInsets: EdgeInsets.zero,
                              ),
                              child: child,
                            ),
                            // home indicator
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 7,
                              child: IgnorePointer(
                                child: Center(
                                  child: Container(
                                    width: 134,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: Kolory.glowny(context).withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _przycisk({double? left, double? right, required double top, required double wysokosc}) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      width: 6,
      height: wysokosc,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF2A2C31),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Pasek stanu: godzina, „wyspa”, zasięg, Wi-Fi i bateria.
/// Na ekranie startowym granatowy (jak niebo na zdjęciu), po zalogowaniu w kolorze tła aplikacji.
class _PasekStanu extends StatefulWidget {
  const _PasekStanu();

  @override
  State<_PasekStanu> createState() => _PasekStanuState();
}

class _PasekStanuState extends State<_PasekStanu> {
  Timer? _zegar;

  @override
  void initState() {
    super.initState();
    _zegar = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _zegar?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zalogowany = StanScope.of(context).zalogowany != null;
    final tlo = zalogowany ? Kolory.tloAplikacji(context) : Kolory.markaCiemny;
    final kolor = zalogowany ? Kolory.glowny(context) : Colors.white;
    final teraz = DateTime.now();
    final godzina = '${teraz.hour}:${teraz.minute.toString().padLeft(2, '0')}';

    return Container(
      height: _paskStanu,
      color: tlo,
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(godzina,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kolor)),
          ),
          // „Dynamic Island”
          Container(
            width: 120,
            height: 34,
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20)),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Zasieg(kolor: kolor),
                const SizedBox(width: 5),
                CustomPaint(size: const Size(16, 12), painter: _WifiPainter(kolor)),
                const SizedBox(width: 5),
                _Bateria(kolor: kolor),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Zasięg – cztery słupki rosnącej wysokości.
class _Zasieg extends StatelessWidget {
  const _Zasieg({required this.kolor});

  final Color kolor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 12,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, h) in const [4.0, 6.5, 9.0, 11.5].indexed) ...[
            if (i > 0) const SizedBox(width: 1.5),
            Container(
              width: 3,
              height: h,
              decoration: BoxDecoration(color: kolor, borderRadius: BorderRadius.circular(1)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Wi-Fi – trzy łuki i kropka.
class _WifiPainter extends CustomPainter {
  _WifiPainter(this.kolor);

  final Color kolor;

  @override
  void paint(Canvas canvas, Size size) {
    final srodek = Offset(size.width / 2, size.height);
    final pedzel = Paint()
      ..color = kolor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round;
    for (final r in [size.height * 0.92, size.height * 0.6]) {
      canvas.drawArc(Rect.fromCircle(center: srodek, radius: r), -2.36, 1.57, false, pedzel);
    }
    canvas.drawCircle(srodek.translate(0, -1.6), 1.9, Paint()..color = kolor);
  }

  @override
  bool shouldRepaint(covariant _WifiPainter old) => old.kolor != kolor;
}

/// Bateria – obudowa z wypełnieniem i „nóżką”.
class _Bateria extends StatelessWidget {
  const _Bateria({required this.kolor});

  final Color kolor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 12,
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            border: Border.all(color: kolor.withValues(alpha: 0.45), width: 1),
            borderRadius: BorderRadius.circular(3.5),
          ),
          child: Container(
            decoration: BoxDecoration(color: kolor, borderRadius: BorderRadius.circular(2)),
          ),
        ),
        const SizedBox(width: 1),
        Container(
          width: 1.5,
          height: 4,
          decoration: BoxDecoration(
            color: kolor.withValues(alpha: 0.45),
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(1)),
          ),
        ),
      ],
    );
  }
}
