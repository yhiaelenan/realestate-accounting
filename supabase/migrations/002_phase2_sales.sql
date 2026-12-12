-- =====================================================================
-- المرحلة التانية: العملاء + عقود البيع + جدول الأقساط + التحصيل
-- يتشغّل بعد 001، مرة واحدة من SQL Editor
-- =====================================================================

create type public.pay_frequency as enum ('monthly', 'quarterly', 'semiannual', 'annual');
create type public.pay_method    as enum ('cash', 'bank_transfer', 'cheque');

-- تحديثات بيعملها النظام نفسه (زي تغيير حالة الوحدة لما العقد يتعتمد)
-- بتعدّي من قواعد المراجعة، لأن اللي طلبها مدخل ممكن ميكونش ليه صلاحية على الوحدة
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

-- ---------------- العملاء ----------------
create table public.customers (
  id            uuid primary key default gen_random_uuid(),
  full_name     text not null check (length(trim(full_name)) > 0),
  phone         text,
  national_id   text,
  address       text,
  notes         text,
  status        public.review_status not null default 'pending',
  created_by    uuid references public.profiles (id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  reviewed_by   uuid references public.profiles (id),
  reviewed_at   timestamptz,
  reject_reason text
);

-- ---------------- عقود البيع ----------------
create table public.contracts (
  id                 uuid primary key default gen_random_uuid(),
  customer_id        uuid not null references public.customers (id) on delete restrict,
  unit_id            uuid not null references public.units (id) on delete restrict,
  contract_date      date not null default current_date,
  total_price        numeric(14, 2) not null check (total_price > 0),
  down_payment       numeric(14, 2) not null default 0 check (down_payment >= 0),
  installments_count int not null check (installments_count between 0 and 600),
  frequency          public.pay_frequency not null default 'monthly',
  first_due_date     date not null,
  notes              text,
  status             public.review_status not null default 'pending',
  created_by         uuid references public.profiles (id),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  reviewed_by        uuid references public.profiles (id),
  reviewed_at        timestamptz,
  reject_reason      text,
  check (down_payment <= total_price),
  check (installments_count > 0 or down_payment = total_price)
);
-- الوحدة متتباعش مرتين: عقد واحد بس غير مرفوض لكل وحدة
create unique index contracts_one_per_unit on public.contracts (unit_id) where status <> 'rejected';
create index contracts_customer_idx on public.contracts (customer_id);

-- ---------------- الأقساط (بيعملها النظام لما العقد يتعتمد) ----------------
create table public.installments (
  id          uuid primary key default gen_random_uuid(),
  contract_id uuid not null references public.contracts (id) on delete cascade,
  seq         int not null,            -- 0 = المقدم
  due_date    date not null,
  amount      numeric(14, 2) not null check (amount >= 0),
  unique (contract_id, seq)
);

-- ---------------- التحصيلات ----------------
create table public.payments (
  id             uuid primary key default gen_random_uuid(),
  receipt_no     bigint generated always as identity unique,   -- رقم الإيصال
  installment_id uuid not null references public.installments (id) on delete restrict,
  amount         numeric(14, 2) not null check (amount > 0),
  paid_on        date not null default current_date,
  method         public.pay_method not null default 'cash',
  notes          text,
  status         public.review_status not null default 'pending',
  created_by     uuid references public.profiles (id),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  reviewed_by    uuid references public.profiles (id),
  reviewed_at    timestamptz,
  reject_reason  text
);
create index payments_installment_idx on public.payments (installment_id);

-- =====================================================================
-- عمل جدول الأقساط
-- القسط الأخير بياخد فرق التقريب علشان المجموع يطلع مظبوط بالقرش
-- =====================================================================
create or replace function public.generate_installments(c public.contracts)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  n    int := c.installments_count;
  rest numeric(14, 2) := c.total_price - c.down_payment;
  base numeric(14, 2);
  step interval;
begin
  if exists (select 1 from public.installments where contract_id = c.id) then
    return;
  end if;
  if c.down_payment > 0 then
    insert into public.installments (contract_id, seq, due_date, amount)
    values (c.id, 0, c.contract_date, c.down_payment);
  end if;
  if n = 0 then
    return;
  end if;
  base := trunc(rest / n, 2);
  step := case c.frequency
            when 'monthly'    then interval '1 month'
            when 'quarterly'  then interval '3 months'
            when 'semiannual' then interval '6 months'
            else interval '1 year'
          end;
  for i in 1..n loop
    insert into public.installments (contract_id, seq, due_date, amount)
    values (c.id, i, (c.first_due_date + step * (i - 1))::date,
            case when i = n then rest - base * (n - 1) else base end);
  end loop;
end;
$$;

-- =====================================================================
-- قواعد العقود
-- =====================================================================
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
     or (old.status = 'rejected' and new.status = 'pending') then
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

-- بيغيّر حالة الوحدة ويعمل الأقساط حسب حالة العقد
create or replace function public.sync_contract()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform set_config('app.system_update', 'on', true);

  if tg_op = 'DELETE' then
    update public.units set sale_state = 'available' where id = old.unit_id;
  else
    if tg_op = 'UPDATE' and new.unit_id is distinct from old.unit_id then
      update public.units set sale_state = 'available' where id = old.unit_id;
    end if;
    if new.status = 'approved' then
      update public.units set sale_state = 'sold' where id = new.unit_id;
      perform public.generate_installments(new);
    elsif new.status = 'rejected' then
      update public.units set sale_state = 'available' where id = new.unit_id;
    else
      update public.units set sale_state = 'reserved' where id = new.unit_id;
    end if;
  end if;

  perform set_config('app.system_update', 'off', true);
  return null;
end;
$$;

-- =====================================================================
-- قواعد التحصيل: العقد لازم يكون معتمد، والمبلغ ميزيدش عن الباقي من القسط
-- (الباقي = القسط ناقص كل التحصيلات المعتمدة واللي لسه قيد المراجعة)
-- =====================================================================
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

-- ---------------- ربط الـ triggers ----------------
-- (بالترتيب الأبجدي: enforce_review الأول، وبعده validate)
create trigger customers_enforce_review before insert or update on public.customers
  for each row execute function public.enforce_review();

create trigger contracts_enforce_review before insert or update on public.contracts
  for each row execute function public.enforce_review();
create trigger contracts_validate before insert or update on public.contracts
  for each row execute function public.validate_contract();
create trigger contracts_sync after insert or update or delete on public.contracts
  for each row execute function public.sync_contract();

create trigger payments_enforce_review before insert or update on public.payments
  for each row execute function public.enforce_review();
create trigger payments_validate before insert or update on public.payments
  for each row execute function public.validate_payment();

create trigger customers_audit after insert or update or delete on public.customers
  for each row execute function public.log_change();
create trigger contracts_audit after insert or update or delete on public.contracts
  for each row execute function public.log_change();
create trigger payments_audit after insert or update or delete on public.payments
  for each row execute function public.log_change();

-- =====================================================================
-- عروض جاهزة للتطبيق (بتحترم الـ RLS)
-- =====================================================================
create view public.installments_view with (security_invoker = true) as
select
  i.*,
  coalesce(p.paid, 0)    as paid,
  coalesce(p.pending, 0) as pending_amount,
  case
    when coalesce(p.paid, 0) >= i.amount then 'paid'
    when i.due_date < (now() at time zone 'Africa/Cairo')::date then 'late'
    when coalesce(p.paid, 0) > 0 then 'partial'
    else 'upcoming'
  end as pay_state
from public.installments i
left join lateral (
  select sum(amount) filter (where status = 'approved') as paid,
         sum(amount) filter (where status = 'pending')  as pending
  from public.payments where installment_id = i.id
) p on true;

create view public.contracts_view with (security_invoker = true) as
select
  c.*,
  cu.full_name  as customer_name,
  u.unit_type || ' ' || u.unit_number
    || coalesce(' • عمارة ' || u.building, '') as unit_title,
  pr.name       as project_name,
  coalesce(s.paid, 0)        as paid,
  coalesce(s.late_amount, 0) as late_amount,
  s.next_due_date
from public.contracts c
join public.customers cu on cu.id = c.customer_id
join public.units u      on u.id = c.unit_id
join public.projects pr  on pr.id = u.project_id
left join lateral (
  select sum(iv.paid) as paid,
         sum(iv.amount - iv.paid) filter (where iv.pay_state = 'late') as late_amount,
         min(iv.due_date) filter (where iv.pay_state <> 'paid') as next_due_date
  from public.installments_view iv where iv.contract_id = c.id
) s on true;

create view public.customers_view with (security_invoker = true) as
select
  cu.*,
  (select count(*) from public.contracts c where c.customer_id = cu.id and c.status <> 'rejected') as contracts_count,
  coalesce((select sum(cv.late_amount) from public.contracts_view cv where cv.customer_id = cu.id), 0) as late_amount
from public.customers cu;

-- =====================================================================
-- الصلاحيات
-- =====================================================================
alter table public.customers    enable row level security;
alter table public.contracts    enable row level security;
alter table public.installments enable row level security;
alter table public.payments     enable row level security;

create policy customers_select on public.customers for select to authenticated using (true);
create policy customers_insert on public.customers for insert to authenticated with check (true);
create policy customers_update on public.customers for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved')) with check (true);
create policy customers_delete on public.customers for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

create policy contracts_select on public.contracts for select to authenticated using (true);
create policy contracts_insert on public.contracts for insert to authenticated with check (true);
create policy contracts_update on public.contracts for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved')) with check (true);
create policy contracts_delete on public.contracts for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

create policy installments_select on public.installments for select to authenticated using (true);

create policy payments_select on public.payments for select to authenticated using (true);
create policy payments_insert on public.payments for insert to authenticated with check (true);
create policy payments_update on public.payments for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved')) with check (true);
create policy payments_delete on public.payments for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

grant select, insert, update, delete on public.customers, public.contracts, public.payments to authenticated;
grant select on public.installments, public.installments_view, public.contracts_view, public.customers_view to authenticated;
grant usage, select on all sequences in schema public to authenticated;
-- الأقساط بيعملها النظام بس: مفيش أي كتابة عليها من التطبيق
revoke insert, update, delete, truncate on public.installments from authenticated, anon;
