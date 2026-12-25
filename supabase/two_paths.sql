-- هم‌رده‌های «دو مسیر». این فایل را یک بار در Supabase → SQL Editor اجرا کن.
-- جدول هیچ دسترسیِ مستقیمی ندارد؛ فقط سه تابعِ زیر.
create table if not exists public.two_paths_peers (
  user_id uuid primary key references auth.users(id) on delete cascade,
  goal text not null,
  started date not null,
  minutes int not null,
  days date[] not null default '{}',
  updated_at timestamptz not null default now()
);
alter table public.two_paths_peers enable row level security;
revoke all on public.two_paths_peers from anon, authenticated;

create or replace function public.two_paths_sync(
  p_goal text, p_started date, p_minutes int, p_days date[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null
     or coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    raise exception 'login required';
  end if;
  if char_length(p_goal) > 40 or p_minutes not in (5, 7, 10)
     or coalesce(cardinality(p_days), 0) > 7 then
    raise exception 'bad input';
  end if;
  insert into two_paths_peers (user_id, goal, started, minutes, days, updated_at)
  values (auth.uid(), p_goal, p_started, p_minutes, coalesce(p_days, '{}'), now())
  on conflict (user_id) do update set
    goal = excluded.goal, started = excluded.started,
    minutes = excluded.minutes, days = excluded.days, updated_at = now();
end $$;

create or replace function public.two_paths_leave()
returns void language sql security definer set search_path = public as $$
  delete from two_paths_peers where user_id = auth.uid();
$$;

-- فقط آمارِ کلی؛ با کمتر از ۵ هم‌رده هیچ آماری برنمی‌گردد
create or replace function public.two_paths_stats(p_today date)
returns json language plpgsql security definer set search_path = public as $$
declare
  me two_paths_peers;
  n int; today_n int; mine int; above int; above_after int;
begin
  select * into me from two_paths_peers where user_id = auth.uid();
  if me.user_id is null then
    return json_build_object('n', 0);
  end if;
  select count(distinct d) into mine from unnest(me.days) d
    where d between p_today - 6 and p_today;
  select count(*),
         count(*) filter (where p_today = any(t.days)),
         count(*) filter (where t.week > mine),
         count(*) filter (where t.week > mine + 1)
    into n, today_n, above, above_after
  from (
    select p.days,
      (select count(distinct d) from unnest(p.days) d
        where d between p_today - 6 and p_today) as week
    from two_paths_peers p
    where p.user_id <> me.user_id and p.goal = me.goal
      and abs(p.started - me.started) <= 30
      and p.updated_at > now() - interval '30 days'
  ) t;
  if n < 5 then
    return json_build_object('n', n);
  end if;
  return json_build_object(
    'n', n,
    'today_pct', round(today_n * 100.0 / n),
    'rank', above + 1,
    'rank_after', case when p_today = any(me.days) then null
                       else above_after + 1 end);
end $$;

revoke all on function public.two_paths_sync(text, date, int, date[]) from public, anon;
revoke all on function public.two_paths_leave() from public, anon;
revoke all on function public.two_paths_stats(date) from public, anon;
grant execute on function public.two_paths_sync(text, date, int, date[]) to authenticated;
grant execute on function public.two_paths_leave() to authenticated;
grant execute on function public.two_paths_stats(date) to authenticated;
