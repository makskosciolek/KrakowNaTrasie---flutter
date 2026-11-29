// Powiadomienie użytkownika.

class Powiadomienie {
  Powiadomienie({required this.tresc, DateTime? data}) : data = data ?? DateTime.now();

  final String tresc;
  final DateTime data;
  bool _przeczytane = false;

  bool get przeczytane => _przeczytane;

  void oznaczJakoPrzeczytane() {
    _przeczytane = true;
  }
}
