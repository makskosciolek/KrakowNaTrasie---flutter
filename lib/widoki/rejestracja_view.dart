import 'package:flutter/material.dart';

import '../baza/baza.dart';
import 'elementy_formularza.dart';
import 'kolory.dart';
import 'logowanie_view.dart';
import 'stan_aplikacji.dart';
import 'wspolne.dart';

/// Rejestracja: konto w Supabase Auth + profil w tabeli `uzytkownicy`.
/// Warunki loginu i hasła sprawdzane na bieżąco (te same reguły co RejestrUzytkownikow).
class RejestracjaView extends StatefulWidget {
  const RejestracjaView({super.key});

  @override
  State<RejestracjaView> createState() => _RejestracjaViewState();
}

class _RejestracjaViewState extends State<RejestracjaView> {
  final _email = TextEditingController();
  final _login = TextEditingController();
  final _haslo = TextEditingController();
  final _powtorzoneHaslo = TextEditingController();
  final _fokusEmail = FocusNode();
  final _fokusLogin = FocusNode();
  final _fokusHaslo = FocusNode();
  final _fokusPowtorz = FocusNode();

  String? _blad;
  bool _trwa = false;

  bool get _wszystkoWpisane =>
      _email.text.isNotEmpty &&
      _login.text.isNotEmpty &&
      _haslo.text.isNotEmpty &&
      _powtorzoneHaslo.text.isNotEmpty;

  // Warunki pokazywane na żywo pod hasłem
  List<(String, bool)> get _warunki {
    final haslo = _haslo.text;
    final dlugosc = haslo.runes.length;
    return [
      ('8–64 znaki', dlugosc >= 8 && dlugosc <= 64),
      ('Co najmniej jedna cyfra', RegExp(r'\p{N}', unicode: true).hasMatch(haslo)),
      ('Co najmniej jedna wielka litera', RegExp(r'\p{Lu}', unicode: true).hasMatch(haslo)),
      ('Bez spacji', haslo.isNotEmpty && !RegExp(r'\s').hasMatch(haslo)),
      ('Hasła są takie same', _powtorzoneHaslo.text.isNotEmpty && haslo == _powtorzoneHaslo.text),
    ];
  }

  @override
  void dispose() {
    for (final k in [_email, _login, _haslo, _powtorzoneHaslo]) {
      k.dispose();
    }
    for (final f in [_fokusEmail, _fokusLogin, _fokusHaslo, _fokusPowtorz]) {
      f.dispose();
    }
    super.dispose();
  }

  void _zmiana(String _) => setState(() => _blad = null);

  Future<void> _zarejestruj() async {
    FocusScope.of(context).unfocus();
    final stan = StanScope.read(context);
    setState(() => _trwa = true);
    try {
      final zalogowano = await stan.zarejestruj(
        email: _email.text,
        login: _login.text,
        haslo: _haslo.text,
        powtorzoneHaslo: _powtorzoneHaslo.text,
      );
      if (!zalogowano && mounted) {
        setState(() => _trwa = false);
        await _pokazPotwierdzEmail();
      }
    } catch (error) {
      if (mounted) setState(() => _blad = komunikatBledu(error));
    } finally {
      if (mounted) setState(() => _trwa = false);
    }
  }

  Future<void> _pokazPotwierdzEmail() async {
    await showDialog<void>(
      context: context,
      builder: (kontekst) => AlertDialog(
        title: const Text('Potwierdź e-mail'),
        content: Text('Wysłaliśmy link na ${_email.text}. Kliknij go, a potem zaloguj się.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(kontekst).pop(), child: const Text('OK')),
        ],
      ),
    );
    if (mounted) Navigator.of(context).maybePop(); // dismiss()
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Kolory.tloAplikacji(context),
      appBar: pasekTytulu(context),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            children: [
              const NaglowekFormularza(
                  tytul: 'Załóż konto',
                  podtytul: 'Dołącz do społeczności, która informuje o utrudnieniach w Krakowie.'),
              const SizedBox(height: 20),
              PoleFormularza(
                tytul: 'E-mail',
                ikona: Icons.email,
                kontroler: _email,
                fokus: _fokusEmail,
                klawiatura: TextInputType.emailAddress,
                autofill: AutofillHints.email,
                poZatwierdzeniu: () => _fokusLogin.requestFocus(),
                poZmianie: _zmiana,
              ),
              const SizedBox(height: 12),
              PoleFormularza(
                tytul: 'Login (nazwa wyświetlana)',
                ikona: Icons.alternate_email,
                kontroler: _login,
                fokus: _fokusLogin,
                autofill: AutofillHints.username,
                poZatwierdzeniu: () => _fokusHaslo.requestFocus(),
                poZmianie: _zmiana,
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text('3–20 znaków: litery, cyfry i _',
                      style: TextStyle(fontSize: 13, color: Kolory.drugorzedny(context))),
                ),
              ),
              const SizedBox(height: 12),
              PoleFormularza(
                tytul: 'Hasło',
                ikona: Icons.lock,
                kontroler: _haslo,
                fokus: _fokusHaslo,
                haslo: true,
                autofill: AutofillHints.newPassword,
                poZatwierdzeniu: () => _fokusPowtorz.requestFocus(),
                poZmianie: _zmiana,
              ),
              const SizedBox(height: 12),
              PoleFormularza(
                tytul: 'Powtórz hasło',
                ikona: Icons.lock_reset,
                kontroler: _powtorzoneHaslo,
                fokus: _fokusPowtorz,
                haslo: true,
                autofill: AutofillHints.newPassword,
                akcjaKlawiatury: TextInputAction.join,
                poZatwierdzeniu: () {
                  if (_wszystkoWpisane && !_trwa) _zarejestruj();
                },
                poZmianie: _zmiana,
              ),
              const SizedBox(height: 20),

              // Warunki hasła – ptaszki zapalają się podczas pisania
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Kolory.tloKarty(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, w) in _warunki.indexed) ...[
                      if (i > 0) const SizedBox(height: 6),
                      WierszWarunku(tekst: w.$1, spelniony: w.$2),
                    ],
                  ],
                ),
              ),

              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: _blad == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: KomunikatBledu(tekst: _blad!),
                      ),
              ),
              const SizedBox(height: 20),
              PrzyciskGlowny(
                tytul: 'Załóż konto',
                trwa: _trwa,
                wlaczony: _wszystkoWpisane && !_trwa,
                przezroczysty: !_wszystkoWpisane,
                akcja: _zarejestruj,
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Masz już konto?',
                      style: TextStyle(fontSize: 15, color: Kolory.drugorzedny(context))),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => przejdz(context, (_) => const LogowanieView()),
                    child: Text('Zaloguj się',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Kolory.marka(context))),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
