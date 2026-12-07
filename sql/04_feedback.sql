-- Kraków na Trasie – feedback od testerów (formularz obok telefonu w wersji WWW).
-- Uruchom w Supabase: SQL Editor → wklej → Run. Można uruchamiać wielokrotnie.
--
-- Co tworzy:
--   * tabelę public.feedback      – każdy (też gość) może DOPISAĆ, nikt z aplikacji nie może czytać
--   * bucket Storage „feedback”   – na opcjonalne zdjęcia (publiczny odczyt po linku, max 5 MB)
--
-- Odczyt: Table Editor → feedback albo zapytanie na końcu pliku.

-- MARK: Tabela

create table if not exists public.feedback (
    id           uuid primary key default gen_random_uuid(),
    utworzono    timestamptz not null default now(),
    typ          text not null check (typ in ('ui', 'bug', 'pomysl', 'inny')),
    nazwa        text not null check (char_length(nazwa) between 1 and 80),
    opis         text not null check (char_length(opis) between 1 and 2000),
    zdjecie_url  text,
    login        text,          -- login testera, jeśli był zalogowany (inaczej null = gość)
    platforma    text,          -- np. web / android / ios
    przeczytane  boolean not null default false  -- do odhaczania u siebie w panelu
);

create index if not exists feedback_utworzono_idx on public.feedback (utworzono desc);

alter table public.feedback enable row level security;

-- tylko INSERT – aplikacja nie może odczytać ani zmienić cudzych wpisów
drop policy if exists "feedback: kazdy moze dodac" on public.feedback;
create policy "feedback: kazdy moze dodac"
    on public.feedback for insert
    to anon, authenticated
    with check (przeczytane = false);

grant insert on public.feedback to anon, authenticated;

-- MARK: Storage – zdjęcia

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('feedback', 'feedback', true, 5242880, array['image/*'])
on conflict (id) do update
    set public = excluded.public,
        file_size_limit = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

-- wrzucać może każdy (tylko do tego bucketu); czytanie przez publiczny link,
-- bez polityki SELECT nie da się listować ani nadpisywać plików
drop policy if exists "feedback: upload zdjec" on storage.objects;
create policy "feedback: upload zdjec"
    on storage.objects for insert
    to anon, authenticated
    with check (bucket_id = 'feedback');

-- MARK: Odczyt (do wklejenia w SQL Editor)

-- select utworzono, typ, nazwa, opis, zdjecie_url, login, platforma
-- from public.feedback
-- where not przeczytane
-- order by utworzono desc;
--
-- update public.feedback set przeczytane = true where id = '...';
