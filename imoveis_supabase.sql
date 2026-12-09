-- IMOTUR Imóveis – instalação no Supabase (SQL Editor → Run)
-- Não mexe nas tabelas do site de alojamentos (usa o prefixo imv_).

create table if not exists imv_content (
  id int primary key,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz default now()
);
create table if not exists imv_admins (email text primary key);
create table if not exists imv_enquiries (
  id bigserial primary key,
  created_at timestamptz default now(),
  prop_id text, prop_name text,
  kind text check (kind in ('visita','proposta','info')),
  name text, phone text, email text,
  visit_date text, offer numeric, msg text,
  status text not null default 'novo'
);
create table if not exists imv_submissions (
  id bigserial primary key,
  created_at timestamptz default now(),
  data jsonb not null,
  status text not null default 'novo'
);

create or replace function imv_is_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from imv_admins
                 where lower(email) = lower(coalesce(auth.jwt()->>'email','')));
$$;
grant execute on function imv_is_admin() to anon, authenticated;

alter table imv_content enable row level security;
alter table imv_admins enable row level security;
alter table imv_enquiries enable row level security;
alter table imv_submissions enable row level security;

drop policy if exists imv_content_read on imv_content;
drop policy if exists imv_content_ins on imv_content;
drop policy if exists imv_content_upd on imv_content;
create policy imv_content_read on imv_content for select using (true);
create policy imv_content_ins  on imv_content for insert with check (imv_is_admin());
create policy imv_content_upd  on imv_content for update using (imv_is_admin()) with check (imv_is_admin());

-- Público só pode ENVIAR pedidos/anúncios; só o admin lê, altera e apaga.
drop policy if exists imv_enq_ins on imv_enquiries;
drop policy if exists imv_enq_adm on imv_enquiries;
create policy imv_enq_ins on imv_enquiries for insert
  with check (length(coalesce(name,'')) between 1 and 120 and length(coalesce(msg,'')) <= 1500);
create policy imv_enq_adm on imv_enquiries for all using (imv_is_admin()) with check (imv_is_admin());

drop policy if exists imv_sub_ins on imv_submissions;
drop policy if exists imv_sub_adm on imv_submissions;
create policy imv_sub_ins on imv_submissions for insert
  with check (pg_column_size(data) < 2000000);
create policy imv_sub_adm on imv_submissions for all using (imv_is_admin()) with check (imv_is_admin());

-- Fotos dos imóveis (bucket público; só o admin carrega)
insert into storage.buckets (id, name, public) values ('imoveis','imoveis', true)
  on conflict (id) do nothing;
drop policy if exists imv_img_read on storage.objects;
drop policy if exists imv_img_ins on storage.objects;
drop policy if exists imv_img_del on storage.objects;
create policy imv_img_read on storage.objects for select using (bucket_id = 'imoveis');
create policy imv_img_ins  on storage.objects for insert with check (bucket_id = 'imoveis' and imv_is_admin());
create policy imv_img_del  on storage.objects for delete using (bucket_id = 'imoveis' and imv_is_admin());

-- ► Depois de correr o SQL: crie o utilizador em Authentication → Users
--   e registe o e-mail dele como administrador:
-- insert into imv_admins (email) values ('SEU_EMAIL@exemplo.com');
