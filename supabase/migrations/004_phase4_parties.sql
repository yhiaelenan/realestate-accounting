-- =====================================================================
-- المرحلة الرابعة: المقاولين والموردين + المستخلصات/الفواتير + دفعاتهم
-- يتشغّل بعد 003، مرة واحدة من SQL Editor
-- الدفعات نفسها بتتسجل كحركة مصروف في الخزنة (transactions.party_id)
-- علشان رصيد الخزنة يفضل حقيقي ومفيش فلوس بتتسجل في مكانين.
-- =====================================================================

create type public.party_kind as enum ('contractor', 'supplier');

create table public.parties (
  id            uuid primary key default gen_random_uuid(),
  kind          public.party_kind not null,
  name          text not null check (length(trim(name)) > 0),
  phone         text,
  specialty     text,                 -- خرسانة / كهرباء / حديد ...
  notes         text,
  status        public.review_status not null default 'pending',
  created_by    uuid references public.profiles (id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  reviewed_by   uuid references public.profiles (id),
  reviewed_at   timestamptz,
  reject_reason text
);

-- المستخلص (للمقاول) أو الفاتورة (للمورد)
create table public.claims (
  id            uuid primary key default gen_random_uuid(),
  party_id      uuid not null references public.parties (id) on delete restrict,
  project_id    uuid references public.projects (id) on delete restrict,
  claim_no      text,
  claim_date    date not null default current_date,
  description   text,
  gross_amount  numeric(14, 2) not null check (gross_amount > 0),
  deductions    numeric(14, 2) not null default 0 check (deductions >= 0),  -- تأمين أعمال / خصومات
  net_amount    numeric(14, 2) generated always as (gross_amount - deductions) stored,
  status        public.review_status not null default 'pending',
  created_by    uuid references public.profiles (id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  reviewed_by   uuid references public.profiles (id),
  reviewed_at   timestamptz,
  reject_reason text,
  check (deductions <= gross_amount)
);
create index claims_party_idx on public.claims (party_id);

alter table public.transactions add column party_id uuid references public.parties (id) on delete restrict;
alter table public.transactions add constraint transactions_party_expense check (party_id is null or kind = 'expense');
create index transactions_party_idx on public.transactions (party_id);

-- =====================================================================
-- القواعد
-- =====================================================================
create or replace function public.validate_claim()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' and old.status = 'approved' then
    raise exception 'المستخلص معتمد ومينفعش يتعدّل';
  end if;
  if new.status = 'approved' and not exists (select 1 from public.parties where id = new.party_id and status = 'approved') then
    raise exception 'اعتمد المقاول/المورد الأول';
  end if;
  return new;
end;
$$;

-- قواعد الحركات + شرط إن الدفعة لمقاول/مورد معتمد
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

create trigger parties_enforce_review before insert or update on public.parties
  for each row execute function public.enforce_review();
create trigger parties_audit after insert or update or delete on public.parties
  for each row execute function public.log_change();
create trigger claims_enforce_review before insert or update on public.claims
  for each row execute function public.enforce_review();
create trigger claims_validate before insert or update on public.claims
  for each row execute function public.validate_claim();
create trigger claims_audit after insert or update or delete on public.claims
  for each row execute function public.log_change();

-- =====================================================================
-- الحسابات: مستحق كام لكل مقاول/مورد
-- =====================================================================
create view public.parties_view with (security_invoker = true) as
select p.*,
       coalesce(c.total, 0)        as claims_total,
       coalesce(c.pending, 0)      as claims_pending,
       coalesce(t.paid, 0)         as paid_total,
       coalesce(t.pending, 0)      as paid_pending,
       coalesce(c.total, 0) - coalesce(t.paid, 0) as balance   -- موجب = ليه فلوس، سالب = واخد دفعة مقدمة
from public.parties p
left join lateral (
  select sum(net_amount) filter (where status = 'approved') as total,
         sum(net_amount) filter (where status = 'pending')  as pending
  from public.claims where party_id = p.id) c on true
left join lateral (
  select sum(amount) filter (where status = 'approved') as paid,
         sum(amount) filter (where status = 'pending')  as pending
  from public.transactions where party_id = p.id) t on true;

-- اسم المقاول/المورد في دفتر الخزنة (عمود جديد في الآخر)
create or replace view public.ledger_view with (security_invoker = true) as
select t.id, 'transaction'::text as source, t.kind::text as kind, t.account_id,
       case when t.kind = 'income' then t.amount else -t.amount end as signed_amount,
       t.amount, t.txn_date as entry_date, t.category, t.description, t.project_id,
       t.status, t.created_by, t.created_at, t.reject_reason, t.to_account_id as other_account_id,
       pa.name as party_name
from public.transactions t
left join public.parties pa on pa.id = t.party_id
union all
select t.id, 'transaction', 'transfer_in', t.to_account_id,
       t.amount, t.amount, t.txn_date, t.category, t.description, t.project_id,
       t.status, t.created_by, t.created_at, t.reject_reason, t.account_id, null
from public.transactions t
where t.kind = 'transfer'
union all
select p.id, 'payment', 'collection', p.account_id,
       p.amount, p.amount, p.paid_on, 'تحصيل أقساط',
       'إيصال ' || p.receipt_no || ' • ' || cu.full_name
         || ' • ' || case when i.seq = 0 then 'المقدم' else 'القسط ' || i.seq end,
       u.project_id, p.status, p.created_by, p.created_at, p.reject_reason, null, null
from public.payments p
join public.installments i on i.id = p.installment_id
join public.contracts c    on c.id = i.contract_id
join public.customers cu   on cu.id = c.customer_id
join public.units u        on u.id = c.unit_id;

-- =====================================================================
-- الصلاحيات (زي العملاء بالظبط)
-- =====================================================================
alter table public.parties enable row level security;
alter table public.claims  enable row level security;

create policy parties_select on public.parties for select to authenticated using (true);
create policy parties_insert on public.parties for insert to authenticated with check (true);
create policy parties_update on public.parties for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved')) with check (true);
create policy parties_delete on public.parties for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

create policy claims_select on public.claims for select to authenticated using (true);
create policy claims_insert on public.claims for insert to authenticated with check (true);
create policy claims_update on public.claims for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved')) with check (true);
create policy claims_delete on public.claims for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

grant select, insert, update, delete on public.parties, public.claims to authenticated;
grant select on public.parties_view, public.ledger_view to authenticated;
