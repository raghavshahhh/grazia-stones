-- In-app usage analytics (admin "Analytics" screen).
--
-- The app logs one row when it opens and one per screen a person visits
-- (lib/core/services/app_events.dart). First party only: nothing leaves our own
-- Supabase project. install_id is a random id the app makes on first launch, so
-- signed-out people are counted as devices without knowing who they are.
--
-- Clients write only through log_app_event(), which sets user_id from the session
-- (no spoofing) and caps each device at 300 rows an hour. Admins read through
-- admin_app_analytics(). Safe to run more than once.

create table if not exists public.app_events (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users(id) on delete set null,
  install_id text not null,
  event text not null check (event in ('app_open', 'screen')),
  path text,
  stone_id uuid,
  platform text,
  app_version text,
  created_at timestamptz not null default now()
);

create index if not exists app_events_created_idx on public.app_events (created_at);
create index if not exists app_events_install_created_idx on public.app_events (install_id, created_at);

alter table public.app_events enable row level security;

drop policy if exists "Admins can read app events" on public.app_events;
create policy "Admins can read app events"
  on public.app_events for select
  using (public.is_admin());

revoke insert, update, delete on public.app_events from anon, authenticated;

create or replace function public.log_app_event(
  p_install_id text,
  p_event text,
  p_path text default null,
  p_stone_id uuid default null,
  p_platform text default null,
  p_app_version text default null
)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
  if p_install_id is null or length(p_install_id) not between 8 and 64
     or p_event not in ('app_open', 'screen') then
    return;
  end if;
  -- ponytail: per-device hourly cap; a script rotating install ids could still add rows (they would show as fake devices).
  if (select count(*) from public.app_events
      where install_id = p_install_id and created_at > now() - interval '1 hour') >= 300 then
    return;
  end if;
  insert into public.app_events (user_id, install_id, event, path, stone_id, platform, app_version)
  values (auth.uid(), p_install_id, p_event, left(p_path, 200), p_stone_id, lower(left(p_platform, 16)), left(p_app_version, 32));
end;
$$;

revoke all on function public.log_app_event(text, text, text, uuid, text, text) from public;
grant execute on function public.log_app_event(text, text, text, uuid, text, text) to anon, authenticated, service_role;

-- Which feature a screen path belongs to (null = not a tracked feature).
create or replace function public.app_event_feature(p_path text)
returns text
language sql
immutable
as $$
  select case
    when p_path like '/stones/%' or p_path like '/stone/%' then 'stone_view'
    when p_path in ('/wall-calc', '/measure/tile-visualizer') then 'wall_3d'
    when p_path in ('/live-ai', '/ar-view') then 'live_ar'
    when p_path in ('/tools', '/ai-viz') or p_path like '/ai-viz/%' then 'ai_studio'
    when p_path = '/measure' then 'measure'
    when p_path in ('/aarna-ai', '/ai-chat') then 'aarna'
    when p_path in ('/catalogue', '/collections', '/search') or p_path like '/collections/%' then 'catalogue'
    when p_path = '/quotes/new' then 'quote_form'
    when p_path = '/samples/request' then 'sample_form'
    when p_path = '/dealers' then 'dealers'
  end
$$;

-- ---------------------------------------------------------------------------
-- admin_app_analytics: everything the Analytics screen shows, since p_since
-- (null = all time). "people" = signed-in accounts plus signed-out devices.
-- ---------------------------------------------------------------------------
create or replace function public.admin_app_analytics(p_since timestamptz default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  with ev as (
    select e.*, coalesce(e.user_id::text, 'device:' || e.install_id) as who, public.app_event_feature(e.path) as feature
    from public.app_events e
    where p_since is null or e.created_at >= p_since
  )
  select jsonb_build_object(
    'totals', jsonb_build_object(
      'devices', (select count(distinct install_id) from ev),
      'signed_in', (select count(distinct user_id) from ev),
      'opens', (select count(*) from ev where event = 'app_open'),
      'signups', (select count(*) from public.profiles where p_since is null or created_at >= p_since),
      'quotes', (select count(*) from public.quote_requests where p_since is null or created_at >= p_since),
      'samples', (select count(*) from public.sample_requests where p_since is null or created_at >= p_since),
      'renders', (select count(*) from public.ai_usage_events where kind = 'render' and ok and (p_since is null or created_at >= p_since))
    ),
    'features', coalesce((
      select jsonb_agg(jsonb_build_object('feature', feature, 'uses', uses, 'people', people) order by uses desc)
      from (select feature, count(*) as uses, count(distinct who) as people from ev where feature is not null group by feature) f
    ), '[]'::jsonb),
    'daily', coalesce((
      select jsonb_agg(jsonb_build_object('day', day, 'people', people, 'opens', opens) order by day)
      from (select (created_at at time zone 'Asia/Kolkata')::date as day, count(distinct who) as people,
                   count(*) filter (where event = 'app_open') as opens
            from ev group by 1) d
    ), '[]'::jsonb),
    'platforms', coalesce((
      select jsonb_agg(jsonb_build_object('platform', platform, 'devices', devices) order by devices desc)
      from (select coalesce(lower(platform), 'unknown') as platform, count(distinct install_id) as devices from ev group by 1) p
    ), '[]'::jsonb),
    'top_stones', coalesce((
      select jsonb_agg(jsonb_build_object('stone_id', t.stone_id, 'name', s.name, 'views', t.views, 'people', t.people) order by t.views desc)
      from (select stone_id, count(*) as views, count(distinct who) as people from ev
            where stone_id is not null group by stone_id order by views desc limit 10) t
      left join public.stones s on s.id = t.stone_id
    ), '[]'::jsonb),
    'users', coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id', u.user_id, 'email', au.email, 'full_name', nullif(pr.full_name, ''), 'platform', u.platform,
        'opens', u.opens, 'stone_views', u.stone_views, 'wall_3d', u.wall_3d, 'live_ar', u.live_ar,
        'ai_studio', u.ai_studio, 'aarna', u.aarna, 'screens', u.screens, 'last_seen', u.last_seen)
        order by u.last_seen desc)
      from (select who, max(user_id::text)::uuid as user_id, max(platform) as platform,
                   count(*) filter (where event = 'app_open') as opens,
                   count(*) filter (where feature = 'stone_view') as stone_views,
                   count(*) filter (where feature = 'wall_3d') as wall_3d,
                   count(*) filter (where feature = 'live_ar') as live_ar,
                   count(*) filter (where feature = 'ai_studio') as ai_studio,
                   count(*) filter (where feature = 'aarna') as aarna,
                   count(*) filter (where event = 'screen') as screens,
                   max(created_at) as last_seen
            from ev group by who order by max(created_at) desc limit 300) u
      left join auth.users au on au.id = u.user_id
      left join public.profiles pr on pr.id = u.user_id
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

revoke all on function public.admin_app_analytics(timestamptz) from public, anon;
grant execute on function public.admin_app_analytics(timestamptz) to authenticated, service_role;
