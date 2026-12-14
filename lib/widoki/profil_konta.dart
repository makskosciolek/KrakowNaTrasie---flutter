// Profil konta: awatar (zdjęcie w tabeli „awatary”, sql/08), edycja loginu i e-maila oraz wniosek
// o weryfikację zawodową (kierowca / motorniczy → rola Kierowca po zatwierdzeniu przez administratora).

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show UserAttributes;

import '../baza/baza.dart';
import '../model/formatowanie_daty.dart';
import '../model/uzytkownicy.dart';
import 'kolory.dart';
import 'stan_aplikacji.dart';
import 'wspolne.dart';

/// Zdjęcia kont pobrane z bazy (pamięć sesji).
class ZdjeciaKont extends ChangeNotifier {
  ZdjeciaKont._();

  static final wspolne = ZdjeciaKont._();

  final Map<String, Uint8List?> _obrazy = {};
  final Set<String> _pobrane = {};

  Uint8List? obraz(String id) => _obrazy[id];

  Future<void> wczytaj(String id) async {
    if (!_pobrane.add(id)) return;
    try {
      final List<dynamic> wynik = await supabase.from('awatary').select('jpeg').eq('konto', id).limit(1);
      if (wynik.isNotEmpty) {
        final tekst = (wynik.first as Map<String, dynamic>)['jpeg'] as String?;
        if (tekst != null) {
          _obrazy[id] = base64Decode(tekst);
          notifyListeners();
        }
      }
    } catch (_) {
      _pobrane.remove(id);
    }
  }

  void ustaw(String id, Uint8List? obraz) {
    _pobrane.add(id);
    _obrazy[id] = obraz;
    notifyListeners();
  }
}

/// Okrągły awatar: zdjęcie konta albo pierwsza litera loginu.
class AwatarKonta extends StatefulWidget {
  const AwatarKonta({super.key, required this.konto, required this.rozmiar, this.podglad, this.usun = false});

  final Uzytkownik konto;
  final double rozmiar;
  final Uint8List? podglad;
  final bool usun;

  @override
  State<AwatarKonta> createState() => _AwatarKontaState();
}

class _AwatarKontaState extends State<AwatarKonta> {
  final _zdjecia = ZdjeciaKont.wspolne;

  @override
  void initState() {
    super.initState();
    _zdjecia.addListener(_zmiana);
    final id = widget.konto.id;
    if (id != null) _zdjecia.wczytaj(id);
  }

  @override
  void dispose() {
    _zdjecia.removeListener(_zmiana);
    super.dispose();
  }

  void _zmiana() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.konto.id;
    final obraz = widget.usun ? null : (widget.podglad ?? (id == null ? null : _zdjecia.obraz(id)));
    final r = widget.rozmiar;
    return Container(
      width: r,
      height: r,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Kolory.markaCiemny, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: obraz != null
          ? Image.memory(obraz, width: r, height: r, fit: BoxFit.cover)
          : Text(widget.konto.login.isEmpty ? '?' : widget.konto.login.substring(0, 1).toUpperCase(),
              style: TextStyle(color: Colors.white, fontSize: r * 0.43, fontWeight: FontWeight.bold)),
    );
  }
}

bool poprawnyEmail(String adres) => adres.length <= 254 && RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(adres);

class ProfilKonta extends StatefulWidget {
  const ProfilKonta({super.key, required this.konto, required this.email, required this.odswiez});

  final Uzytkownik konto;
  final String email;
  final Future<void> Function() odswiez;

  @override
  State<ProfilKonta> createState() => _ProfilKontaState();
}

class _ProfilKontaState extends State<ProfilKonta> {
  bool _edycja = false;
  final _login = TextEditingController();
  final _adres = TextEditingController();
  Uint8List? _jpeg;
  bool _usun = false;
  bool _zapis = false;
  bool _odczyt = false;

  Uzytkownik get _profil {
    final aktualny = StanScope.read(context).zalogowany;
    return aktualny != null && aktualny.id == widget.konto.id ? aktualny : widget.konto;
  }

  @override
  void dispose() {
    _login.dispose();
    _adres.dispose();
    super.dispose();
  }

