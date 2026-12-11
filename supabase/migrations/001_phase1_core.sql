-- =====================================================================
-- برنامج حسابات العقارات — المرحلة الأولى
-- المستخدمين والصلاحيات + نظام الموافقة + المشاريع والوحدات + سجل التعديلات
-- يتشغّل مرة واحدة من: Supabase Dashboard > SQL Editor
-- =====================================================================

-- ---------- الأنواع ----------
create type public.app_role      as enum ('entry', 'reviewer');          -- مدخل بيانات / مراجع
create type public.review_status as enum ('pending', 'approved', 'rejected');
create type public.unit_state    as enum ('available', 'reserved', 'sold');

-- ---------- المستخدمين ----------
create table public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  full_name  text not null default '',
  role       public.app_role not null default 'entry',
  created_at timestamptz not null default now()
);

-- أي مستخدم يتعمل من لوحة Supabase بياخد profile تلقائي بدور "مدخل بيانات"
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', new.email));
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_reviewer()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles where id = auth.uid() and role = 'reviewer'
  );
$$;

-- ---------- المشاريع ----------
create table public.projects (
  id            uuid primary key default gen_random_uuid(),
  name          text not null check (length(trim(name)) > 0),
  location      text,
  notes         text,
  -- أعمدة المراجعة (موجودة في كل جدول بيحتاج موافقة)
  status        public.review_status not null default 'pending',
  created_by    uuid references public.profiles (id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  reviewed_by   uuid references public.profiles (id),
  reviewed_at   timestamptz,
  reject_reason text
);

-- ---------- الوحدات ----------
create table public.units (
  id            uuid primary key default gen_random_uuid(),
  project_id    uuid not null references public.projects (id) on delete restrict,
  building      text,                                  -- العمارة / البرج
  floor         text,                                  -- الدور
  unit_number   text not null check (length(trim(unit_number)) > 0),
  unit_type     text not null default 'شقة',            -- شقة / محل / فيلا / ...
  area          numeric(10, 2) not null check (area > 0),     -- م²
  price         numeric(14, 2) not null check (price >= 0),   -- جنيه
  sale_state    public.unit_state not null default 'available',
  notes         text,
  status        public.review_status not null default 'pending',
  created_by    uuid references public.profiles (id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  reviewed_by   uuid references public.profiles (id),
  reviewed_at   timestamptz,
  reject_reason text
);

-- مفيش وحدتين بنفس الرقم في نفس العمارة في نفس المشروع
create unique index units_unique_number
  on public.units (project_id, coalesce(building, ''), unit_number);
create index units_project_idx on public.units (project_id);

-- =====================================================================
-- نظام الموافقة
-- - المدخل: أي حاجة يضيفها أو يعدّلها بتبقى "قيد المراجعة"،
--   ومينفعش يعدّل حاجة معتمدة أو حاجة مدخل تاني ضافها.
-- - المراجع: اللي يضيفه بيتعتمد على طول، وبيقدر يعتمد/يرفض/يعدّل أي حاجة.
-- القواعد دي متطبقة جوه قاعدة البيانات نفسها، مش في التطبيق بس.
-- =====================================================================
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
  -- تعديلات من لوحة Supabase نفسها (مفيش مستخدم) بتعدّي زي ما هي
  if v_uid is null then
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
      new.reject_reason := null;
    else
      new.status := 'pending';
      new.reviewed_by := null;
      new.reviewed_at := null;
      new.reject_reason := null;
    end if;
    return new;
  end if;

  -- UPDATE: الحقول دي ثابتة لأي حد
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

  -- مدخل البيانات
  if old.created_by is distinct from v_uid then
    raise exception 'لا يمكنك تعديل بيانات أدخلها مستخدم آخر';
  end if;
  if old.status = 'approved' then
    raise exception 'البيانات دي معتمدة، التعديل عليها من المراجع بس';
  end if;
  -- أي تعديل من المدخل يرجّعها للمراجعة تاني
  new.status := 'pending';
  new.reviewed_by := null;
  new.reviewed_at := null;
  new.reject_reason := null;
  return new;
end;
$$;

create trigger projects_enforce_review
  before insert or update on public.projects
  for each row execute function public.enforce_review();

create trigger units_enforce_review
  before insert or update on public.units
  for each row execute function public.enforce_review();

-- =====================================================================
-- سجل التعديلات: كل إضافة/تعديل/مسح بيتسجل، ومحدش يقدر يعدّل السجل أو يمسحه
-- =====================================================================
create table public.audit_log (
  id         bigint generated always as identity primary key,
  table_name text not null,
  record_id  uuid,
  action     text not null,          -- INSERT / UPDATE / DELETE
  old_data   jsonb,
  new_data   jsonb,
  changed_by uuid,
  changed_at timestamptz not null default now()
);
create index audit_log_record_idx on public.audit_log (table_name, record_id);

create or replace function public.log_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.audit_log (table_name, record_id, action, old_data, new_data, changed_by)
  values (
    tg_table_name,
    case when tg_op = 'DELETE' then old.id else new.id end,
    tg_op,
    case when tg_op = 'INSERT' then null else to_jsonb(old) end,
    case when tg_op = 'DELETE' then null else to_jsonb(new) end,
    auth.uid()
  );
  return null;
end;
$$;

create trigger projects_audit
  after insert or update or delete on public.projects
  for each row execute function public.log_change();

create trigger units_audit
  after insert or update or delete on public.units
  for each row execute function public.log_change();

-- =====================================================================
-- الصلاحيات (Row Level Security)
-- =====================================================================
alter table public.profiles  enable row level security;
alter table public.projects  enable row level security;
alter table public.units     enable row level security;
alter table public.audit_log enable row level security;

-- المستخدمين: الكل يشوف الأسماء والأدوار، ومحدش يعدّل من التطبيق
create policy profiles_select on public.profiles
  for select to authenticated using (true);

-- المشاريع
create policy projects_select on public.projects
  for select to authenticated using (true);
create policy projects_insert on public.projects
  for insert to authenticated with check (true);        -- الـ trigger بيظبط الحالة والمالك
create policy projects_update on public.projects
  for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved'))
  with check (true);
create policy projects_delete on public.projects
  for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

-- الوحدات
create policy units_select on public.units
  for select to authenticated using (true);
create policy units_insert on public.units
  for insert to authenticated with check (true);
create policy units_update on public.units
  for update to authenticated
  using (public.is_reviewer() or (created_by = auth.uid() and status <> 'approved'))
  with check (true);
create policy units_delete on public.units
  for delete to authenticated
  using (status <> 'approved' and (public.is_reviewer() or created_by = auth.uid()));

-- سجل التعديلات: المراجع يقرا بس، ومفيش أي policy للكتابة
create policy audit_select on public.audit_log
  for select to authenticated using (public.is_reviewer());

-- =====================================================================
-- صلاحيات الوصول للجداول (الـ RLS فوق بيحدد الصفوف)
-- =====================================================================
grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.audit_log to authenticated;
grant select, insert, update, delete on public.projects, public.units to authenticated;
grant execute on function public.is_reviewer() to authenticated;
-- علشان مهمة "Keep Supabase awake": الطلب بيوصل لقاعدة البيانات، والـ RLS بيرجّع صفر صفوف
grant select on public.projects to anon;
