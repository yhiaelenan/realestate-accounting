begin;
create temp table r (n int, step text, result text);
grant all on r to authenticated, anon;
insert into auth.users (id, instance_id, aud, role, email) values
 ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-e1@example.invalid'),
 ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000000','authenticated','authenticated','t-rv@example.invalid');
update public.profiles set role='reviewer' where id='33333333-3333-3333-3333-333333333333';
set local role authenticated;
-- entry adds contractor + claim
select set_config('request.jwt.claims','{"sub":"11111111-1111-1111-1111-111111111111"}',true);
insert into public.parties(kind,name,specialty) values ('contractor','TEST مقاول','خرسانة');
insert into public.claims(party_id,claim_no,gross_amount,deductions) select id,'1',100000,5000 from public.parties where name='TEST مقاول';
insert into r select 1,'entry party/claim status', p.status||' / '||c.status||' net='||c.net_amount from public.parties p join public.claims c on c.party_id=p.id where p.name='TEST مقاول';
-- reviewer approves claim before party
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
do $$ begin
  update public.claims set status='approved' where claim_no='1' and party_id=(select id from public.parties where name='TEST مقاول');
  insert into r values (2,'approve claim before party','ALLOWED (bad)');
exception when others then insert into r values (2,'approve claim before party','blocked: '||sqlerrm);
end $$;
update public.parties set status='approved' where name='TEST مقاول';
update public.claims set status='approved' where party_id=(select id from public.parties where name='TEST مقاول');
insert into r select 3,'after approvals', 'claims='||claims_total||' paid='||paid_total||' balance='||balance from public.parties_view where name='TEST مقاول';
-- deductions > gross
do $$ begin
  insert into public.claims(party_id,gross_amount,deductions) select id,100,200 from public.parties where name='TEST مقاول';
  insert into r values (4,'deductions > gross','ALLOWED (bad)');
exception when others then insert into r values (4,'deductions > gross','blocked: '||sqlerrm);
end $$;
-- payment to party on income kind
do $$ begin
  insert into public.transactions(kind,account_id,amount,party_id) select 'income',a.id,10,p.id from public.accounts a, public.parties p where a.name='حساب البنك' and p.name='TEST مقاول';
  insert into r values (5,'party on income','ALLOWED (bad)');
exception when others then insert into r values (5,'party on income','blocked: '||sqlerrm);
end $$;
-- reviewer pays 60000 from bank
insert into public.transactions(kind,account_id,amount,party_id,category) select 'expense',a.id,60000,p.id,'مقاولين' from public.accounts a, public.parties p where a.name='حساب البنك' and p.name='TEST مقاول';
insert into r select 6,'after payment', 'paid='||paid_total||' balance='||balance from public.parties_view where name='TEST مقاول';
insert into r select 7,'ledger party name', party_name||' '||signed_amount from public.ledger_view where party_name='TEST مقاول';
-- edit approved claim
do $$ begin
  update public.claims set gross_amount=1 where party_id=(select id from public.parties where name='TEST مقاول');
  insert into r values (8,'edit approved claim','ALLOWED (bad)');
exception when others then insert into r values (8,'edit approved claim','blocked: '||sqlerrm);
end $$;
-- entry pays pending to unapproved party -> pending allowed; approving blocked
select set_config('request.jwt.claims','{"sub":"11111111-1111-1111-1111-111111111111"}',true);
insert into public.parties(kind,name) values ('supplier','TEST مورد');
insert into public.transactions(kind,account_id,amount,party_id,category) select 'expense',a.id,500,p.id,'موردين' from public.accounts a, public.parties p where a.name='حساب البنك' and p.name='TEST مورد';
select set_config('request.jwt.claims','{"sub":"33333333-3333-3333-3333-333333333333"}',true);
do $$ begin
  update public.transactions set status='approved' where party_id=(select id from public.parties where name='TEST مورد');
  insert into r values (9,'approve payment to unapproved supplier','ALLOWED (bad)');
exception when others then insert into r values (9,'approve payment to unapproved supplier','blocked: '||sqlerrm);
end $$;
insert into r select 10,'supplier pending', 'paid_pending='||paid_pending||' balance='||balance from public.parties_view where name='TEST مورد';
-- cash overdraw message formatting
do $$ begin
  insert into public.transactions(kind,account_id,amount,category) select 'expense',id,99999999,'x' from public.accounts where name='الخزنة الرئيسية';
  insert into r values (11,'overdraw msg','ALLOWED (bad)');
exception when others then insert into r values (11,'overdraw msg','blocked: '||sqlerrm);
end $$;
reset role;
do $$ declare t text; begin
  select string_agg(n || ') ' || step || ' => ' || result, ' | ' order by n) into t from r;
  raise exception 'TEST RESULTS (rolled back): %', t;
end $$;
