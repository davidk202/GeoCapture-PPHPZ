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
