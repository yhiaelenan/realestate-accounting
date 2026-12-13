-- =====================================================================
-- تصليح: المراجع لما يعدّل حاجة مرفوضة أو ملغية ويحفظها، تتعتمد على طول
-- (قبل كده كانت بتفضل "مرفوضة" ومبتدخلش الرصيد)
-- ولو العقد المرفوض رجع يتعتمد، نتأكد إن الوحدة لسه متاحة
-- =====================================================================

create or replace function public.enforce_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_reviewer boolean := public.is_reviewer();
begin
  if v_uid is null or current_setting('app.system_update', true) = 'on' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    new.created_by := v_uid;
    new.created_at := now();
    new.updated_at := now();
    if v_reviewer then
      new.status := 'approved';
      new.reviewed_by := v_uid;
      new.reviewed_at := now();
    else
      new.status := 'pending';
      new.reviewed_by := null;
      new.reviewed_at := null;
    end if;
    new.reject_reason := null;
    return new;
  end if;

  new.id := old.id;
  new.created_by := old.created_by;
  new.created_at := old.created_at;
  new.updated_at := now();

  if v_reviewer then
    -- المراجع عدّل حاجة مرفوضة/ملغية وحفظها (من غير ما يغيّر الحالة أو سبب الرفض):
    -- يبقى بيصلّحها، فتتعتمد زي أي حاجة بيدخّلها بنفسه
    if old.status = 'rejected' and new.status = 'rejected'
       and new.reject_reason is not distinct from old.reject_reason then
      new.status := 'approved';
    end if;
    if new.status is distinct from old.status then
      new.reviewed_by := v_uid;
      new.reviewed_at := now();
    else
      new.reviewed_by := old.reviewed_by;
      new.reviewed_at := old.reviewed_at;
    end if;
    if new.status <> 'rejected' then
      new.reject_reason := null;
    end if;
    return new;
  end if;

  if old.created_by is distinct from v_uid then
    raise exception 'لا يمكنك تعديل بيانات أدخلها مستخدم آخر';
  end if;
  if old.status = 'approved' then
    raise exception 'البيانات دي معتمدة، التعديل عليها من المراجع بس';
  end if;
  new.status := 'pending';
  new.reviewed_by := null;
  new.reviewed_at := null;
  new.reject_reason := null;
  return new;
end;
$$;

create or replace function public.validate_contract()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  u public.units;
begin
  if tg_op = 'UPDATE' and old.status = 'approved' then
    if new.status <> 'approved' then
      raise exception 'العقد معتمد ومينفعش يرجع للمراجعة أو يترفض';
    end if;
    if (new.customer_id, new.unit_id, new.contract_date, new.total_price, new.down_payment,
        new.installments_count, new.frequency, new.first_due_date)
       is distinct from
       (old.customer_id, old.unit_id, old.contract_date, old.total_price, old.down_payment,
        old.installments_count, old.frequency, old.first_due_date) then
      raise exception 'العقد معتمد ومينفعش أرقامه تتغير';
    end if;
    return new;
  end if;

  if tg_op = 'INSERT' or new.unit_id is distinct from old.unit_id
     or (old.status = 'rejected' and new.status <> 'rejected') then
    select * into u from public.units where id = new.unit_id;
    if u.status <> 'approved' then
      raise exception 'الوحدة لسه متعتمدتش';
    end if;
    if u.sale_state <> 'available' and not (tg_op = 'UPDATE' and new.unit_id = old.unit_id and old.status <> 'rejected') then
      raise exception 'الوحدة دي مش متاحة للبيع';
    end if;
  end if;

  if new.status = 'approved' then
    if (select status from public.customers where id = new.customer_id) <> 'approved' then
      raise exception 'اعتمد العميل الأول قبل العقد';
    end if;
  end if;
  return new;
end;
$$;
