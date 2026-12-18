-- GeoCapture PPHPZ v2 — run once in a NEW Supabase project SQL Editor.
begin;
create schema if not exists extensions;
create extension if not exists postgis with schema extensions;
create table public.gc_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table public.gc_projects (
  id uuid primary key default gen_random_uuid(),
  name text not null check(length(name) between 1 and 150),
  programme text not null check(programme in ('Housing','Agriculture','Water and sanitation','Climate change','Solid waste management','Land governance','Other')),
  categories text[] not null default array['Other']::text[],
  created_at timestamptz not null default now()
);
create table public.gc_members (
  project_id uuid references public.gc_projects(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  role text not null check(role in ('collector','supervisor')),
  primary key(project_id,user_id)
);
create table public.gc_records (
  project_id uuid references public.gc_projects(id) on delete restrict,
  record_id text not null check(record_id ~ '^GC-[A-Za-z0-9_-]{1,100}$'),
  collector_id uuid not null references auth.users(id),
  title text not null default '',
  category text not null,
  latitude double precision not null check(latitude between -90 and 90),
  longitude double precision not null check(longitude between -180 and 180),
  accuracy_m double precision check(accuracy_m >= 0),
  altitude_m double precision,
  location_source text not null check(location_source in ('gps','manual')),
  notes text not null default '',
  photo_path text not null,
  captured_at timestamptz not null,
  updated_at timestamptz not null,
  synced_at timestamptz not null default now(),
  location extensions.geography(Point,4326) generated always as
    (extensions.st_setsrid(extensions.st_makepoint(longitude,latitude),4326)::extensions.geography) stored,
  primary key(project_id,record_id),
  check(photo_path = project_id::text || '/' || collector_id::text || '/' || record_id || '.jpg')
);
create index gc_records_location_idx on public.gc_records using gist(location);
create index gc_records_project_date_idx on public.gc_records(project_id,captured_at desc);
create or replace function public.gc_is_admin() returns boolean
language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.gc_admins where user_id=(select auth.uid())) $$;
create or replace function public.gc_project_role(p uuid) returns text
language sql stable security definer set search_path='' as
$$ select case when public.gc_is_admin() then 'admin' else
 (select role from public.gc_members where project_id=p and user_id=(select auth.uid())) end $$;
-- Only an existing administrator may assign already-provisioned Auth users.
create or replace function public.gc_assign_member(p uuid, member_email text, member_role text) returns void
language plpgsql security definer set search_path='' as $$
declare u uuid;
begin
 if not public.gc_is_admin() then raise exception 'Administrator required'; end if;
 if member_role not in ('collector','supervisor') then raise exception 'Invalid role'; end if;
 select id into u from auth.users where lower(email)=lower(trim(member_email));
 if u is null then raise exception 'Create or invite this user in Supabase Auth first'; end if;
 insert into public.gc_members(project_id,user_id,role) values(p,u,member_role)
 on conflict(project_id,user_id) do update set role=excluded.role;
end $$;
alter table public.gc_admins enable row level security;
alter table public.gc_projects enable row level security;
alter table public.gc_members enable row level security;
alter table public.gc_records enable row level security;
revoke all on public.gc_admins,public.gc_projects,public.gc_members,public.gc_records from anon,authenticated;
grant select,insert,update on public.gc_projects to authenticated;
grant select,insert,update on public.gc_records to authenticated;
grant select on public.gc_members to authenticated;
revoke all on function public.gc_is_admin(),public.gc_project_role(uuid),public.gc_assign_member(uuid,text,text) from public,anon;
grant execute on function public.gc_is_admin(),public.gc_project_role(uuid),public.gc_assign_member(uuid,text,text) to authenticated;
create policy gc_project_read on public.gc_projects for select to authenticated
 using(public.gc_project_role(id) is not null);
create policy gc_project_insert on public.gc_projects for insert to authenticated
 with check(public.gc_is_admin());
create policy gc_project_update on public.gc_projects for update to authenticated
 using(public.gc_is_admin()) with check(public.gc_is_admin());
create policy gc_members_read on public.gc_members for select to authenticated
 using(public.gc_is_admin() or user_id=(select auth.uid()));
