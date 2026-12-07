// Formularz feedbacku (wersja przeglądarkowa).
// Otwierany przyciskiem pod opisem aplikacji. Na szerokim ekranie pojawia się z boku,
// w miejscu opisu – można pisać, patrząc na aplikację w telefonie. Na telefonie osobna strona.
//
// Formularz jest NAD Navigatorem aplikacji (w builderze MaterialApp), więc:
// własny Overlay (zaznaczanie tekstu), bez SnackBarów i dialogów – komunikaty w formularzu.

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../baza/baza.dart';
import '../baza/sekrety.dart';
import '../model/feedback.dart';
import 'kolory.dart';
import 'stan_aplikacji.dart';

const _maxNazwa = 80;
const _maxOpis = 2000;
const _maxZdjecie = 5 * 1024 * 1024; // jak limit bucketu w sql/04_feedback.sql

/// Szkic formularza – trzymany wyżej (w ramce telefonu),
/// żeby wpisany tekst nie znikał po zamknięciu panelu albo zmianie szerokości okna.
class SzkicFeedbacku extends ChangeNotifier {
  final nazwa = TextEditingController();
  final opis = TextEditingController();
  TypFeedbacku typ = TypFeedbacku.bug;
  Uint8List? zdjecie;
  String? typZdjecia;
  String? nazwaZdjecia;

  void ustawTyp(TypFeedbacku t) {
    typ = t;
    notifyListeners();
  }

  void ustawZdjecie(Uint8List? bajty, {String? typ, String? nazwa}) {
    zdjecie = bajty;
    typZdjecia = typ;
    nazwaZdjecia = nazwa;
    notifyListeners();
  }

  void wyczysc() {
    nazwa.clear();
    opis.clear();
    typ = TypFeedbacku.bug;
    ustawZdjecie(null);
  }

  @override
  void dispose() {
    nazwa.dispose();
    opis.dispose();
    super.dispose();
  }
}

IconData _ikona(TypFeedbacku t) => switch (t) {
      TypFeedbacku.ui => Icons.palette_outlined,
      TypFeedbacku.bug => Icons.bug_report_outlined,
      TypFeedbacku.pomysl => Icons.lightbulb_outline,
      TypFeedbacku.inny => Icons.chat_bubble_outline,
    };

String? _mimeZNazwy(String nazwa) {
  final n = nazwa.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.gif')) return 'image/gif';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  return null;
}

/// Sam formularz: typ, nazwa w skrócie, opis, opcjonalne zdjęcie, „Wyślij”.
class FormularzFeedbacku extends StatefulWidget {
  const FormularzFeedbacku({super.key, required this.szkic});

  final SzkicFeedbacku szkic;

  @override
  State<FormularzFeedbacku> createState() => _FormularzFeedbackuState();
}

class _FormularzFeedbackuState extends State<FormularzFeedbacku> {
  bool _wysylanie = false;
  String? _blad;
  bool _wyslano = false;

  SzkicFeedbacku get _szkic => widget.szkic;

  @override
  void initState() {
    super.initState();
    _szkic.addListener(_odswiez);
    _szkic.nazwa.addListener(_odswiez);
    _szkic.opis.addListener(_odswiez);
  }

  @override
  void didUpdateWidget(covariant FormularzFeedbacku old) {
    super.didUpdateWidget(old);
    if (old.szkic != widget.szkic) {
      old.szkic.removeListener(_odswiez);
      old.szkic.nazwa.removeListener(_odswiez);
      old.szkic.opis.removeListener(_odswiez);
      _szkic.addListener(_odswiez);
      _szkic.nazwa.addListener(_odswiez);
      _szkic.opis.addListener(_odswiez);
    }
  }

  @override
  void dispose() {
    _szkic.removeListener(_odswiez);
    _szkic.nazwa.removeListener(_odswiez);
    _szkic.opis.removeListener(_odswiez);
    super.dispose();
  }

  void _odswiez() {
    if (!mounted) return;
    setState(() {
      // zaczęto pisać nowy feedback → chowamy „Dzięki!”
      if (_szkic.nazwa.text.isNotEmpty || _szkic.opis.text.isNotEmpty) _wyslano = false;
    });
  }

