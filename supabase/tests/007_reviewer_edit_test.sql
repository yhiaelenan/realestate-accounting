begin;
create temp table r (n int, step text, result text);
grant all on r to authenticated, anon;
insert into auth.users (id, instance_id, aud, role, email) values
 ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-e1@example.invalid'),
 ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-rv@example.invalid');
update public.profiles set role='reviewer' where id='33333333-3333-3333-3333-333333333333';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
create temp table ids(name text, id uuid); grant all on ids to authenticated;
insert into ids select 'acc', id from public.accounts where kind='bank' limit 1;
with t as (insert into public.transactions(kind,account_id,amount,category,description) select 'expense',id,5000,'TEST','غلط' from ids where name='acc' returning id) insert into ids select 'tx', id from t;
insert into r select 1,'bank pending/balance before', (select balance::text from public.account_balances where id=(select id from ids where name='acc'));
select public.cancel_approval('transactions',(select id from ids where name='tx'),'المبلغ غلط');
insert into r select 2,'after cancel', status||' / '||(select balance::text from public.account_balances where id=(select id from ids where name='acc')) from public.transactions where id=(select id from ids where name='tx');
update public.transactions set amount=3000, description='مصحح' where id=(select id from ids where name='tx');
insert into r select 3,'reviewer edits cancelled', status||' reason='||coalesce(reject_reason,'null')||' / bal '||(select balance::text from public.account_balances where id=(select id from ids where name='acc')) from public.transactions where id=(select id from ids where name='tx');
-- entry flow: entry adds, reviewer rejects, reviewer changes reason -> stays rejected
select set_config('request.jwt.claims','{"sub":"11111111-1111-1111-1111-111111111111"}',true);
with t as (insert into public.transactions(kind,account_id,amount,category) select 'expense',id,700,'TEST2' from ids where name='acc' returning id) insert into ids select 'tx2', id from t;
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
update public.transactions set status='rejected', reject_reason='ناقص فاتورة' where id=(select id from ids where name='tx2');
update public.transactions set reject_reason='ناقص فاتورة ورقم المورد' where id=(select id from ids where name='tx2');
insert into r select 4,'reviewer changes reject reason', status||' / '||reject_reason from public.transactions where id=(select id from ids where name='tx2');
-- entry edits own rejected -> pending
select set_config('request.jwt.claims','{"sub":"11111111-1111-1111-1111-111111111111"}',true);
update public.transactions set amount=750 where id=(select id from ids where name='tx2');
insert into r select 5,'entry edits rejected', status||' reason='||coalesce(reject_reason,'null') from public.transactions where id=(select id from ids where name='tx2');
-- reviewer edits pending -> stays pending
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
update public.transactions set amount=760 where id=(select id from ids where name='tx2');
insert into r select 6,'reviewer edits pending', status::text from public.transactions where id=(select id from ids where name='tx2');
reset role;
do $$ declare t text; begin
  select string_agg(n || ') ' || step || ' => ' || result, ' | ' order by n) into t from r;
  raise exception 'TEST RESULTS (rolled back): %', t;
end $$;
