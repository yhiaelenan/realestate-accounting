begin;
create temp table r (n int, step text, result text);
grant all on r to authenticated, anon;
insert into auth.users (id, instance_id, aud, role, email) values
 ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-rv@example.invalid');
update public.profiles set role='reviewer' where id='33333333-3333-3333-3333-333333333333';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
insert into r select 1,'start', (select balance::text from public.account_balances where name='الخزنة الرئيسية');
-- مصروف أكبر من الرصيد: لازم يتعتمد والرصيد يبقى بالسالب
insert into public.transactions(kind,account_id,amount,category) select 'expense',id,(select balance from public.account_balances where name='الخزنة الرئيسية')+5000,'neg' from public.accounts where name='الخزنة الرئيسية';
insert into r select 2,'after big expense', (select balance::text from public.account_balances where name='الخزنة الرئيسية')||' status='||(select status::text from public.transactions where category='neg');
-- إيراد 8000 بيسد السالب
insert into public.transactions(kind,account_id,amount,category) select 'income',id,8000,'neg-in' from public.accounts where name='الخزنة الرئيسية';
insert into r select 3,'after income 8000', (select balance::text from public.account_balances where name='الخزنة الرئيسية');
-- إلغاء الإيراد يرجّعه سالب عادي
do $$ begin
  perform public.cancel_approval('transactions',(select id from public.transactions where category='neg-in'),'تجربة');
  insert into r select 4,'cancel income', (select balance::text from public.account_balances where name='الخزنة الرئيسية');
exception when others then insert into r values (4,'cancel income','blocked (bad): '||sqlerrm);
end $$;
select * from r order by n;
rollback;
