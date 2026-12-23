-- Radio Meltdown Command Center: Phase 1 database setup
-- Run once in the Supabase SQL editor. Every table has Row Level Security on,
-- and only the CEO account can read or change data.

create table if not exists public.departments (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.employees (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users(id) on delete set null, -- links to a login, if any
  role text not null default 'executive' check (role in ('ceo', 'executive')),
  name text not null,
  title text not null,
  department_id uuid references public.departments(id),
  created_at timestamptz not null default now()
);

create table if not exists public.assignments (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid references public.employees(id),
  department_id uuid references public.departments(id),
  title text not null,
  instructions text,
  priority text not null default 'Normal' check (priority in ('Low', 'Normal', 'High')),
  status text not null default 'Draft' check (status in ('Draft','Assigned','Accepted','In Progress','Awaiting Information','Blocked','Submitted for Review','Revision Requested','Approved','Completed')),
  start_date date,
  deadline date,
  review_date date,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.assignment_updates (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  note text not null,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.deliverables (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  file_path text,
  description text,
  submitted_at timestamptz not null default now()
);

create table if not exists public.meetings (
  id uuid primary key default gen_random_uuid(),
  scheduled_for timestamptz not null,
  agenda text,
  created_at timestamptz not null default now()
);

create table if not exists public.meeting_notes (
  id uuid primary key default gen_random_uuid(),
  meeting_id uuid not null references public.meetings(id) on delete cascade,
  summary text,
  decisions text,
  action_items text,
  created_at timestamptz not null default now()
);

create table if not exists public.approvals (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  decision text not null check (decision in ('Approved','Revision Requested')),
  comment text,
  decided_by uuid references auth.users(id),
  decided_at timestamptz not null default now()
);

create table if not exists public.learning_modules (
  id uuid primary key default gen_random_uuid(),
  category text not null,
  title text not null,
  body text,
  created_at timestamptz not null default now()
);

create table if not exists public.learning_progress (
  id uuid primary key default gen_random_uuid(),
  module_id uuid not null references public.learning_modules(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  completed_at timestamptz,
  unique (module_id, user_id)
);

create table if not exists public.department_reports (
  id uuid primary key default gen_random_uuid(),
  department_id uuid references public.departments(id),
  period text,
  body text,
  created_at timestamptz not null default now()
);

create table if not exists public.company_goals (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  target numeric,
  actual numeric,
  period text,
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  message text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

-- Helper: true only when the logged-in user is the CEO
create or replace function public.is_ceo()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.employees
    where user_id = auth.uid() and role = 'ceo'
  );
$$;

-- Turn on Row Level Security for every table
alter table public.departments enable row level security;
alter table public.employees enable row level security;
alter table public.assignments enable row level security;
alter table public.assignment_updates enable row level security;
alter table public.deliverables enable row level security;
alter table public.meetings enable row level security;
alter table public.meeting_notes enable row level security;
alter table public.approvals enable row level security;
alter table public.learning_modules enable row level security;
alter table public.learning_progress enable row level security;
alter table public.department_reports enable row level security;
alter table public.company_goals enable row level security;
alter table public.notifications enable row level security;

-- Employees: a user can read their own row (needed for the sign-in role check); the CEO can read and change all rows
create policy "own row or ceo can read employees" on public.employees
  for select using (user_id = auth.uid() or public.is_ceo());
create policy "ceo manages employees" on public.employees
  for all using (public.is_ceo()) with check (public.is_ceo());

-- Every other table: CEO only
do $$
declare t text;
begin
  foreach t in array array[
    'departments','assignments','assignment_updates','deliverables','meetings',
    'meeting_notes','approvals','learning_modules','learning_progress',
    'department_reports','company_goals','notifications'
  ] loop
    execute format('create policy "ceo manages %1$s" on public.%1$I for all using (public.is_ceo()) with check (public.is_ceo());', t);
  end loop;
end $$;

-- After creating the CEO login in Auth, add the CEO row once (replace the user id):
-- insert into public.employees (user_id, role, name, title)
-- values ('CEO_AUTH_USER_UUID', 'ceo', 'Saneca Mack', 'Founder and CEO');
