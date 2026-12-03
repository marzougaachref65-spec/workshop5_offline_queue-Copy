-- Remote table used by the offline-first waiting room.
-- Run this in the Supabase SQL editor before launching with Supabase enabled.

create table if not exists public.clients (
  id text primary key,
  name text not null,
  lat double precision,
  lng double precision,
  created_at text not null
);

-- Realtime support for live remote updates.
alter publication supabase_realtime add table public.clients;

-- Classroom demo policies. Tighten these before using real data.
alter table public.clients enable row level security;

create policy "waiting room read" on public.clients
  for select using (true);

create policy "waiting room insert" on public.clients
  for insert with check (true);

create policy "waiting room update" on public.clients
  for update using (true) with check (true);

create policy "waiting room delete" on public.clients
  for delete using (true);