  bool get _moznaWyslac =>
      !_wysylanie &&
      _szkic.nazwa.text.trim().isNotEmpty &&
      _szkic.opis.text.trim().isNotEmpty;

  Future<void> _wybierzZdjecie() async {
    setState(() => _blad = null);
    try {
      final plik = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );
      if (plik == null) return;
      final bajty = await plik.readAsBytes();
      if (bajty.length > _maxZdjecie) {
        setState(() => _blad = 'Zdjęcie jest za duże (max 5 MB).');
        return;
      }
      _szkic.ustawZdjecie(
        bajty,
        typ: plik.mimeType ?? _mimeZNazwy(plik.name) ?? 'image/jpeg',
        nazwa: plik.name,
      );
    } catch (e) {
      setState(() => _blad = 'Nie udało się wczytać zdjęcia.');
    }
  }

  Future<void> _wyslij() async {
    if (!_moznaWyslac) return;
    if (!Sekrety.ustawione) {
      setState(() => _blad = 'Brak połączenia z bazą (klucze Supabase).');
      return;
    }
    setState(() {
      _wysylanie = true;
      _blad = null;
    });
    try {
      await BazaFeedbacku.wyslij(
        typ: _szkic.typ,
        nazwa: _szkic.nazwa.text.trim(),
        opis: _szkic.opis.text.trim(),
        zdjecie: _szkic.zdjecie,
        typZdjecia: _szkic.typZdjecia,
        login: StanScope.read(context).zalogowany?.login,
        platforma: kIsWeb ? 'web / ${defaultTargetPlatform.name}' : defaultTargetPlatform.name,
      );
      _szkic.wyczysc();
      if (mounted) setState(() => _wyslano = true);
    } catch (e) {
      debugPrint('Feedback: $e');
      if (mounted) setState(() => _blad = 'Nie udało się wysłać. Spróbuj jeszcze raz.');
    } finally {
      if (mounted) setState(() => _wysylanie = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schemat = Theme.of(context).colorScheme;
    final drugi = schemat.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_wyslano) ...[
          _Komunikat(
            ikona: Icons.check_circle_outline,
            kolor: Kolory.zielony,
            tekst: 'Dzięki! Feedback zapisany.',
          ),
          const SizedBox(height: 16),
        ],
        Text('Typ', style: TextStyle(fontSize: 13, color: drugi)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in TypFeedbacku.values)
              ChoiceChip(
                avatar: Icon(_ikona(t), size: 18),
                label: Text(t.nazwa),
                selected: _szkic.typ == t,
                showCheckmark: false,
                onSelected: _wysylanie ? null : (_) => _szkic.ustawTyp(t),
              ),
          ],
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _szkic.nazwa,
          enabled: !_wysylanie,
          maxLength: _maxNazwa,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Nazwa w skrócie',
            hintText: 'np. Mapa nie przybliża się na telefonie',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _szkic.opis,
          enabled: !_wysylanie,
          maxLength: _maxOpis,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          minLines: 4,
          maxLines: 8,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            labelText: 'Opis',
            hintText: 'Co się stało / co proponujesz? Gdzie w aplikacji?',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        _Zdjecie(
          bajty: _szkic.zdjecie,
          nazwa: _szkic.nazwaZdjecia,
          wybierz: _wysylanie ? null : _wybierzZdjecie,
          usun: _wysylanie ? null : () => _szkic.ustawZdjecie(null),
        ),
        if (_blad != null) ...[
          const SizedBox(height: 14),
          _Komunikat(ikona: Icons.error_outline, kolor: schemat.error, tekst: _blad!),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _moznaWyslac ? _wyslij : null,
          style: FilledButton.styleFrom(
            backgroundColor: Kolory.akcent(context),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: _wysylanie
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.send),
          label: Text(_wysylanie ? 'Wysyłanie…' : 'Wyślij'),
        ),
      ],
    );
  }
}

class _Zdjecie extends StatelessWidget {
  const _Zdjecie({required this.bajty, required this.nazwa, this.wybierz, this.usun});

