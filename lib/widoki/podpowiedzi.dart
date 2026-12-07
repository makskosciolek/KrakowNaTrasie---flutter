// Podpowiedzi w opisie aplikacji: gdy kursor jest nad przyciskiem albo ekranem w telefonie,
// w instrukcji obok (panel „O aplikacji”) podświetla się karta, która go opisuje.
// Ekrany i przyciski oznaczamy widżetem Podpowiedz(id: ...), panel słucha Podpowiedzi.aktywna.

import 'package:flutter/widgets.dart';

class Podpowiedzi {
  /// Id elementu pod kursorem (najbardziej wewnętrzny), null = kursor poza oznaczonymi elementami.
  static final aktywna = ValueNotifier<String?>(null);

  // Obszary są zagnieżdżone (ekran → przycisk) – trzymamy stos, ostatni = najbardziej wewnętrzny.
  static final List<String> _stos = [];

  static void _wejdz(String id) {
    _stos.add(id);
    aktywna.value = id;
  }

  static void _wyjdz(String id) {
    final i = _stos.lastIndexOf(id);
    if (i >= 0) _stos.removeAt(i);
    aktywna.value = _stos.isEmpty ? null : _stos.last;
  }
}

/// Oznacza fragment ekranu telefonu – po najechaniu myszką podświetla opis w instrukcji.
class Podpowiedz extends StatefulWidget {
  const Podpowiedz({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<Podpowiedz> createState() => _PodpowiedzState();
}

class _PodpowiedzState extends State<Podpowiedz> {
  bool _wewnatrz = false;

  void _wyjdz() {
    if (!_wewnatrz) return;
    _wewnatrz = false;
    Podpowiedzi._wyjdz(widget.id);
  }

  @override
  void dispose() {
    // np. przejście na inny ekran, gdy kursor był nad przyciskiem
    if (_wewnatrz) {
      _wewnatrz = false;
      final id = widget.id;
      // nie zmieniamy ValueNotifier w trakcie budowania drzewa
      WidgetsBinding.instance.addPostFrameCallback((_) => Podpowiedzi._wyjdz(id));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      opaque: false,
      onEnter: (_) {
        if (_wewnatrz) return;
        _wewnatrz = true;
        Podpowiedzi._wejdz(widget.id);
      },
      onExit: (_) => _wyjdz(),
      child: widget.child,
    );
  }
}
