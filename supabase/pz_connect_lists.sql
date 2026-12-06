-- Connect Lists (Reports > Connect Lists). One row per list; items is a JSON
-- array of {id, member_id, name, status, value, done}. Lists are soft-deleted
-- (deleted = true) so a mistaken delete can be restored.
create table if not exists public.pz_connect_lists (
  id text primary key,
  topic text not null,
  color text not null default '#0071e3',
  manager text not null default '',
  due date,
  why text not null default '',
  measure_label text not null default '',
  measure_type text not null default 'number' check (measure_type in ('number','percent')),
  items jsonb not null default '[]'::jsonb,
  deleted boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.pz_connect_lists enable row level security;
create policy pz_connect_lists_select on public.pz_connect_lists for select to anon, authenticated using (true);
create policy pz_connect_lists_insert on public.pz_connect_lists for insert to anon, authenticated with check (true);
create policy pz_connect_lists_update on public.pz_connect_lists for update to anon, authenticated using (true) with check (true);
alter publication supabase_realtime add table public.pz_connect_lists;
