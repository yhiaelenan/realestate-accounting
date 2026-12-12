-- =====================================================================
-- إلغاء الاعتماد (للمراجع بس): تحصيل / حركة خزنة / مستخلص اتعتمد بالغلط
-- الحركة متتمسحش: بتتحول "مرفوضة" ومعاها سبب الإلغاء، وبيتسجل مين ألغاها وإمتى.
-- الأرصدة وحالة الأقساط ورصيد المقاول بيتحسبوا لوحدهم لأنهم بيعدّوا المعتمد بس.
-- الحركة الملغية مبتتمسحش، والمدخل يقدر يصلّحها ويبعتها تاني للمراجعة.
-- =====================================================================

alter table public.payments     add column cancelled_at timestamptz, add column cancelled_by uuid references public.profiles (id);
alter table public.transactions add column cancelled_at timestamptz, add column cancelled_by uuid references public.profiles (id);
alter table public.claims       add column cancelled_at timestamptz, add column cancelled_by uuid references public.profiles (id);

-- ---------------- القواعد: الإلغاء بس هو اللي يعدّي على المعتمد ----------------
create or replace function public.validate_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_amount    numeric(14, 2);
  v_contract  public.review_status;
  v_collected numeric(14, 2);
begin
  if current_setting('app.cancelling', true) = 'on' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'approved' then
    raise exception 'التحصيل معتمد ومينفعش يتعدّل';
  end if;

  select i.amount, c.status into v_amount, v_contract
  from public.installments i join public.contracts c on c.id = i.contract_id
  where i.id = new.installment_id;

  if v_contract <> 'approved' then
    raise exception 'العقد لسه متعتمدش';
  end if;

  if new.status <> 'rejected' then
    select coalesce(sum(amount), 0) into v_collected
    from public.payments
    where installment_id = new.installment_id
      and status <> 'rejected'
      and id <> new.id;
    if new.amount > v_amount - v_collected then
      raise exception 'المبلغ أكبر من الباقي من القسط (الباقي %)', v_amount - v_collected;
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.validate_transaction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_kind    public.account_kind;
  v_balance numeric(14, 2);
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

  if new.status = 'approved' and new.kind in ('expense', 'transfer') then
    select kind into v_kind from public.accounts where id = new.account_id;
    if v_kind = 'cash' then
      select balance into v_balance from public.account_balances where id = new.account_id;
      if v_balance - new.amount < 0 then
        raise exception 'رصيد الخزنة مش كفاية (الرصيد %)', to_char(v_balance, 'FM999,999,999,990.00');
      end if;
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.validate_claim()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if current_setting('app.cancelling', true) = 'on' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'approved' then
    raise exception 'المستخلص معتمد ومينفعش يتعدّل';
  end if;
  if new.status = 'approved' and not exists (select 1 from public.parties where id = new.party_id and status = 'approved') then
    raise exception 'اعتمد المقاول/المورد الأول';
  end if;
  return new;
end;
$$;

-- ---------------- الإلغاء نفسه ----------------
create or replace function public.cancel_approval(p_table text, p_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_status   public.review_status;
  v_accounts uuid[];
  v_bad      text;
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

  -- إلغاء إيراد أو تحويل داخل أو تحصيل ممكن ينزّل خزنة نقدي تحت الصفر (الفلوس اتصرفت خلاص)
  select string_agg(name || ' (' || to_char(balance, 'FM999,999,999,990.00') || ')', '، ') into v_bad
  from public.account_balances
  where id = any (v_accounts) and kind = 'cash' and balance < 0;
  if v_bad is not null then
    raise exception 'مينفعش تلغي: رصيد % هيبقى بالسالب. سجّل الحركة العكسية الأول أو حوّل فلوس للخزنة', v_bad;
  end if;
end;
$$;

revoke execute on function public.cancel_approval(text, uuid, text) from public, anon;
grant execute on function public.cancel_approval(text, uuid, text) to authenticated;

-- ---------------- الملغي مبيتمسحش ----------------
drop policy payments_delete on public.payments;
create policy payments_delete on public.payments for delete to authenticated
  using (status <> 'approved' and cancelled_at is null and (public.is_reviewer() or created_by = auth.uid()));

drop policy transactions_delete on public.transactions;
create policy transactions_delete on public.transactions for delete to authenticated
  using (status <> 'approved' and cancelled_at is null and (public.is_reviewer() or created_by = auth.uid()));

drop policy claims_delete on public.claims;
create policy claims_delete on public.claims for delete to authenticated
  using (status <> 'approved' and cancelled_at is null and (public.is_reviewer() or created_by = auth.uid()));
