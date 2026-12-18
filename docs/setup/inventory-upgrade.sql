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
