import 'package:flutter/material.dart';
import 'odzyskiwanie_hasla_view.dart';

import '../baza/baza.dart';
import 'elementy_formularza.dart';
import 'kolory.dart';
import 'rejestracja_view.dart';
import 'stan_aplikacji.dart';
import 'wspolne.dart';

/// Logowanie przez Supabase Auth (e-mail lub login + hasło).
/// Bez limitu prób – po błędzie można po prostu spróbować jeszcze raz.
class LogowanieView extends StatefulWidget {
  const LogowanieView({super.key});

  @override
  State<LogowanieView> createState() => _LogowanieViewState();
}

class _LogowanieViewState extends State<LogowanieView> {
  final _email = TextEditingController();
  final _haslo = TextEditingController();
  final _fokusEmail = FocusNode();
  final _fokusHaslo = FocusNode();

  String? _blad;
  bool _trwa = false; // czekamy na odpowiedź z bazy

  bool get _wszystkoWpisane => _email.text.isNotEmpty && _haslo.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fokusEmail.requestFocus();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _haslo.dispose();
    _fokusEmail.dispose();
    _fokusHaslo.dispose();
    super.dispose();
  }

  Future<void> _zaloguj() async {
    FocusScope.of(context).unfocus();
    final stan = StanScope.read(context);
    setState(() => _trwa = true);
    try {
      await stan.zaloguj(emailLubLogin: _email.text, haslo: _haslo.text);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _blad = komunikatBledu(error);
        _haslo.text = ''; // błędne hasło czyścimy, można próbować dalej
      });
      _fokusHaslo.requestFocus();
    } finally {
      // wykona się na końcu funkcji, cokolwiek się stanie
      if (mounted) setState(() => _trwa = false);
    }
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
                  tytul: 'Witaj ponownie',
                  podtytul: 'Zaloguj się, aby zgłaszać utrudnienia i głosować.'),
              const SizedBox(height: 20),
              PoleFormularza(
                tytul: 'E-mail lub login',
                ikona: Icons.person,
                kontroler: _email,
                fokus: _fokusEmail,
                bledne: _blad != null,
                klawiatura: TextInputType.emailAddress,
                autofill: AutofillHints.username,
                akcjaKlawiatury: TextInputAction.next,
                poZatwierdzeniu: () => _fokusHaslo.requestFocus(),
                poZmianie: (_) => setState(() => _blad = null),
              ),
              const SizedBox(height: 12),
              PoleFormularza(
                tytul: 'Hasło',
                ikona: Icons.lock,
                kontroler: _haslo,
                fokus: _fokusHaslo,
                haslo: true,
                bledne: _blad != null,
                autofill: AutofillHints.password,
                akcjaKlawiatury: TextInputAction.go,
                poZatwierdzeniu: () {
                  if (_wszystkoWpisane && !_trwa) _zaloguj();
                },
                poZmianie: (tekst) => setState(() {
                  if (tekst.isNotEmpty) _blad = null;
                }),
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
                tytul: 'Zaloguj się',
                trwa: _trwa,
                wlaczony: _wszystkoWpisane && !_trwa,
                przezroczysty: !_wszystkoWpisane,
                akcja: _zaloguj,
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => przejdz(context, (_) => OdzyskiwanieHaslaView(emailLubLogin: _email.text)),
                  child: const Text('Nie pamiętasz hasła?'),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Nie masz konta?',
                      style: TextStyle(fontSize: 15, color: Kolory.drugorzedny(context))),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => przejdz(context, (_) => const RejestracjaView()),
                    child: Text('Załóż konto',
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
