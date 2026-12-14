-- =====================================================================
-- 008: الخزنة النقدي تقدر تبقى بالسالب
-- المصروف أو التحويل يتعتمد حتى لو الرصيد مش مكفي، والرصيد يبان بالأحمر
-- ولما فلوس تدخل الخزنة بتسدّ السالب تلقائي. وإلغاء الاعتماد كمان مبقاش بيمنع السالب.
-- =====================================================================

create or replace function public.validate_transaction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
begin
  if current_setting('app.cancelling', true) = 'on' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'approved' then
    raise exception 'الحركة معتمدة ومينفعش تتعدّل. اعمل حركة عكسية لو فيه غلط';
  end if;

  if not exists (select 1 from public.accounts where id = new.account_id and is_active) then
    raise exception 'الخزنة دي مقفولة';
  end if;

  if new.party_id is not null and new.status = 'approved'
     and not exists (select 1 from public.parties where id = new.party_id and status = 'approved') then
    raise exception 'اعتمد المقاول/المورد الأول';
  end if;

  return new;
end;
$$;

create or replace function public.cancel_approval(p_table text, p_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_status   public.review_status;
  v_accounts uuid[];
  v_reason   text := 'اتلغى بعد الاعتماد: ' || coalesce(nullif(trim(p_reason), ''), 'من غير سبب');
begin
  if not public.is_reviewer() then
    raise exception 'إلغاء الاعتماد للمراجع بس';
  end if;
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'لازم تكتب سبب الإلغاء';
  end if;

  if p_table = 'payments' then
    select status, array[account_id] into v_status, v_accounts from public.payments where id = p_id for update;
  elsif p_table = 'transactions' then
    select status,
           case when kind = 'income' then array[account_id]
                when kind = 'transfer' then array[to_account_id]
                else array[]::uuid[] end
      into v_status, v_accounts from public.transactions where id = p_id for update;
  elsif p_table = 'claims' then
    select status, array[]::uuid[] into v_status, v_accounts from public.claims where id = p_id for update;
  else
    raise exception 'نوع غير معروف';
  end if;

  if v_status is null then
    raise exception 'مش لاقي البيانات دي';
  end if;
  if v_status <> 'approved' then
    raise exception 'دي مش معتمدة أصلًا';
  end if;

  perform set_config('app.cancelling', 'on', true);
  execute format(
    'update public.%I set status = ''rejected'', reject_reason = $1, cancelled_at = now(), cancelled_by = auth.uid() where id = $2',
    p_table) using v_reason, p_id;
  perform set_config('app.cancelling', 'off', true);

end;
$$;
