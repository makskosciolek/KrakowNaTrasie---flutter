// Feedback od testerów (wersja przeglądarkowa): uwagi do UI, błędy, pomysły.

enum TypFeedbacku {
  ui('ui', 'UI'),
  bug('bug', 'Bug'),
  pomysl('pomysl', 'Pomysł'),
  inny('inny', 'Inny');

  const TypFeedbacku(this.rawValue, this.nazwa);

  /// Wartość w bazie (kolumna feedback.typ).
  final String rawValue;

  /// Etykieta w formularzu.
  final String nazwa;
}
