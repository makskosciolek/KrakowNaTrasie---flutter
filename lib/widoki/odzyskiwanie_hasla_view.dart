// Odzyskiwanie hasła: 1) e-mail albo login → kod na e-mail, 2) kod + nowe hasło (dwa razy) → zalogowany.

import 'package:flutter/material.dart';

import '../baza/baza.dart';
import 'kolory.dart';
import 'stan_aplikacji.dart';
import 'wspolne.dart';

class OdzyskiwanieHaslaView extends StatefulWidget {
  const OdzyskiwanieHaslaView({super.key, this.emailLubLogin = ''});

  final String emailLubLogin;

  @override
  State<OdzyskiwanieHaslaView> createState() => _OdzyskiwanieHaslaViewState();
}

class _OdzyskiwanieHaslaViewState extends State<OdzyskiwanieHaslaView> {
  late final _dane = TextEditingController(text: widget.emailLubLogin);
  final _kod = TextEditingController(), _haslo = TextEditingController(), _powtorzone = TextEditingController();
  String? _email;
  String? _blad;
  bool _czekam = false;

  Future<void> _wyslij() async {
    setState(() {
      _czekam = true;
      _blad = null;
    });
    try {
      final e = await StanScope.read(context).wyslijKodResetu(_dane.text);
      setState(() => _email = e);
    } catch (e) {
      setState(() => _blad = komunikatBledu(e));
    } finally {
      if (mounted) setState(() => _czekam = false);
    }
  }

  Future<void> _ustaw() async {
    setState(() {
      _czekam = true;
      _blad = null;
    });
    try {
      await StanScope.read(context)
          .ustawNoweHaslo(email: _email!, kod: _kod.text, haslo: _haslo.text, powtorzoneHaslo: _powtorzone.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      setState(() => _blad = komunikatBledu(e));
    } finally {
      if (mounted) setState(() => _czekam = false);
    }
  }

  Widget _pole(TextEditingController c, String etykieta, {bool haslo = false, TextInputType? typ}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: haslo,
          keyboardType: typ,
          decoration: InputDecoration(labelText: etykieta, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final krok2 = _email != null;
    return Scaffold(
      appBar: pasekTytulu(context, tytul: 'Nie pamiętasz hasła?'),
      body: AbsorbPointer(
        absorbing: _czekam,
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Text(krok2 ? 'Wpisz kod z e-maila' : 'Odzyskaj dostęp',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
              krok2
                  ? 'Wysłaliśmy kod na adres $_email. Wpisz go i ustaw nowe hasło.'
                  : 'Podaj e-mail albo login – wyślemy kod do ustawienia nowego hasła.',
              style: TextStyle(color: Kolory.drugorzedny(context))),
          const SizedBox(height: 20),
          if (!krok2)
            _pole(_dane, 'E-mail albo login', typ: TextInputType.emailAddress)
          else ...[
            _pole(_kod, 'Kod z e-maila', typ: TextInputType.number),
            _pole(_haslo, 'Nowe hasło', haslo: true),
            _pole(_powtorzone, 'Powtórz hasło', haslo: true),
          ],
          if (_blad != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_blad!, style: TextStyle(color: Kolory.czerwony(context))),
            ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _czekam ? null : (krok2 ? _ustaw : _wyslij),
            child: _czekam
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(krok2 ? 'Ustaw nowe hasło' : 'Wyślij kod'),
          ),
          if (krok2) TextButton(onPressed: _czekam ? null : _wyslij, child: const Text('Wyślij kod ponownie')),
        ]),
      ),
    );
  }
}
