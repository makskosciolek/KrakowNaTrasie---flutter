// Formatowanie dat po polsku – odpowiednik `Date.formatted(...)` ze Swifta.

String _dwa(int n) => n.toString().padLeft(2, '0');

const _miesiaceDopelniacz = [
  'stycznia', 'lutego', 'marca', 'kwietnia', 'maja', 'czerwca',
  'lipca', 'sierpnia', 'września', 'października', 'listopada', 'grudnia',
];

const _miesiaceSkrot = [
  'sty', 'lut', 'mar', 'kwi', 'maj', 'cze', 'lip', 'sie', 'wrz', 'paź', 'lis', 'gru',
];

/// `date.formatted()` – np. „29.11.2026, 22:39”.
String dataICzas(DateTime d) {
  final l = d.toLocal();
  return '${_dwa(l.day)}.${_dwa(l.month)}.${l.year}, ${_dwa(l.hour)}:${_dwa(l.minute)}';
}

/// `formatted(date: .abbreviated, time: .shortened)` – np. „29 lis 2026, 22:39”.
String dataSkroconaICzas(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${_miesiaceSkrot[l.month - 1]} ${l.year}, ${_dwa(l.hour)}:${_dwa(l.minute)}';
}

/// `formatted(date: .long, time: .omitted)` – np. „29 listopada 2026”.
String dataDluga(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${_miesiaceDopelniacz[l.month - 1]} ${l.year}';
}

/// `formatted(date: .omitted, time: .shortened)` – np. „22:39”.
String godzina(DateTime d) {
  final l = d.toLocal();
  return '${_dwa(l.hour)}:${_dwa(l.minute)}';
}

/// `Text(data, style: .timer)` – czas do/od podanej chwili, np. „59:12” albo „1:02:03”.
String licznik(DateTime cel, [DateTime? teraz]) {
  final roznica = cel.difference(teraz ?? DateTime.now()).abs();
  final s = roznica.inSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sek = s % 60;
  return h > 0 ? '$h:${_dwa(m)}:${_dwa(sek)}' : '$m:${_dwa(sek)}';
}

String _odmiana(int n, String jeden, String kilka, String wiele) {
  if (n == 1) return jeden;
  final r10 = n % 10;
  final r100 = n % 100;
  if (r10 >= 2 && r10 <= 4 && (r100 < 12 || r100 > 14)) return kilka;
  return wiele;
}

/// `formatted(.relative(presentation: .named))` – np. „5 minut temu”, „wczoraj”.
String wzglednie(DateTime d, [DateTime? teraz]) {
  final roznica = (teraz ?? DateTime.now()).difference(d);
  final przyszlosc = roznica.isNegative;
  final r = roznica.abs();
  String opis;
  if (r.inSeconds < 60) {
    return 'teraz';
  } else if (r.inMinutes < 60) {
    final n = r.inMinutes;
    opis = '$n ${_odmiana(n, 'minutę', 'minuty', 'minut')}';
  } else if (r.inHours < 24) {
    final n = r.inHours;
    opis = '$n ${_odmiana(n, 'godzinę', 'godziny', 'godzin')}';
  } else if (r.inDays == 1) {
    return przyszlosc ? 'jutro' : 'wczoraj';
  } else if (r.inDays < 7) {
    final n = r.inDays;
    opis = '$n ${_odmiana(n, 'dzień', 'dni', 'dni')}';
  } else if (r.inDays < 30) {
    final n = r.inDays ~/ 7;
    opis = '$n ${_odmiana(n, 'tydzień', 'tygodnie', 'tygodni')}';
  } else if (r.inDays < 365) {
    final n = r.inDays ~/ 30;
    opis = '$n ${_odmiana(n, 'miesiąc', 'miesiące', 'miesięcy')}';
  } else {
    final n = r.inDays ~/ 365;
    opis = '$n ${_odmiana(n, 'rok', 'lata', 'lat')}';
  }
  return przyszlosc ? 'za $opis' : '$opis temu';
}
