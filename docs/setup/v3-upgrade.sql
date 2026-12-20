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
