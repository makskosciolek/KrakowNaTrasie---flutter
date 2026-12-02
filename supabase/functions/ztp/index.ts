// Funkcja Supabase „ztp” – pośrednik do danych na żywo ZTP Kraków (GTFS-RT).
//
// Po co: serwer gtfs.ztp.krakow.pl nie wysyła nagłówków CORS, więc przeglądarka
// (wersja WWW aplikacji) nie może pobrać pozycji pojazdów bezpośrednio.
// Funkcja pobiera plik z ZTP i oddaje go z nagłówkiem Access-Control-Allow-Origin.
// Wersja .exe tego nie potrzebuje – łączy się z ZTP bezpośrednio.
//
// Wdrożenie (panel Supabase): Edge Functions → Deploy a new function → Via Editor,
// nazwa: ztp, wklej ten plik, Deploy. Potem w ustawieniach funkcji wyłącz
// „Verify JWT with legacy secret” (dane ZTP są publiczne).

const DOZWOLONE = /^(VehiclePositions|TripUpdates)_[AT]\.pb$/;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });

  const plik = new URL(req.url).searchParams.get("plik") ?? "";
  if (!DOZWOLONE.test(plik)) {
    return new Response("Nieznany plik", { status: 400, headers: CORS });
  }

  const odp = await fetch(`https://gtfs.ztp.krakow.pl/${plik}`, { cache: "no-store" });
  return new Response(odp.body, {
    status: odp.status,
    headers: { ...CORS, "Content-Type": "application/octet-stream", "Cache-Control": "no-store" },
  });
});