create policy gc_records_read on public.gc_records for select to authenticated
 using(public.gc_project_role(project_id) in ('admin','supervisor') or
 (public.gc_project_role(project_id)='collector' and collector_id=(select auth.uid())));
create policy gc_records_insert on public.gc_records for insert to authenticated
 with check(public.gc_project_role(project_id) in ('admin','supervisor','collector') and collector_id=(select auth.uid()));
create policy gc_records_update on public.gc_records for update to authenticated
 using(public.gc_project_role(project_id) is not null and collector_id=(select auth.uid()))
 with check(public.gc_project_role(project_id) is not null and collector_id=(select auth.uid()));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('geocapture-photos','geocapture-photos',false,5242880,array['image/jpeg'])
 on conflict(id) do nothing;
-- Validate the project path without casting untrusted filenames to UUID.
create or replace function public.gc_photo_role(path text) returns text
language sql stable security definer set search_path='' as $$
 select public.gc_project_role(id) from public.gc_projects
 where id::text=split_part(path,'/',1)
$$;
revoke all on function public.gc_photo_role(text) from public,anon;
grant execute on function public.gc_photo_role(text) to authenticated;
create policy gc_photo_read on storage.objects for select to authenticated using(
 bucket_id='geocapture-photos' and (public.gc_photo_role(name) in ('admin','supervisor') or
 (public.gc_photo_role(name)='collector' and split_part(name,'/',2)=(select auth.uid())::text)));
create policy gc_photo_insert on storage.objects for insert to authenticated with check(
 bucket_id='geocapture-photos' and public.gc_photo_role(name) is not null
 and split_part(name,'/',2)=(select auth.uid())::text
 and name ~ '^[0-9a-f-]+/[0-9a-f-]+/GC-[A-Za-z0-9_-]{1,100}\.jpg$');
create policy gc_photo_update on storage.objects for update to authenticated using(
 bucket_id='geocapture-photos' and public.gc_photo_role(name) is not null and split_part(name,'/',2)=(select auth.uid())::text)
 with check(bucket_id='geocapture-photos' and public.gc_photo_role(name) is not null
 and split_part(name,'/',2)=(select auth.uid())::text
 and name ~ '^[0-9a-f-]+/[0-9a-f-]+/GC-[A-Za-z0-9_-]{1,100}\.jpg$');
commit;

-- AFTER creating your administrator account in Authentication > Users,
-- replace the example email and run this separate statement:
-- INSERT INTO public.gc_admins(user_id)
-- SELECT id FROM auth.users WHERE lower(email)=lower('admin@example.org')
-- ON CONFLICT DO NOTHING;

-- Inventory and feature geometry extension for v2.2
-- Run ONCE on an existing GeoCapture Supabase project after geocapture.sql.
-- Additive migration. Existing records and permissions remain unchanged.
begin;
alter table public.gc_records add column if not exists survey_metadata jsonb not null default '{}'::jsonb;
alter table public.gc_records add column if not exists feature_geojson jsonb;
alter table public.gc_records add column if not exists vertex_sources jsonb not null default '[]'::jsonb;
alter table public.gc_records add column if not exists feature_geom extensions.geometry(Geometry,4326)
 generated always as (case when feature_geojson is null
 then extensions.st_setsrid(extensions.st_makepoint(longitude,latitude),4326)
 else extensions.st_setsrid(extensions.st_geomfromgeojson(feature_geojson::text),4326) end) stored;
create index if not exists gc_records_feature_geom_idx on public.gc_records using gist(feature_geom);
do $$ begin
 if not exists(select 1 from pg_constraint where conname='gc_feature_geometry_valid' and conrelid='public.gc_records'::regclass) then
 alter table public.gc_records add constraint gc_feature_geometry_valid check(
 jsonb_typeof(survey_metadata)='object' and jsonb_typeof(vertex_sources)='array'
 and extensions.st_geometrytype(feature_geom) in ('ST_Point','ST_LineString','ST_Polygon')
 and extensions.st_isvalid(feature_geom)
 and not extensions.st_isempty(feature_geom));
 end if;
end $$;
notify pgrst,'reload schema';
commit;
