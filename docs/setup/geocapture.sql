-- GeoCapture v2 — run once in a NEW Supabase project SQL Editor.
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
-- GeoCapture v3.0 pilot: additive upgrade for existing v2.2 database.
-- Back up before running. No existing records, project memberships or photos are deleted.
begin;
create table if not exists public.gc_forms (
 project_id uuid primary key references public.gc_projects(id) on delete cascade,
 definition jsonb not null check(jsonb_typeof(definition)='object' and jsonb_typeof(definition->'fields')='array' and jsonb_array_length(definition->'fields')<=60 and octet_length(definition::text)<=100000),
 changed_at timestamptz not null default now()
);
alter table public.gc_forms enable row level security;
revoke all on public.gc_forms from anon,authenticated;
grant select,insert,update on public.gc_forms to authenticated;
drop policy if exists gc_forms_read on public.gc_forms;
create policy gc_forms_read on public.gc_forms for select to authenticated using(public.gc_project_role(project_id) is not null);
drop policy if exists gc_forms_insert on public.gc_forms;
create policy gc_forms_insert on public.gc_forms for insert to authenticated with check(public.gc_is_admin());
drop policy if exists gc_forms_update on public.gc_forms;
create policy gc_forms_update on public.gc_forms for update to authenticated using(public.gc_is_admin()) with check(public.gc_is_admin());
create table if not exists public.gc_reviews (
 id bigint generated always as identity primary key,
 project_id uuid not null,
 record_id text not null,
 record_version timestamptz not null,
 decision text not null check(decision in ('approved','returned')),
 comment text not null default '' check(length(comment)<=2000),
 reviewer_id uuid not null references auth.users(id),
 reviewed_at timestamptz not null default now(),
 foreign key(project_id,record_id) references public.gc_records(project_id,record_id) on delete restrict
);
create index if not exists gc_reviews_project_idx on public.gc_reviews(project_id,record_id,record_version,reviewed_at desc,id desc);
alter table public.gc_reviews enable row level security;
revoke all on public.gc_reviews from anon,authenticated;
grant select on public.gc_reviews to authenticated;
drop policy if exists gc_reviews_read on public.gc_reviews;
create policy gc_reviews_read on public.gc_reviews for select to authenticated using(
 public.gc_project_role(project_id) in ('admin','supervisor') or
 (public.gc_project_role(project_id)='collector' and exists(select 1 from public.gc_records r where r.project_id=gc_reviews.project_id and r.record_id=gc_reviews.record_id and r.collector_id=(select auth.uid())))
);
-- A server-side record revision changes on EVERY update, even when a client supplies an old timestamp.
alter table public.gc_records add column if not exists review_revision uuid not null default gen_random_uuid();
alter table public.gc_reviews add column if not exists revision uuid;
create or replace function public.gc_bump_review_revision() returns trigger language plpgsql set search_path='' as $$
begin new.review_revision=gen_random_uuid(); return new; end $$;
drop trigger if exists gc_record_review_revision on public.gc_records;
create trigger gc_record_review_revision before update on public.gc_records for each row execute function public.gc_bump_review_revision();
-- Only a supervisor assigned to this project or a central administrator may review.
-- The exact version is locked and checked, preventing a stale approval.
create or replace function public.gc_review_record(p uuid,rid text,rev uuid,result text,note text)
returns void language plpgsql security definer set search_path='' as $$
declare current_rev uuid; current_version timestamptz;
begin
 if (select auth.uid()) is null or coalesce(public.gc_project_role(p),'') not in ('admin','supervisor') then raise exception 'Supervisor access required'; end if;
 if result not in ('approved','returned') or result is null then raise exception 'Invalid review decision'; end if;
 if result='returned' and length(trim(coalesce(note,'')))=0 then raise exception 'Explain the required correction'; end if;
 select review_revision,updated_at into current_rev,current_version from public.gc_records where project_id=p and record_id=rid for update;
 if not found or current_rev is distinct from rev then raise exception 'Record has changed; refresh before reviewing'; end if;
 insert into public.gc_reviews(project_id,record_id,record_version,revision,decision,comment,reviewer_id)
 values(p,rid,current_version,current_rev,result,left(coalesce(note,''),2000),(select auth.uid()));
end $$;
revoke all on function public.gc_review_record(uuid,text,uuid,text,text) from public,anon;
grant execute on function public.gc_review_record(uuid,text,uuid,text,text) to authenticated;
notify pgrst,'reload schema';
commit;
-- GeoCapture 3.1: apply after the inventory and v3 upgrades. Back up first.
-- Existing sector values, records, project IDs, permissions and photos are retained.
begin;
alter table public.gc_projects add column if not exists owner_id uuid references auth.users(id) on delete set null;
alter table public.gc_projects drop constraint if exists gc_projects_programme_check;
alter table public.gc_projects add constraint gc_projects_programme_check check(programme in (
 'Water and Sanitation','Waste Management','Infrastructure and Housing','Land & Tenure Security','Agriculture','Livelihoods','Climate Change',
 'Housing','Water and sanitation','Climate change','Solid waste management','Land governance','Other'));
