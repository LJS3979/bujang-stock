-- 부장님 몰래 주식하기 랭킹. Supabase > SQL Editor에 전부 붙여넣고 Run 한 번.
create table if not exists public.scores (
  id uuid primary key,              -- 기기마다 만든 임의의 값. 밖으로 내보내지 않는다
  name text not null,
  look jsonb not null default '{}',
  peak bigint not null,             -- 최고 총재산(만원)
  taps int not null,
  home smallint not null,
  updated_at timestamptz not null default now()
);
create index if not exists scores_peak on public.scores (peak desc);

-- 테이블은 직접 못 읽고 못 쓴다. 아래 두 함수로만 접근한다
alter table public.scores enable row level security;
revoke all on public.scores from anon, authenticated;

create or replace function public.submit_score(
  p_id uuid, p_name text, p_look jsonb, p_peak bigint, p_taps int, p_home int
) returns int language plpgsql security definer set search_path = '' as $$
declare v_name text := btrim(p_name); v_peak bigint;
begin
  if p_id is null or v_name is null or char_length(v_name) not between 1 and 8 then raise exception 'bad name'; end if;
  if p_look is null or jsonb_typeof(p_look) <> 'object' or length(p_look::text) > 400 then raise exception 'bad look'; end if;
  if p_peak is null or p_taps is null or p_home is null
     or p_taps not between 0 and 5000 or p_home not between 1 and 6 or p_peak not between 1000 and 1000000000000
     -- 그 타점 수로 벌 수 있는 최대치를 넘으면 거절
     or p_peak > 1000 * power(1.45::numeric, least(p_taps / 2 + 1, 100)) then raise exception 'bad score'; end if;
  insert into public.scores as s (id, name, look, peak, taps, home)
  values (p_id, v_name, p_look, p_peak, p_taps, p_home)
  on conflict (id) do update set
    name = excluded.name, look = excluded.look, updated_at = now(),
    taps = case when excluded.peak > s.peak then excluded.taps else s.taps end,
    home = case when excluded.peak > s.peak then excluded.home else s.home end,
    peak = greatest(s.peak, excluded.peak)
  returning s.peak into v_peak;
  return (select count(*) + 1 from public.scores where peak > v_peak)::int;
end $$;

create or replace function public.top_scores(p_id uuid)
returns table (rank bigint, name text, look jsonb, peak bigint, taps int, home smallint, me boolean)
language sql stable security definer set search_path = '' as $$
  select * from (
    select rank() over (order by s.peak desc) as rank, s.name, s.look, s.peak, s.taps, s.home, coalesce(s.id = p_id, false) as me
    from public.scores s
  ) t where t.rank <= 50 or t.me order by t.rank limit 60
$$;

revoke all on function public.submit_score(uuid, text, jsonb, bigint, int, int) from public;
revoke all on function public.top_scores(uuid) from public;
grant execute on function public.submit_score(uuid, text, jsonb, bigint, int, int) to anon, authenticated;
grant execute on function public.top_scores(uuid) to anon, authenticated;