  void _komunikat(String tekst) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Profil'),
          content: Text(tekst),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );

  void _zakoncz() => setState(() {
        _edycja = false;
        _jpeg = null;
        _usun = false;
      });

  /// Zdjęcie z dysku / galerii → miniatura 480 px, JPEG (do 262 500 bajtów – limit w bazie).
  Future<void> _wybierzZdjecie() async {
    setState(() => _odczyt = true);
    try {
      final plik = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (plik == null) return;
      final dane = await plik.readAsBytes();
      final obraz = img.decodeImage(dane);
      if (obraz == null) throw Exception();
      final zorientowany = img.bakeOrientation(obraz);
      final mniejszy = zorientowany.width >= zorientowany.height
          ? (zorientowany.width > 480 ? img.copyResize(zorientowany, width: 480) : zorientowany)
          : (zorientowany.height > 480 ? img.copyResize(zorientowany, height: 480) : zorientowany);
      final jpeg = Uint8List.fromList(img.encodeJpg(mniejszy, quality: 75));
      if (jpeg.length > 262500) throw Exception();
      if (mounted) {
        setState(() {
          _jpeg = jpeg;
          _usun = false;
        });
      }
    } catch (_) {
      _komunikat('Nie udało się przygotować zdjęcia. Wybierz inne.');
    } finally {
      if (mounted) setState(() => _odczyt = false);
    }
  }

  Future<void> _zapisz() async {
    final id = _profil.id;
    if (id == null || _zapis) return;
    final stan = StanScope.read(context);
    setState(() => _zapis = true);
    final nazwa = _login.text.trim();
    final mail = _adres.text.trim();
    var zmienionoProfil = false;
    try {
      stan.rejestr.sprawdzLogin(nazwa);
      if (!poprawnyEmail(mail)) {
        _komunikat('Wpisz poprawny adres e-mail.');
        return;
      }
      if (supabase.auth.currentUser?.id != id) {
        _komunikat('Zaloguj się ponownie.');
        return;
      }
      if (nazwa != _profil.login || _usun || _jpeg != null) {
        final obraz = _usun ? '' : (_jpeg == null ? '-' : base64Encode(_jpeg!));
        await supabase.rpc('zapisz_moj_profil', params: {'p_login': nazwa, 'p_zdjecie': obraz});
        zmienionoProfil = true;
        if (obraz != '-') ZdjeciaKont.wspolne.ustaw(id, _usun ? null : _jpeg);
        final nowy = await BazaUzytkownikow.pobierzProfil(id);
        if (stan.zalogowany?.id == id) stan.zalogowany = nowy;
      }
      if (mail != widget.email) {
        final wynik = await supabase.auth.updateUser(UserAttributes(email: mail));
        _komunikat(wynik.user?.email == mail
            ? 'Adres e-mail został zmieniony.'
            : 'Sprawdź skrzynki e-mail i potwierdź zmianę adresu.');
      }
      await widget.odswiez();
      _zakoncz();
    } catch (e) {
      if (zmienionoProfil) await widget.odswiez();
      final powod = '$e'.contains('23505') ? 'Ten login jest już zajęty.' : komunikatBledu(e);
      _komunikat('${zmienionoProfil ? 'Profil zapisano. Nie udało się zakończyć wszystkich zmian. ' : ''}$powod');
    } finally {
      if (mounted) setState(() => _zapis = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    StanScope.of(context);
    final profil = _profil;
    final zajety = _zapis || _odczyt;
    final maZdjecie = _jpeg != null || (profil.id != null && ZdjeciaKont.wspolne.obraz(profil.id!) != null);
    Widget wiersz(String etykieta, String wartosc) => ListTile(
          title: Text(etykieta),
          trailing: Text(wartosc, style: TextStyle(color: Kolory.drugorzedny(context))),
        );
    return Scaffold(
      appBar: pasekTytulu(
        context,
        tytul: _edycja ? 'Edytuj dane' : 'Mój profil',
        leading: _edycja ? TextButton(onPressed: _zakoncz, child: const Text('Anuluj')) : null,
        leadingWidth: _edycja ? 90 : null,
        akcje: [
          if (_edycja)
            TextButton(
                onPressed: zajety ? null : _zapisz,
                child: const Text('Zapisz', style: TextStyle(fontWeight: FontWeight.bold))),
        ],
      ),
      body: AbsorbPointer(
        absorbing: zajety,
        child: Stack(children: [
          ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(children: [
                  AwatarKonta(konto: profil, rozmiar: 96, podglad: _jpeg, usun: _usun),
                  const SizedBox(height: 12),
                  if (_edycja) ...[
                    TextButton.icon(
                        onPressed: _wybierzZdjecie, icon: const Icon(Icons.photo), label: const Text('Wybierz zdjęcie')),
                    if (!_usun && maZdjecie)
                      TextButton(
                        onPressed: () => setState(() {
                          _jpeg = null;
                          _usun = true;
                        }),
                        child: Text('Usuń zdjęcie', style: TextStyle(color: Kolory.czerwony(context))),
                      ),
                  ] else ...[
                    Text(profil.login, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => setState(() {
                        _login.text = profil.login;
                        _adres.text = widget.email;
                        _edycja = true;
                      }),
                      icon: const Icon(Icons.edit, size: 16),
                      label: const Text('Edytuj dane'),
                    ),
                  ],
                ]),
              ),
            ),
            SekcjaListy(naglowek: 'Dane logowania', children: [
              if (_edycja) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                      controller: _login, decoration: const InputDecoration(labelText: 'Login', border: InputBorder.none)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                      controller: _adres,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'E-mail', border: InputBorder.none)),
                ),
              ] else ...[
                wiersz('Login', profil.login),
                wiersz('E-mail', widget.email.isEmpty ? '—' : widget.email),
              ],
            ]),
            const SizedBox(height: 16),
            SekcjaListy(naglowek: 'Konto', children: [
              wiersz('Rola', profil.etykietaRoli()),
              wiersz('Zweryfikowany', profil.jestZweryfikowany ? 'Tak' : 'Nie'),
              wiersz('Waga głosu', '×${profil.wagaGlosu()}'),
              wiersz('Konto od', profil.utworzono == null ? '—' : dataDluga(profil.utworzono!)),
            ]),
          ]),
          if (zajety) const Center(child: CircularProgressIndicator()),
        ]),
      ),
    );
  }
}

