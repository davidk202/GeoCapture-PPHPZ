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
