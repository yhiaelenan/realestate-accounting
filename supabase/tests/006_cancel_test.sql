begin;
create temp table r (n int, step text, result text);
grant all on r to authenticated, anon;
insert into auth.users (id, instance_id, aud, role, email) values
 ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-e1@example.invalid'),
 ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-rv@example.invalid');
update public.profiles set role='reviewer' where id='33333333-3333-3333-3333-333333333333';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
insert into public.projects(name) values ('TEST P');
insert into public.units(project_id,unit_number,area,price) select id,'T1',100,100000 from public.projects where name='TEST P';
insert into public.customers(full_name) values ('TEST عميل');
insert into public.contracts(customer_id,unit_id,total_price,down_payment,installments_count,first_due_date)
  select c.id,u.id,100000,20000,4,current_date+30 from public.customers c, public.units u where c.full_name='TEST عميل' and u.unit_number='T1';
insert into public.payments(installment_id,amount) select id,20000 from public.installments where seq=0;
insert into r select 1,'after payment', 'cash='||(select balance from public.account_balances where name='الخزنة الرئيسية')||' state='||(select pay_state from public.installments_view where seq=0);
-- entry tries cancel
select set_config('request.jwt.claims','{"sub":"11111111-1111-1111-1111-111111111111"}',true);
do $$ begin
  perform public.cancel_approval('payments',(select id from public.payments limit 1),'غلط');
  insert into r values (2,'entry cancels','ALLOWED (bad)');
exception when others then insert into r values (2,'entry cancels','blocked: '||sqlerrm);
end $$;
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
do $$ begin
  perform public.cancel_approval('payments',(select id from public.payments limit 1),'  ');
  insert into r values (3,'cancel without reason','ALLOWED (bad)');
exception when others then insert into r values (3,'cancel without reason','blocked: '||sqlerrm);
end $$;
-- spend 15000 cash then try cancel payment => cash would be 5000-20000 <0
insert into public.transactions(kind,account_id,amount,category) select 'expense',id,15000,'x' from public.accounts where name='الخزنة الرئيسية';
do $$ begin
  perform public.cancel_approval('payments',(select id from public.payments limit 1),'غلط');
  insert into r values (4,'cancel payment after spending','ALLOWED (bad)');
exception when others then insert into r values (4,'cancel payment after spending','blocked: '||sqlerrm);
end $$;
insert into r select 5,'state unchanged after blocked', (select status::text from public.payments limit 1);
-- cancel the expense, then cancel payment works
insert into r select 51,'before cancels', 'tx='||coalesce((select string_agg(status::text,',') from public.transactions where category='x'),'none')||' pay='||coalesce((select string_agg(status::text,',') from public.payments),'none')||' flag='||coalesce(current_setting('app.cancelling', true),'null');
do $$ begin
  perform public.cancel_approval('transactions',(select id from public.transactions where category='x'),'اتسجل بالغلط');
  insert into r values (52,'cancel expense','ok');
exception when others then insert into r values (52,'cancel expense','ERR: '||sqlerrm);
end $$;
do $$ begin
  perform public.cancel_approval('payments',(select id from public.payments limit 1),'العميل مدفعش فعلًا');
  insert into r values (53,'cancel payment','ok');
exception when others then insert into r values (53,'cancel payment','ERR: '||sqlerrm);
end $$;
insert into r select 6,'after cancels', 'cash='||(select balance from public.account_balances where name='الخزنة الرئيسية')||' inst='||(select pay_state from public.installments_view where seq=0)||' pay='||p.status||' reason='||p.reject_reason||' by_set='||(p.cancelled_by is not null) from public.payments p;
do $$ begin
  perform public.cancel_approval('payments',(select id from public.payments limit 1),'تاني');
  insert into r values (7,'cancel twice','ALLOWED (bad)');
exception when others then insert into r values (7,'cancel twice','blocked: '||sqlerrm);
end $$;
do $$ declare n int; begin
  delete from public.payments where id=(select id from public.payments limit 1);
  get diagnostics n = row_count;
  insert into r values (8,'delete cancelled payment', n||' rows deleted');
end $$;
-- claim cancel
insert into public.parties(kind,name) values ('contractor','TEST مقاول');
insert into public.claims(party_id,gross_amount) select id,50000 from public.parties where name='TEST مقاول';
insert into r select 81,'claim before', coalesce((select string_agg(status::text,',') from public.claims),'none');
do $$ begin
  perform public.cancel_approval('claims',(select id from public.claims limit 1),'رقم غلط');
exception when others then insert into r values (82,'cancel claim','ERR: '||sqlerrm);
end $$;
insert into r select 9,'party after claim cancel', 'claims='||claims_total||' balance='||balance from public.parties_view where name='TEST مقاول';
-- normal rule still active: edit approved expense blocked
insert into public.transactions(kind,account_id,amount,category) select 'income',id,100,'y' from public.accounts where name='الخزنة الرئيسية';
do $$ begin
  update public.transactions set amount=1 where category='y';
  insert into r values (10,'edit approved still blocked','ALLOWED (bad)');
exception when others then insert into r values (10,'edit approved still blocked','blocked: '||sqlerrm);
end $$;
insert into r select 11,'audit rows for cancel', count(*)::text from public.audit_log where action='UPDATE' and new_data->>'reject_reason' like 'اتلغى%';
reset role;
do $$ declare t text; begin
  select string_agg(n || ') ' || step || ' => ' || result, ' | ' order by n) into t from r;
  raise exception 'TEST RESULTS (rolled back): %', t;
end $$;
