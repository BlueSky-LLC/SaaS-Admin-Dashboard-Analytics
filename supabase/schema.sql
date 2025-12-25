-- Enable necessary extensions
create extension if not exists "uuid-ossp";

-- Create Enum for User Roles
create type user_role as enum ('admin', 'manager', 'technician', 'customer');

-- Create Profiles Table (extends auth.users)
create table public.profiles (
  id uuid references auth.users on delete cascade not null primary key,
  email text,
  full_name text,
  avatar_url text,
  role user_role default 'customer'::user_role,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null,
  updated_at timestamp with time zone default timezone('utc'::text, now()) not null
);

-- Enable RLS on Profiles
alter table public.profiles enable row level security;

-- Profiles Policies
create policy "Public profiles are viewable by everyone"
  on profiles for select
  using ( true );

create policy "Users can insert their own profile"
  on profiles for insert
  with check ( auth.uid() = id );

create policy "Users can update own profile"
  on profiles for update
  using ( auth.uid() = id );

-- Create trigger to auto-create profile on signup
create function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, email, full_name, role)
  values (new.id, new.email, new.raw_user_meta_data->>'full_name', 'customer');
  return new;
end;
$$ language plpgsql security definer;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Create Customers Table
create table public.customers (
  id uuid default uuid_generate_v4() primary key,
  name text not null,
  email text,
  phone text,
  address text,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

-- Enable RLS on Customers
alter table public.customers enable row level security;

-- Customers Policies
create policy "Admins and Managers can view all customers"
  on customers for select
  using ( exists (select 1 from public.profiles where id = auth.uid() and role in ('admin', 'manager')) );

create policy "Admins and Managers can insert customers"
  on customers for insert
  with check ( exists (select 1 from public.profiles where id = auth.uid() and role in ('admin', 'manager')) );

create policy "Admins and Managers can update customers"
  on customers for update
  using ( exists (select 1 from public.profiles where id = auth.uid() and role in ('admin', 'manager')) );

-- Create Jobs Table
create type job_status as enum ('pending', 'scheduled', 'in_progress', 'completed', 'cancelled');

create table public.jobs (
  id uuid default uuid_generate_v4() primary key,
  customer_id uuid references public.customers(id) on delete cascade not null,
  title text not null,
  description text,
  status job_status default 'pending'::job_status,
  scheduled_date timestamp with time zone,
  price numeric(10, 2),
  assigned_to uuid references public.profiles(id),
  created_at timestamp with time zone default timezone('utc'::text, now()) not null,
  updated_at timestamp with time zone default timezone('utc'::text, now()) not null
);

-- Enable RLS on Jobs
alter table public.jobs enable row level security;

-- Jobs Policies
create policy "Admins and Managers can view all jobs"
  on jobs for select
  using ( exists (select 1 from public.profiles where id = auth.uid() and role in ('admin', 'manager')) );

create policy "Technicians can view assigned jobs"
  on jobs for select
  using ( assigned_to = auth.uid() );

-- Create Invoices Table
create table public.invoices (
  id uuid default uuid_generate_v4() primary key,
  job_id uuid references public.jobs(id) on delete set null,
  amount numeric(10, 2) not null,
  status text check (status in ('paid', 'unpaid', 'overdue')) default 'unpaid',
  due_date timestamp with time zone,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

-- Enable RLS on Invoices
alter table public.invoices enable row level security;

create policy "Admins and Managers can view invoices"
  on invoices for select
  using ( exists (select 1 from public.profiles where id = auth.uid() and role in ('admin', 'manager')) );

-- Insert some dummy data for development
insert into public.customers (name, email, phone, address)
values
  ('Acme Corp', 'contact@acme.com', '555-0101', '123 Business Rd'),
  ('Globex', 'info@globex.com', '555-0102', '456 Global Ave');

