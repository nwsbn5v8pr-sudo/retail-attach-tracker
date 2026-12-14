-- Fix for the PZ nightly close on SUNDAYS (found in offline QA, Dec 14 2026).
-- On Sundays pz_daily_rollover also saves the week, but its local variables
-- week_start/week_end have the same names as the table's columns, so Postgres
-- stops with: column reference "week_start" is ambiguous. The whole Sunday
-- 11:59 PM close then rolls back (no history row, board not cleared by the
-- server). This only renames the two variables. Nothing else changes.
-- NOT applied. Needs Robert's OK before it is run on the live database.
create or replace function public.pz_daily_rollover()
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare
  local_now timestamp; archive_date date; v_week_start date; v_week_end date;
  archived boolean := false; weekly_saved boolean := false; day_snapshot jsonb; week_snapshot jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('pz_focus_follow_daily_rollover'));
  local_now := timezone('America/Los_Angeles', now());
  -- 11:59 PM Pacific, the same business-day boundary as the iPads and GB.
  if extract(hour from local_now) <> 23 or extract(minute from local_now) <> 59 then
    return jsonb_build_object('status','not_due','local_time',local_now);
  end if;
  archive_date := local_now::date;
  if not exists (select 1 from public.pz_focus_follow_history where history_date = archive_date) then
    select coalesce(jsonb_agg(to_jsonb(m) order by m.id), '[]'::jsonb) into day_snapshot
      from public.pz_focus_follow_members m where coalesce(m.removed,false) = false;
    insert into public.pz_focus_follow_history(history_date,snapshot,created_at,updated_at)
    values (archive_date,day_snapshot,now(),now())
    on conflict (history_date) do update set snapshot=excluded.snapshot, updated_at=now();
    archived := true;
  end if;
  if extract(isodow from archive_date) = 7 then
    v_week_start := archive_date - 6; v_week_end := archive_date;
    select coalesce(jsonb_agg(jsonb_build_object('date',h.history_date,'data',h.snapshot) order by h.history_date), '[]'::jsonb)
      into week_snapshot from public.pz_focus_follow_history h where h.history_date between v_week_start and v_week_end;
    insert into public.pz_focus_follow_weekly_history(week_start,week_end,snapshot,created_at,updated_at)
    values (v_week_start,v_week_end,week_snapshot,now(),now())
    on conflict (week_start) do update set week_end=excluded.week_end, snapshot=excluded.snapshot, updated_at=now();
    weekly_saved := true;
  end if;
  update public.pz_focus_follow_members
     set checked_in=false, ac=0, pz=0, services=0, biz=0, acc=0, demo=0, step='', notes='',
         revision=greatest(revision + 1, floor(extract(epoch from clock_timestamp()) * 1000)::bigint),
         updated_at=now(), updated_by='supabase-cron-rollover', shift_date=archive_date + 1
   where coalesce(removed,false)=false;
  return jsonb_build_object('status','completed','archive_date',archive_date,'archived',archived,
    'weekly_saved',weekly_saved,
    'members_cleared',(select count(*) from public.pz_focus_follow_members where coalesce(removed,false)=false));
end;
$function$;