  final Uint8List? bajty;
  final String? nazwa;
  final VoidCallback? wybierz;
  final VoidCallback? usun;

  @override
  Widget build(BuildContext context) {
    final b = bajty;
    if (b == null) {
      return OutlinedButton.icon(
        onPressed: wybierz,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: const Text('Dodaj zdjęcie (opcjonalnie)'),
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
      );
    }
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(b, width: 72, height: 72, fit: BoxFit.cover),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            nazwa ?? 'Zdjęcie',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        IconButton(onPressed: wybierz, icon: const Icon(Icons.swap_horiz)),
        IconButton(onPressed: usun, icon: const Icon(Icons.delete_outline)),
      ],
    );
  }
}

class _Komunikat extends StatelessWidget {
  const _Komunikat({required this.ikona, required this.kolor, required this.tekst});

  final IconData ikona;
  final Color kolor;
  final String tekst;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kolor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kolor.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(ikona, color: kolor, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(tekst)),
        ],
      ),
    );
  }
}

/// Własny Overlay – formularz leży nad Navigatorem aplikacji,
/// a pola tekstowe potrzebują Overlay do uchwytów zaznaczania.
class _ZOverlay extends StatefulWidget {
  const _ZOverlay({required this.child});

  final Widget child;

  @override
  State<_ZOverlay> createState() => _ZOverlayState();
}

class _ZOverlayState extends State<_ZOverlay> {
  late final _wpis = OverlayEntry(builder: (_) => widget.child);

  @override
  void didUpdateWidget(covariant _ZOverlay old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wpis.markNeedsBuild();
    });
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_wpis]);
}

/// Ciemny motyw do panelu na granatowym tle strony.
ThemeData _ciemnyMotyw() {
  final marka = Kolory.markaDla(Brightness.dark);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(seedColor: marka, brightness: Brightness.dark)
        .copyWith(primary: marka, surface: const Color(0xFF15284F)),
  );
}

/// Panel feedbacku obok telefonu (w miejscu opisu); „X” wraca do opisu.
class PanelFeedbacku extends StatelessWidget {
  const PanelFeedbacku({super.key, required this.szkic, this.zamknij, this.nieprzezroczysty = false});

  final SzkicFeedbacku szkic;

  /// Gdy podane – w nagłówku jest „X” (panel wysuwany).
  final VoidCallback? zamknij;

  /// Pełne tło (panel wysuwany nad stroną).
  final bool nieprzezroczysty;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _ciemnyMotyw(),
      child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              color: nieprzezroczysty
                  ? const Color(0xF20E1C3A)
                  : Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: _ZOverlay(
                child: Material(
                  type: MaterialType.transparency,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.rate_review_outlined, color: Colors.white),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text('Feedback',
                                  style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white)),
                            ),
                            if (zamknij != null)
                              IconButton(
                                onPressed: zamknij,
                                icon: const Icon(Icons.close, color: Colors.white),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Coś nie działa, coś brzydko wygląda albo masz pomysł? '
                          'Napisz – trafia prosto do nas.',
                          style: TextStyle(fontSize: 14, height: 1.4, color: Colors.white70),
                        ),
                        const SizedBox(height: 20),
                        FormularzFeedbacku(szkic: szkic),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    );
  }
}

/// Pełnoekranowa strona feedbacku (telefon / wąskie okno).
class StronaFeedbacku extends StatelessWidget {
  const StronaFeedbacku({super.key, required this.szkic, required this.zamknij});

  final SzkicFeedbacku szkic;
  final VoidCallback zamknij;

  @override
  Widget build(BuildContext context) {
    return _ZOverlay(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Feedback'),
          leading: IconButton(icon: const Icon(Icons.close), onPressed: zamknij),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: FormularzFeedbacku(szkic: szkic),
          ),
        ),
      ),
    );
  }
}

/// Przycisk „Feedback” pod opisem aplikacji.
class PrzyciskFeedbacku extends StatelessWidget {
  const PrzyciskFeedbacku({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFFB8432F), // cegła Mariackiego
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.rate_review_outlined),
      label: const Text('Zgłoś feedback: bug, UI, pomysł'),
    );
  }
}
