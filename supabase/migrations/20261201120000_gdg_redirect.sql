-- QR redirect hop (go.html): a scan is stored as name = 'redirect'.
-- It counts as a view AND as a hand-off to the sign-up page, so the dashboard's
-- "Aufrufe" and "Zur Anmeldung" include direct redirects; totals.redirects shows them separately.

alter table gdg_events.track drop constraint if exists track_name_check;
alter table gdg_events.track add constraint track_name_check
  check (name in ('page_view', 'register_click', 'more_event_click', 'more_link_click', 'redirect'));

create or replace function public.gdg_stats(p_days int default 30)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with t as (
    select *, coalesce(nullif(src, ''), 'direct') as source,
           name in ('page_view', 'redirect') as is_view,
           name in ('register_click', 'redirect') as is_register
    from gdg_events.track
    where created_at >= now() - make_interval(days => greatest(1, least(p_days, 365)))
  )
  select jsonb_build_object(
    'days', greatest(1, least(p_days, 365)),
    'generated_at', now(),
    'totals', (
      select jsonb_build_object(
        'views', count(*) filter (where is_view),
        'register', count(*) filter (where is_register),
        'redirects', count(*) filter (where name = 'redirect'),
        'more_events', count(*) filter (where name = 'more_event_click'),
        'more_links', count(*) filter (where name = 'more_link_click'),
        'visitors', count(distinct session) filter (where is_view),
        'registered_visitors', count(distinct session) filter (where is_register)
      ) from t
    ),
    'daily', coalesce((
      select jsonb_agg(d order by d.day) from (
        select (created_at at time zone 'Europe/Berlin')::date as day,
               count(*) filter (where is_view) as views,
               count(*) filter (where is_register) as register
        from t group by 1
      ) d
    ), '[]'::jsonb),
    'by_source', coalesce((
      select jsonb_agg(s order by s.views desc, s.register desc) from (
        select source as src,
               count(*) filter (where is_view) as views,
               count(*) filter (where is_register) as register,
               count(*) filter (where name = 'redirect') as redirects,
               count(distinct session) filter (where is_view) as visitors
        from t group by 1
      ) s
    ), '[]'::jsonb),
    'by_event', coalesce((
      select jsonb_agg(e order by e.views desc) from (
        select event_id,
               count(*) filter (where is_view) as views,
               count(*) filter (where is_register) as register
        from t where event_id is not null and (is_view or is_register)
        group by 1
      ) e
    ), '[]'::jsonb),
    'links', coalesce((
      select jsonb_agg(l order by l.clicks desc) from (
        select target, count(*) as clicks from t
        where name = 'more_link_click' group by 1
      ) l
    ), '[]'::jsonb)
  );
$$;

revoke execute on function public.gdg_stats(int) from public, anon, authenticated;
grant execute on function public.gdg_stats(int) to service_role;
