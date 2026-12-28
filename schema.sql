-- 부장님 몰래 주식하기 랭킹. Supabase > SQL Editor에 전부 붙여넣고 Run.
-- 여러 번 실행해도 기록은 지워지지 않는다.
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

-- 닉네임은 한 명만 쓴다 (띄어쓰기와 대소문자는 무시). 이미 겹친 이름은 기록이 낮은 쪽에 꼬리표를 붙인다
update public.scores s set name = left(s.name, 5) || '#' || left(s.id::text, 2)
from (select id, row_number() over (partition by lower(regexp_replace(name, '\s', '', 'g')) order by peak desc, updated_at) as n from public.scores) d
where d.id = s.id and d.n > 1;
create unique index if not exists scores_name on public.scores (lower(regexp_replace(name, '\s', '', 'g')));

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
exception when unique_violation then raise exception 'name taken';
end $$;

-- 닉네임 찜하기. 누가 쓰고 있으면 false. 아직 안 한 사람(taps = 0)은 순위에 안 나온다
create or replace function public.claim_name(p_id uuid, p_name text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_name text := btrim(p_name);
begin
  if p_id is null or v_name is null or char_length(v_name) not between 1 and 8 then raise exception 'bad name'; end if;
  insert into public.scores as s (id, name, peak, taps, home) values (p_id, v_name, 1000, 0, 1)
  on conflict (id) do update set name = excluded.name, updated_at = now();
  return true;
exception when unique_violation then return false;
end $$;

create or replace function public.top_scores(p_id uuid)
returns table (rank bigint, name text, look jsonb, peak bigint, taps int, home smallint, me boolean)
language sql stable security definer set search_path = '' as $$
  select * from (
    select rank() over (order by s.peak desc) as rank, s.name, s.look, s.peak, s.taps, s.home, coalesce(s.id = p_id, false) as me
    from public.scores s where s.taps > 0
  ) t where t.rank <= 50 or t.me order by t.rank limit 60
$$;

revoke all on function public.submit_score(uuid, text, jsonb, bigint, int, int) from public;
revoke all on function public.top_scores(uuid) from public;
revoke all on function public.claim_name(uuid, text) from public;
grant execute on function public.submit_score(uuid, text, jsonb, bigint, int, int) to anon, authenticated;
grant execute on function public.top_scores(uuid) to anon, authenticated;
grant execute on function public.claim_name(uuid, text) to anon, authenticated;
