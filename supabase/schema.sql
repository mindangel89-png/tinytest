-- TinyTest: Supabase schema
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  email text not null,
  display_name text not null default '',
  role text not null default 'student' check (role in ('student','teacher','admin')),
  status text not null default 'pending' check (status in ('pending','approved','rejected','suspended')),
  created_at timestamptz not null default now()
);
create unique index if not exists profiles_username_lower_uq on public.profiles (lower(username));

create table if not exists public.classes (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  join_code text not null unique,
  teacher_id uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);
create table if not exists public.class_members (
  class_id uuid not null references public.classes(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (class_id, student_id)
);
create table if not exists public.tests (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  class_id uuid references public.classes(id) on delete cascade,
  max_attempts integer not null default 1 check (max_attempts >= 1),
  is_published boolean not null default false,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);
create table if not exists public.attempts (
  id uuid primary key default gen_random_uuid(),
  test_id uuid not null references public.tests(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  attempt_no integer not null,
  status text not null default 'in_progress' check (status in ('in_progress','submitted','expired')),
  score numeric(6,2),
  started_at timestamptz not null default now(),
  submitted_at timestamptz,
  unique(test_id, student_id, attempt_no)
);
create table if not exists public.answers (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.attempts(id) on delete cascade,
  question_key text not null,
  answer jsonb not null,
  created_at timestamptz not null default now(),
  unique(attempt_id, question_key)
);
create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles(id),
  target_id uuid references public.profiles(id),
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id, username, email, display_name, role, status)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'username',''),
    new.email,
    coalesce(new.raw_user_meta_data->>'display_name',''),
    'student',
    'pending'
  );
  return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.is_teacher_or_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.status = 'approved' and p.role in ('teacher','admin')
  );
$$;

alter table public.profiles enable row level security;
alter table public.classes enable row level security;
alter table public.class_members enable row level security;
alter table public.tests enable row level security;
alter table public.attempts enable row level security;
alter table public.answers enable row level security;
alter table public.audit_logs enable row level security;

-- A student may read their own profile. Teachers/admins can read profiles for approval.
create policy "profile self read" on public.profiles for select to authenticated using (id = auth.uid() or public.is_teacher_or_admin());
create policy "teacher update student status" on public.profiles for update to authenticated
using (public.is_teacher_or_admin() and role = 'student')
with check (role = 'student');
-- No client insert: the auth trigger creates student profiles. Role changes must be done by trusted admin tooling.

create policy "class teacher manage" on public.classes for all to authenticated
using (teacher_id = auth.uid() or public.is_teacher_or_admin())
with check (teacher_id = auth.uid() or public.is_teacher_or_admin());
create policy "class members read own or teacher" on public.class_members for select to authenticated
using (student_id = auth.uid() or exists(select 1 from public.classes c where c.id = class_id and c.teacher_id = auth.uid()) or public.is_teacher_or_admin());
create policy "student join class" on public.class_members for insert to authenticated
with check (student_id = auth.uid() and exists(select 1 from public.profiles p where p.id = auth.uid() and p.status = 'approved' and p.role = 'student'));
create policy "tests read published in class" on public.tests for select to authenticated
using ((exists(select 1 from public.profiles p where p.id = auth.uid() and p.status = 'approved') and is_published and (class_id is null or exists(select 1 from public.class_members m where m.class_id = tests.class_id and m.student_id = auth.uid()))) or created_by = auth.uid() or public.is_teacher_or_admin());
create policy "teacher manage tests" on public.tests for all to authenticated
using (created_by = auth.uid() or public.is_teacher_or_admin())
with check (created_by = auth.uid() or public.is_teacher_or_admin());
create policy "attempts read own or teacher" on public.attempts for select to authenticated
using (student_id = auth.uid() or public.is_teacher_or_admin() or exists(select 1 from public.tests t join public.classes c on c.id=t.class_id where t.id=test_id and c.teacher_id=auth.uid()));
-- Attempts/answers are written only by trusted Edge Functions using the service role.
create policy "answers read own or teacher" on public.answers for select to authenticated
using (exists(select 1 from public.attempts a where a.id=attempt_id and (a.student_id=auth.uid() or public.is_teacher_or_admin())));
create policy "audit read admin" on public.audit_logs for select to authenticated using (public.is_teacher_or_admin());
