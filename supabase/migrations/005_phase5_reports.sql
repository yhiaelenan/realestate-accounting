-- =====================================================================
-- المرحلة الخامسة: الشاشة الرئيسية والتقارير
-- يتشغّل بعد 004. كله قراءة بس (views + function) ومبيغيّرش أي بيانات.
-- security_invoker: كل واحد بيشوف اللي الـ RLS مسموحله بيه
-- =====================================================================

-- ---------------- الأقساط المتأخرة (تقرير المتأخرات) ----------------
create view public.late_installments_view with (security_invoker = true) as
select iv.id, iv.contract_id, iv.seq, iv.due_date,
       iv.amount, iv.paid, iv.amount - iv.paid as remaining, iv.pending_amount,
       ((now() at time zone 'Africa/Cairo')::date - iv.due_date) as days_late,
       c.customer_id, cv.customer_name, cu.phone, cv.unit_title, cv.project_name
from public.installments_view iv
join public.contracts c        on c.id = iv.contract_id and c.status = 'approved'
join public.contracts_view cv  on cv.id = c.id
join public.customers cu       on cu.id = c.customer_id
where iv.pay_state = 'late';

-- ---------------- الأقساط الجاية ----------------
create view public.upcoming_installments_view with (security_invoker = true) as
select iv.id, iv.contract_id, iv.seq, iv.due_date,
       iv.amount, iv.paid, iv.amount - iv.paid as remaining,
       c.customer_id, cv.customer_name, cv.unit_title, cv.project_name
from public.installments_view iv
join public.contracts c        on c.id = iv.contract_id and c.status = 'approved'
join public.contracts_view cv  on cv.id = c.id
where iv.pay_state in ('upcoming', 'partial')
  and iv.due_date >= (now() at time zone 'Africa/Cairo')::date;

-- ---------------- ملخص كل مشروع ----------------
create view public.project_summary_view with (security_invoker = true) as
select p.id, p.name, p.location,
       (select count(*) from public.units u where u.project_id = p.id and u.status = 'approved') as units_total,
       (select count(*) from public.units u where u.project_id = p.id and u.status = 'approved' and u.sale_state = 'available') as units_available,
       (select count(*) from public.units u where u.project_id = p.id and u.status = 'approved' and u.sale_state = 'reserved') as units_reserved,
       (select count(*) from public.units u where u.project_id = p.id and u.status = 'approved' and u.sale_state = 'sold') as units_sold,
       coalesce((select sum(cv.total_price) from public.contracts_view cv join public.units u on u.id = cv.unit_id
                 where u.project_id = p.id and cv.status = 'approved'), 0) as sales_total,
       coalesce((select sum(cv.paid) from public.contracts_view cv join public.units u on u.id = cv.unit_id
                 where u.project_id = p.id and cv.status = 'approved'), 0) as collected,
       coalesce((select sum(cv.late_amount) from public.contracts_view cv join public.units u on u.id = cv.unit_id
                 where u.project_id = p.id and cv.status = 'approved'), 0) as late_amount,
       coalesce((select sum(t.amount) from public.transactions t
                 where t.project_id = p.id and t.status = 'approved' and t.kind = 'expense'), 0) as expenses,
       coalesce((select sum(t.amount) from public.transactions t
                 where t.project_id = p.id and t.status = 'approved' and t.kind = 'income'), 0) as other_income,
       coalesce((select sum(cl.net_amount) from public.claims cl
                 where cl.project_id = p.id and cl.status = 'approved'), 0) as claims_total
from public.projects p
where p.status = 'approved';

-- ---------------- المصروف على كل بند (لكل مشروع أو عام) ----------------
create view public.expense_breakdown_view with (security_invoker = true) as
select t.project_id, coalesce(t.category, 'بدون بند') as category,
       date_trunc('month', t.txn_date)::date as month,
       sum(t.amount) as total, count(*) as entries
from public.transactions t
where t.status = 'approved' and t.kind = 'expense'
group by 1, 2, 3;

-- ---------------- الشاشة الرئيسية: كل الأرقام في طلب واحد ----------------
create or replace function public.dashboard_summary()
returns jsonb
language sql
stable
security invoker
set search_path = public
as $$
  with d as (
    select (now() at time zone 'Africa/Cairo')::date as today,
           date_trunc('month', (now() at time zone 'Africa/Cairo'))::date as month_start
  )
  select jsonb_build_object(
    'today', (select today from d),
    'collected_month', coalesce((select sum(amount) from payments, d where status = 'approved' and paid_on >= d.month_start), 0),
    'expenses_month', coalesce((select sum(amount) from transactions, d where status = 'approved' and kind = 'expense' and txn_date >= d.month_start), 0),
    'income_month', coalesce((select sum(amount) from transactions, d where status = 'approved' and kind = 'income' and txn_date >= d.month_start), 0),
    'late_total', coalesce((select sum(remaining) from late_installments_view), 0),
    'late_customers', (select count(distinct customer_id) from late_installments_view),
    'cash_total', coalesce((select sum(balance) from account_balances where is_active), 0),
    'due_to_parties', coalesce((select sum(balance) from parties_view where status = 'approved' and balance > 0), 0),
    'units_available', (select count(*) from units where status = 'approved' and sale_state = 'available'),
    'units_reserved', (select count(*) from units where status = 'approved' and sale_state = 'reserved'),
    'units_sold', (select count(*) from units where status = 'approved' and sale_state = 'sold'),
    'pending_reviews',
       (select count(*) from projects where status = 'pending') + (select count(*) from units where status = 'pending')
     + (select count(*) from customers where status = 'pending') + (select count(*) from contracts where status = 'pending')
     + (select count(*) from payments where status = 'pending') + (select count(*) from transactions where status = 'pending')
     + (select count(*) from parties where status = 'pending') + (select count(*) from claims where status = 'pending'),
    'upcoming', coalesce((
       select jsonb_agg(x order by x.due_date, x.customer_name) from (
         select contract_id, customer_name, unit_title, seq, due_date, remaining
         from upcoming_installments_view, d
         where due_date <= d.today + 14
         order by due_date limit 8) x), '[]'::jsonb),
    'late', coalesce((
       select jsonb_agg(x order by x.days_late desc) from (
         select contract_id, customer_name, unit_title, seq, due_date, remaining, days_late
         from late_installments_view
         order by days_late desc limit 8) x), '[]'::jsonb)
  );
$$;

grant select on public.late_installments_view, public.upcoming_installments_view,
  public.project_summary_view, public.expense_breakdown_view to authenticated;
grant execute on function public.dashboard_summary() to authenticated;
revoke execute on function public.dashboard_summary() from anon, public;
