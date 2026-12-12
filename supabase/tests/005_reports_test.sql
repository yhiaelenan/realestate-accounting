begin;
insert into auth.users (id, instance_id, aud, role, email) values
 ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-rv@example.invalid');
update public.profiles set role='reviewer' where id='33333333-3333-3333-3333-333333333333';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
update public.accounts set opening_balance=1000 where name='الخزنة الرئيسية';
insert into public.projects(name) values ('TEST P');
insert into public.units(project_id,unit_number,area,price) select id,'T1',100,120000 from public.projects where name='TEST P';
insert into public.units(project_id,unit_number,area,price) select id,'T2',100,90000 from public.projects where name='TEST P';
insert into public.customers(full_name,phone) values ('TEST عميل','0100');
-- contract started 3 months ago: down 20000 + 4 monthly x 25000 from 2 months ago => 2 installments late
insert into public.contracts(customer_id,unit_id,contract_date,total_price,down_payment,installments_count,first_due_date)
  select c.id,u.id,current_date-90,120000,20000,4,current_date-60 from public.customers c, public.units u where c.full_name='TEST عميل' and u.unit_number='T1';
insert into public.payments(installment_id,amount,paid_on) select id,20000,current_date from public.installments where seq=0;
insert into public.payments(installment_id,amount,paid_on) select id,10000,current_date from public.installments where seq=1;
insert into public.transactions(kind,account_id,amount,category,project_id) select 'expense',a.id,5000,'عمالة',p.id from public.accounts a, public.projects p where a.name='حساب البنك' and p.name='TEST P';
reset role;
do $$ declare j jsonb; ps text; lt text; begin
  set local role authenticated;
  j := public.dashboard_summary();
  select string_agg(name||': units '||units_total||'/'||units_sold||' sold, sales '||sales_total||', collected '||collected||', late '||late_amount||', exp '||expenses, '; ') into ps from public.project_summary_view;
  select string_agg(seq||':'||remaining||' ('||days_late||'d)', ', ' order by seq) into lt from public.late_installments_view;
  reset role;
  raise exception 'TEST RESULTS (rolled back): DASH=% | PROJ=% | LATE=%', j - 'upcoming' - 'late' - 'today', ps, lt;
end $$;
