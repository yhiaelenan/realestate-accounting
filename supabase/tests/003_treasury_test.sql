begin;
create temp table r (n int, step text, result text);
grant all on r to authenticated, anon;
insert into auth.users (id, instance_id, aud, role, email) values
 ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-e1@example.invalid'),
 ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-rv@example.invalid');
update public.profiles set role='reviewer' where id='33333333-3333-3333-3333-333333333333';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"11111111-1111-1111-1111-111111111111"}',true);
do $$ begin
  insert into public.accounts(name) values ('TEST خزنة');
  insert into r values (1,'entry adds account','ALLOWED (bad)');
exception when others then insert into r values (1,'entry adds account','blocked: '||sqlerrm);
end $$;
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
update public.accounts set opening_balance = 10000 where name='الخزنة الرئيسية';
insert into r select 2,'balances start', string_agg(name||'='||balance, ', ' order by name) from public.account_balances;
-- entry: expense 3000 from cash, income 500
select set_config('request.jwt.claims','{"sub":"11111111-1111-1111-1111-111111111111"}',true);
insert into public.transactions(kind,account_id,amount,category,description) select 'expense',id,3000,'صيانة','TEST صيانة' from public.accounts where name='الخزنة الرئيسية';
insert into public.transactions(kind,account_id,amount,category) select 'income',id,500,'إيرادات أخرى' from public.accounts where name='الخزنة الرئيسية';
insert into r select 3,'entry txns status', string_agg(kind||':'||status, ', ') from public.transactions;
insert into r select 4,'cash balance / pending (before approval)', balance||' / '||pending_amount from public.account_balances where name='الخزنة الرئيسية';
do $$ begin
  insert into public.transactions(kind,account_id,amount) select 'transfer',id,100 from public.accounts where name='الخزنة الرئيسية';
  insert into r values (5,'transfer without target','ALLOWED (bad)');
exception when others then insert into r values (5,'transfer without target','blocked: '||sqlerrm);
end $$;
-- reviewer approves both
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
update public.transactions set status='approved' where status='pending';
insert into r select 6,'cash balance after approval', balance::text from public.account_balances where name='الخزنة الرئيسية';
-- transfer 5000 cash->bank by reviewer (auto approved)
insert into public.transactions(kind,account_id,to_account_id,amount,description)
  select 'transfer',a.id,b.id,5000,'إيداع في البنك' from public.accounts a, public.accounts b where a.name='الخزنة الرئيسية' and b.name='حساب البنك';
insert into r select 7,'after transfer', string_agg(name||'='||balance, ', ' order by name) from public.account_balances;
-- overdraw cash
do $$ begin
  insert into public.transactions(kind,account_id,amount,category) select 'expense',id,999999,'x' from public.accounts where name='الخزنة الرئيسية';
  insert into r values (8,'reviewer overdraws cash','ALLOWED (bad)');
exception when others then insert into r values (8,'reviewer overdraws cash','blocked: '||sqlerrm);
end $$;
do $$ begin
  update public.transactions set amount=1 where kind='expense' and status='approved';
  insert into r values (9,'edit approved txn','ALLOWED (bad)');
exception when others then insert into r values (9,'edit approved txn','blocked: '||sqlerrm);
end $$;
-- payment goes to default cash account and shows in ledger
insert into public.projects(name) values ('TEST P');
insert into public.units(project_id,unit_number,area,price) select id,'T1',100,100000 from public.projects where name='TEST P';
insert into public.customers(full_name) values ('TEST عميل');
insert into public.contracts(customer_id,unit_id,total_price,down_payment,installments_count,first_due_date)
  select c.id,u.id,100000,20000,4,current_date from public.customers c, public.units u where c.full_name='TEST عميل' and u.unit_number='T1';
insert into public.payments(installment_id,amount) select id,20000 from public.installments where seq=0;
insert into r select 10,'payment account', a.name from public.payments p join public.accounts a on a.id=p.account_id;
insert into r select 11,'cash balance incl. collection', balance::text from public.account_balances where name='الخزنة الرئيسية';
insert into r select 12,'ledger rows for cash', count(*)||' rows: '||string_agg(l.kind||' '||l.signed_amount, ', ' order by l.created_at) from public.ledger_view l join public.accounts a on a.id=l.account_id where a.name='الخزنة الرئيسية';
reset role;
do $$ declare t text; begin
  select string_agg(n || ') ' || step || ' => ' || result, ' | ' order by n) into t from r;
  raise exception 'TEST RESULTS (rolled back): %', t;
end $$;
