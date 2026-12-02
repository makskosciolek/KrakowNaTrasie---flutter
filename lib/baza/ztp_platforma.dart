// Różnice między komputerem (.exe) a przeglądarką przy rozkładzie ZTP:
// zapis paczek na dysk i parsowanie w osobnym wątku są tylko na komputerze.
export 'ztp_platforma_web.dart' if (dart.library.io) 'ztp_platforma_io.dart';