/// Wniosek o weryfikację zawodową (kierowca / motorniczy) – rozpatruje administrator bazy (sql/08).
class WeryfikacjaKierowcy extends StatefulWidget {
  const WeryfikacjaKierowcy({super.key, required this.id});

  final String id;

  @override
  State<WeryfikacjaKierowcy> createState() => _WeryfikacjaKierowcyState();
}

class _WeryfikacjaKierowcyState extends State<WeryfikacjaKierowcy> {
  String _stanowisko = 'Kierowca';
  final _osoba = TextEditingController(), _przewoznik = TextEditingController(), _email = TextEditingController();
  String? _status;
  String? _blad;
  bool _potwierdzam = false;
  bool _czekam = true;
  bool _wczytano = false;

  @override
  void initState() {
    super.initState();
    _odswiez();
  }

  @override
  void dispose() {
    _osoba.dispose();
    _przewoznik.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _odswiez() async {
    setState(() {
      _czekam = true;
      _blad = null;
    });
    try {
      final List<dynamic> wynik = await supabase
          .from('wnioski_kierowcow')
          .select('status')
          .eq('konto', widget.id)
          .order('utworzono', ascending: false)
          .limit(1);
      _status = wynik.isEmpty ? null : (wynik.first as Map<String, dynamic>)['status'] as String?;
      _wczytano = true;
    } catch (_) {
      _blad = 'Nie udało się pobrać statusu weryfikacji. Spróbuj ponownie.';
    } finally {
      if (mounted) setState(() => _czekam = false);
    }
  }

  bool get _poprawne {
    final o = _osoba.text.trim(), p = _przewoznik.text.trim();
    return _potwierdzam &&
        poprawnyEmail(_email.text.trim()) &&
        o.length >= 3 &&
        o.length <= 100 &&
        p.length >= 2 &&
        p.length <= 100;
  }

  Future<void> _wyslij() async {
    if (_czekam) return;
    setState(() {
      _czekam = true;
      _blad = null;
    });
    try {
      if (supabase.auth.currentUser?.id != widget.id) {
        setState(() => _blad = 'Zaloguj się ponownie.');
        return;
      }
      await supabase.from('wnioski_kierowcow').insert({
        'stanowisko': _stanowisko,
        'osoba': _osoba.text.trim(),
        'przewoznik': _przewoznik.text.trim(),
        'email': _email.text.trim(),
      });
      setState(() => _status = 'Oczekuje');
    } catch (_) {
      await _odswiez();
      if (_status != 'Oczekuje' && _status != 'Zatwierdzony') {
        setState(() => _blad = 'Nie udało się wysłać wniosku. Sprawdź dane i spróbuj ponownie.');
      }
    } finally {
      if (mounted) setState(() => _czekam = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drugorzedny = TextStyle(fontSize: 12, color: Kolory.drugorzedny(context));
    Widget pole(TextEditingController c, String etykieta, {TextInputType? klawiatura}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: c,
            keyboardType: klawiatura,
            decoration: InputDecoration(labelText: etykieta, border: InputBorder.none),
            onChanged: (_) => setState(() {}),
          ),
        );
    return Scaffold(
      appBar: pasekTytulu(context, tytul: 'Weryfikacja zawodowa'),
      body: AbsorbPointer(
        absorbing: _czekam,
        child: Stack(children: [
          RefreshIndicator(
            onRefresh: _odswiez,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
              if (_status != null) ...[
                SekcjaListy(naglowek: 'Status wniosku', children: [
                  ListTile(
                    leading: Icon(_status == 'Zatwierdzony' ? Icons.verified : Icons.description_outlined),
                    title: Text(_status!),
                  ),
                  if (_status == 'Oczekuje')
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text('Wniosek czeka na sprawdzenie przez administratora. W razie potrzeby skontaktujemy '
                          'się przez służbowy e-mail.'),
                    )
                  else if (_status == 'Odrzucony')
                    const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text('Sprawdź dane i złóż nowy wniosek.')),
                ]),
                const SizedBox(height: 16),
              ],
              if (_wczytano && (_status == null || _status == 'Odrzucony')) ...[
                SekcjaListy(
                  naglowek: 'Dane do weryfikacji',
                  stopka: Text(
                      'Dane trafią do administratora w celu potwierdzenia zatrudnienia. Nie będą widoczne na publicznym '
                      'profilu. Nie podawaj numerów dokumentów.',
                      style: drugorzedny),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'Kierowca', label: Text('Kierowca')),
                          ButtonSegment(value: 'Motorniczy', label: Text('Motorniczy')),
                        ],
                        selected: {_stanowisko},
                        onSelectionChanged: (w) => setState(() => _stanowisko = w.first),
                      ),
                    ),
                    pole(_osoba, 'Imię i nazwisko'),
                    pole(_przewoznik, 'Przewoźnik, np. MPK Kraków'),
                    pole(_email, 'Służbowy e-mail', klawiatura: TextInputType.emailAddress),
                  ],
                ),
                const SizedBox(height: 16),
                SekcjaListy(children: [
                  SwitchListTile(
                    title: const Text('Potwierdzam, że podane dane są prawdziwe'),
                    value: _potwierdzam,
                    onChanged: (v) => setState(() => _potwierdzam = v),
                  ),
                  ListTile(
                    enabled: _poprawne,
                    title: Text('Wyślij wniosek',
                        style: TextStyle(color: _poprawne ? Kolory.marka(context) : Kolory.drugorzedny(context))),
                    onTap: _poprawne ? _wyslij : null,
                  ),
                ]),
              ],
              if (_blad != null) ...[
                const SizedBox(height: 16),
                SekcjaListy(children: [
                  Padding(padding: const EdgeInsets.all(12), child: Text(_blad!, style: TextStyle(color: Kolory.akcent(context)))),
                  ListTile(title: const Text('Sprawdź status ponownie'), onTap: _odswiez),
                ]),
              ],
            ]),
          ),
          if (_czekam) const Center(child: CircularProgressIndicator()),
        ]),
      ),
    );
  }
}
