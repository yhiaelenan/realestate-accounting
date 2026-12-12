-- =====================================================================
-- المرحلة التالتة: الخزن والبنوك + المصروفات والإيرادات والتحويلات
-- يتشغّل بعد 002، مرة واحدة من SQL Editor
-- =====================================================================

create type public.account_kind as enum ('cash', 'bank');
create type public.txn_kind     as enum ('expense', 'income', 'transfer');

-- ---------------- الخزن والحسابات البنكية (المراجع بس اللي يضيفها) ----------------
create table public.accounts (
  id              uuid primary key default gen_random_uuid(),
  name            text not null check (length(trim(name)) > 0),
  kind            public.account_kind not null default 'cash',
  opening_balance numeric(14, 2) not null default 0,
  is_active       boolean not null default true,
  created_at      timestamptz not null default now()
);

insert into public.accounts (name, kind) values
  ('الخزنة الرئيسية', 'cash'),
  ('حساب البنك', 'bank');

-- ---------------- الحركات ----------------
create table public.transactions (
  id            uuid primary key default gen_random_uuid(),
  kind          public.txn_kind not null,
  account_id    uuid not null references public.accounts (id) on delete restrict,
  to_account_id uuid references public.accounts (id) on delete restrict,   -- للتحويل بس
  amount        numeric(14, 2) not null check (amount > 0),
  category      text,                                                      -- صيانة / عمولات / إدارية ...
  project_id    uuid references public.projects (id) on delete restrict,
  txn_date      date not null default current_date,
  description   text,
  status        public.review_status not null default 'pending',
  created_by    uuid references public.profiles (id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  reviewed_by   uuid references public.profiles (id),
  reviewed_at   timestamptz,
  reject_reason text,
  check ((kind = 'transfer') = (to_account_id is not null)),
  check (to_account_id is null or to_account_id <> account_id)
);
create index transactions_account_idx on public.transactions (account_id);
create index transactions_to_account_idx on public.transactions (to_account_id);

-- التحصيل بيدخل خزنة معيّنة
alter table public.payments add column account_id uuid references public.accounts (id) on delete restrict;
update public.payments set account_id = (select id from public.accounts where kind = 'cash' order by created_at limit 1)
  where account_id is null;

create or replace function public.default_payment_account()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.account_id is null then
    new.account_id := (select id from public.accounts where kind = 'cash' and is_active order by created_at limit 1);
  end if;
  return new;
end;
$$;

create trigger payments_default_account before insert on public.payments
  for each row execute function public.default_payment_account();

-- =====================================================================
-- دفتر الحركات: كل اللي دخل وخرج من كل خزنة (موجب = داخل، سالب = خارج)
-- =====================================================================
create view public.ledger_view with (security_invoker = true) as
select t.id, 'transaction'::text as source, t.kind::text as kind, t.account_id,
       case when t.kind = 'income' then t.amount else -t.amount end as signed_amount,
       t.amount, t.txn_date as entry_date, t.category, t.description, t.project_id,
       t.status, t.created_by, t.created_at, t.reject_reason, t.to_account_id as other_account_id
from public.transactions t
union all
select t.id, 'transaction', 'transfer_in', t.to_account_id,
       t.amount, t.amount, t.txn_date, t.category, t.description, t.project_id,
       t.status, t.created_by, t.created_at, t.reject_reason, t.account_id
from public.transactions t
where t.kind = 'transfer'
union all
select p.id, 'payment', 'collection', p.account_id,
       p.amount, p.amount, p.paid_on, 'تحصيل أقساط',
       'إيصال ' || p.receipt_no || ' • ' || cu.full_name
         || ' • ' || case when i.seq = 0 then 'المقدم' else 'القسط ' || i.seq end,
       u.project_id, p.status, p.created_by, p.created_at, p.reject_reason, null
from public.payments p
join public.installments i on i.id = p.installment_id
join public.contracts c    on c.id = i.contract_id
join public.customers cu   on cu.id = c.customer_id
join public.units u        on u.id = c.unit_id;

create view public.account_balances with (security_invoker = true) as
select a.*,
       a.opening_balance + coalesce((
         select sum(l.signed_amount) from public.ledger_view l
         where l.account_id = a.id and l.status = 'approved'), 0) as balance,
       coalesce((
         select sum(l.signed_amount) from public.ledger_view l
         where l.account_id = a.id and l.status = 'pending'), 0) as pending_amount
from public.accounts a;

-- =====================================================================
-- قواعد الحركات
-- - الحركة المعتمدة مبتتعدّلش (الغلط يتصلح بحركة عكسية)
-- - الخزنة النقدي متنزلش تحت الصفر (البنك ممكن، علشان السحب على المكشوف)
-- =====================================================================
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

  if new.status = 'approved' and new.kind in ('expense', 'transfer') then
    select kind into v_kind from public.accounts where id = new.account_id;
    if v_kind = 'cash' then
      select balance into v_balance from public.account_balances where id = new.account_id;
      if v_balance - new.amount < 0 then
        raise exception 'رصيد الخزنة مش كفاية (الرصيد %)', v_balance;
      end if;
    end if;
  end if;
  return new;
end;
$$;

create trigger transactions_enforce_review before insert or update on public.transactions
  for each row execute function public.enforce_review();
create trigger transactions_validate before insert or update on public.transactions
  for each row execute function public.validate_transaction();
create trigger transactions_audit after insert or update or delete on public.transactions
  for each row execute function public.log_change();
create trigger accounts_audit after insert or update or delete on public.accounts
  for each row execute function public.log_change();

-- =====================================================================
-- الصلاحيات
-- =====================================================================
alter table public.accounts     enable row level security;
alter table public.transactions enable row level security;

create policy accounts_select on public.accounts for select to authenticated using (true);
create policy accounts_insert on public.accounts for insert to authenticated with check (public.is_reviewer());
create policy accounts_update on public.accounts for update to authenticated
  using (public.is_reviewer()) with check (public.is_reviewer());

create policy transactions_select on public.transactions for select to authenticated using (true);
create policy transactions_insert on public.transactions for insert to authenticated with check (true);
create policy transactions_update on public.transactions for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved')) with check (true);
create policy transactions_delete on public.transactions for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

grant select, insert, update on public.accounts to authenticated;
revoke delete, truncate on public.accounts from authenticated, anon;
grant select, insert, update, delete on public.transactions to authenticated;
grant select on public.ledger_view, public.account_balances to authenticated;