create table if not exists public.gc_officer_requests (
 user_id uuid primary key references auth.users(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','approved','declined')),
 requested_at timestamptz not null default now()
);
alter table public.gc_officer_requests enable row level security;
revoke all on public.gc_officer_requests from anon,authenticated;
-- Never trust user-editable Auth metadata as authorization.
create or replace function public.gc_account_role() returns text
language sql stable security definer set search_path='' as $$
 select case when auth.uid() is null then 'anonymous'
 when public.gc_is_admin() then 'admin'
 when exists(select 1 from public.gc_officer_requests where user_id=auth.uid() and status='approved') then 'officer'
 else 'enumerator' end
$$;
create or replace function public.gc_can_manage(p uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select public.gc_is_admin() or (public.gc_account_role()='officer' and exists(
 select 1 from public.gc_projects where id=p and owner_id=auth.uid()))
$$;
create or replace function public.gc_request_officer() returns text
language plpgsql security definer set search_path='' as $$
declare result text;
begin
 if auth.uid() is null then raise exception 'Sign in first'; end if;
 insert into public.gc_officer_requests(user_id) values(auth.uid()) on conflict(user_id) do nothing;
 select status into result from public.gc_officer_requests where user_id=auth.uid();
 return result;
end $$;
create or replace function public.gc_officer_status() returns text
language sql stable security definer set search_path='' as $$
 select coalesce((select status from public.gc_officer_requests where user_id=auth.uid()),'none')
$$;
create or replace function public.gc_pending_officers()
returns table(user_id uuid,email text,requested_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not public.gc_is_admin() then raise exception 'Administrator required'; end if;
 return query select r.user_id,u.email::text,r.requested_at from public.gc_officer_requests r
 join auth.users u on u.id=r.user_id where r.status='pending' order by r.requested_at;
end $$;
create or replace function public.gc_decide_officer(u uuid,decision text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not public.gc_is_admin() then raise exception 'Administrator required'; end if;
 if decision is null or decision not in ('approved','declined') then raise exception 'Invalid decision'; end if;
 update public.gc_officer_requests set status=decision where user_id=u and status='pending';
 if not found then raise exception 'Request no longer pending'; end if;
end $$;
create or replace function public.gc_create_project(project_name text,sector text,asset_types text[]) returns uuid
language plpgsql security definer set search_path='' as $$
declare p uuid;
begin
 if public.gc_account_role() not in ('admin','officer') then raise exception 'Approved project officer or administrator required'; end if;
 if sector is null or sector not in ('Water and Sanitation','Waste Management','Infrastructure and Housing','Land & Tenure Security','Agriculture','Livelihoods','Climate Change') then raise exception 'Choose a valid sector'; end if;
 if project_name is null or length(trim(project_name)) not between 1 and 150 then raise exception 'Enter project name'; end if;
 if asset_types is null or cardinality(asset_types) not between 1 and 60 or exists(select 1 from unnest(asset_types) a where a is null or length(trim(a)) not between 1 and 100) then raise exception 'Invalid asset types'; end if;
 insert into public.gc_projects(name,programme,categories,owner_id) values(trim(project_name),sector,asset_types,auth.uid()) returning id into p;
 insert into public.gc_members(project_id,user_id,role) values(p,auth.uid(),'supervisor');
 return p;
end $$;
-- Officers may manage only their own projects and assign enumerators; admins retain existing access.
create or replace function public.gc_assign_member(p uuid,member_email text,member_role text) returns void
language plpgsql security definer set search_path='' as $$
declare u uuid;
begin
 if not public.gc_can_manage(p) then raise exception 'Project manager required'; end if;
 if member_role is null or member_role not in ('collector','supervisor') or (not public.gc_is_admin() and member_role<>'collector') then raise exception 'Invalid role'; end if;
 select id into u from auth.users where lower(email)=lower(trim(member_email)) and email_confirmed_at is not null;
 if u is null then raise exception 'User must register and confirm their email first'; end if;
 if exists(select 1 from public.gc_projects where id=p and owner_id=u) then raise exception 'Project owner cannot be reassigned'; end if;
 insert into public.gc_members(project_id,user_id,role) values(p,u,member_role)
 on conflict(project_id,user_id) do update set role=excluded.role;
end $$;
-- Existing RLS on records/photos continues to use scoped project membership.
drop policy if exists gc_forms_insert on public.gc_forms;
create policy gc_forms_insert on public.gc_forms for insert to authenticated with check(public.gc_can_manage(project_id));
drop policy if exists gc_forms_update on public.gc_forms;
create policy gc_forms_update on public.gc_forms for update to authenticated using(public.gc_can_manage(project_id)) with check(public.gc_can_manage(project_id));
revoke all on function public.gc_account_role(),public.gc_can_manage(uuid),public.gc_request_officer(),public.gc_officer_status(),public.gc_pending_officers(),public.gc_decide_officer(uuid,text),public.gc_create_project(text,text,text[]) from public,anon;
grant execute on function public.gc_account_role(),public.gc_can_manage(uuid),public.gc_request_officer(),public.gc_officer_status(),public.gc_pending_officers(),public.gc_decide_officer(uuid,text),public.gc_create_project(text,text,text[]) to authenticated;
notify pgrst,'reload schema';
commit;
-- GeoCapture 3.3: apply after team-upgrade.sql. Back up first.
-- Adds administrator-managed preapprovals. Existing roles and project memberships remain intact.
begin;
create table if not exists public.gc_officer_preapprovals (
 email text primary key check(email=lower(trim(email)) and length(email) between 3 and 254),
 full_name text not null check(length(trim(full_name)) between 1 and 150),
 added_at timestamptz not null default now(),
 added_by uuid references auth.users(id) on delete set null
);
alter table public.gc_officer_preapprovals enable row level security;
revoke all on public.gc_officer_preapprovals from public,anon,authenticated;

-- Look up the current authenticated user's confirmed email on the server, not in
-- user-editable metadata or a client-supplied email. No directory data is returned.
create or replace function public.gc_is_preapproved_officer() returns boolean
language sql stable security definer set search_path='' as $$
 select exists (
  select 1 from auth.users u
  join public.gc_officer_preapprovals a on a.email=lower(trim(u.email))
  where u.id=auth.uid() and u.email_confirmed_at is not null
 )
$$;
create or replace function public.gc_account_role() returns text
language sql stable security definer set search_path='' as $$
 select case when auth.uid() is null then 'anonymous'
 when public.gc_is_admin() then 'admin'
 when public.gc_is_preapproved_officer() or exists(
  select 1 from public.gc_officer_requests where user_id=auth.uid() and status='approved'
 ) then 'officer'
 else 'enumerator' end
$$;
create or replace function public.gc_officer_status() returns text
language sql stable security definer set search_path='' as $$
 select case when public.gc_is_preapproved_officer() then 'approved' else
 coalesce((select status from public.gc_officer_requests where user_id=auth.uid()),'none') end
$$;
create or replace function public.gc_pending_officers()
returns table(user_id uuid,email text,requested_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not public.gc_is_admin() then raise exception 'Administrator required'; end if;
 return query select r.user_id,u.email::text,r.requested_at from public.gc_officer_requests r
 join auth.users u on u.id=r.user_id where r.status='pending'
 and not (u.email_confirmed_at is not null and exists(
  select 1 from public.gc_officer_preapprovals a where a.email=lower(trim(u.email))
 ))
 order by r.requested_at;
end $$;

create or replace function public.gc_preapprove_officer(officer_name text,officer_email text) returns void
language plpgsql security definer set search_path='' as $$
declare normalized_email text:=lower(trim(officer_email));
begin
 if not public.gc_is_admin() then raise exception 'Administrator required'; end if;
 if officer_name is null or length(trim(officer_name)) not between 1 and 150 then raise exception 'Enter the officer’s full name'; end if;
 if normalized_email is null or length(normalized_email)>254 or normalized_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then raise exception 'Enter a valid email address'; end if;
 insert into public.gc_officer_preapprovals(email,full_name,added_by)
 values(normalized_email,trim(officer_name),auth.uid())
 on conflict(email) do update set full_name=excluded.full_name;
end $$;
create or replace function public.gc_list_preapproved_officers()
returns table(full_name text,email text,verified boolean,added_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not public.gc_is_admin() then raise exception 'Administrator required'; end if;
 return query select a.full_name,a.email,exists(
  select 1 from auth.users u where lower(trim(u.email))=a.email and u.email_confirmed_at is not null
 ),a.added_at from public.gc_officer_preapprovals a order by lower(a.full_name),a.email;
end $$;
create or replace function public.gc_remove_officer_preapproval(officer_email text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not public.gc_is_admin() then raise exception 'Administrator required'; end if;
 delete from public.gc_officer_preapprovals where email=lower(trim(officer_email));
end $$;
revoke all on function public.gc_is_preapproved_officer(),public.gc_account_role(),public.gc_officer_status(),public.gc_pending_officers(),public.gc_preapprove_officer(text,text),public.gc_list_preapproved_officers(),public.gc_remove_officer_preapproval(text) from public,anon,authenticated;
grant execute on function public.gc_account_role(),public.gc_officer_status(),public.gc_pending_officers(),public.gc_preapprove_officer(text,text),public.gc_list_preapproved_officers(),public.gc_remove_officer_preapproval(text) to authenticated;
notify pgrst,'reload schema';
commit;
