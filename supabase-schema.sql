-- RAVER WORLD minimal Supabase schema starter.
create extension if not exists pgcrypto;
create table if not exists public.profiles(
 id uuid primary key references auth.users(id) on delete cascade,
 username text unique not null,
 display_name text,
 bio text default '',
 avatar_url text,
 role text not null default 'member' check(role in ('member','editor','founder')),
 points integer not null default 0,
 created_at timestamptz default now()
);
create table if not exists public.follows(
 follower_id uuid references public.profiles(id) on delete cascade,
 following_id uuid references public.profiles(id) on delete cascade,
 created_at timestamptz default now(),
 primary key(follower_id,following_id),
 check(follower_id<>following_id)
);
create table if not exists public.friend_requests(
 id uuid primary key default gen_random_uuid(),
 sender_id uuid references public.profiles(id) on delete cascade,
 receiver_id uuid references public.profiles(id) on delete cascade,
 status text not null default 'pending' check(status in('pending','accepted','declined')),
 created_at timestamptz default now(),
 unique(sender_id,receiver_id), check(sender_id<>receiver_id)
);
create table if not exists public.groups(
 id uuid primary key default gen_random_uuid(),name text not null,description text default '',
 owner_id uuid references public.profiles(id),created_at timestamptz default now()
);
create table if not exists public.group_members(
 group_id uuid references public.groups(id) on delete cascade,
 member_id uuid references public.profiles(id) on delete cascade,
 primary key(group_id,member_id)
);
create table if not exists public.channels(
 id uuid primary key default gen_random_uuid(),name text not null,description text default '',
 owner_id uuid references public.profiles(id),created_at timestamptz default now()
);
create table if not exists public.announcements(
 id uuid primary key default gen_random_uuid(),title text not null,body text not null,
 published boolean default false,author_id uuid references public.profiles(id),created_at timestamptz default now()
);
create table if not exists public.products(
 id uuid primary key default gen_random_uuid(),name text not null,description text default '',
 price text,image_url text,is_available boolean default false,created_at timestamptz default now()
);
create table if not exists public.quizzes(
 id uuid primary key default gen_random_uuid(),title text not null,description text default '',
 is_published boolean default false,created_at timestamptz default now()
);
create table if not exists public.quiz_attempts(
 id uuid primary key default gen_random_uuid(),quiz_id uuid references public.quizzes(id),
 member_id uuid references public.profiles(id),score integer default 0,completed_at timestamptz default now()
);
create or replace function public.new_profile() returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.profiles(id,username,display_name)
 values(new.id,coalesce(nullif(new.raw_user_meta_data->>'username',''),'raver_'||substr(new.id::text,1,8)),
 coalesce(new.raw_user_meta_data->>'username','New Raver')) on conflict(id) do nothing;
 return new;
end;$$;
drop trigger if exists after_signup_profile on auth.users;
create trigger after_signup_profile after insert on auth.users for each row execute procedure public.new_profile();
create or replace function public.my_role() returns text language sql stable security definer set search_path=public as $$
 select role from public.profiles where id=auth.uid()
$$;
create or replace function public.is_founder() returns boolean language sql stable security definer set search_path=public as $$
 select coalesce(public.my_role()='founder',false)
$$;
create or replace function public.is_editor_or_founder() returns boolean language sql stable security definer set search_path=public as $$
 select coalesce(public.my_role() in('editor','founder'),false)
$$;
alter table public.profiles enable row level security;
alter table public.follows enable row level security;
alter table public.friend_requests enable row level security;
alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.channels enable row level security;
alter table public.announcements enable row level security;
alter table public.products enable row level security;
alter table public.quizzes enable row level security;
alter table public.quiz_attempts enable row level security;
create policy "profiles read" on public.profiles for select to authenticated using(true);
create policy "profile insert self" on public.profiles for insert to authenticated with check(id=auth.uid() and role='member');
create policy "profile update self or founder" on public.profiles for update to authenticated using(id=auth.uid() or public.is_founder()) with check(id=auth.uid() or public.is_founder());
create policy "follow read" on public.follows for select to authenticated using(true);
create policy "follow self" on public.follows for all to authenticated using(follower_id=auth.uid()) with check(follower_id=auth.uid());
create policy "friend involved read" on public.friend_requests for select to authenticated using(sender_id=auth.uid() or receiver_id=auth.uid() or public.is_founder());
create policy "friend send" on public.friend_requests for insert to authenticated with check(sender_id=auth.uid());
create policy "friend receiver update" on public.friend_requests for update to authenticated using(receiver_id=auth.uid() or public.is_founder()) with check(receiver_id=auth.uid() or public.is_founder());
create policy "groups read" on public.groups for select to authenticated using(true);
create policy "groups create" on public.groups for insert to authenticated with check(owner_id=auth.uid());
create policy "groups owner update" on public.groups for update to authenticated using(owner_id=auth.uid() or public.is_founder()) with check(owner_id=auth.uid() or public.is_founder());
create policy "group members read" on public.group_members for select to authenticated using(true);
create policy "group join self" on public.group_members for insert to authenticated with check(member_id=auth.uid());
create policy "channels read" on public.channels for select to authenticated using(true);
create policy "channels create" on public.channels for insert to authenticated with check(owner_id=auth.uid());
create policy "announcements read published" on public.announcements for select to anon,authenticated using(published=true or public.is_editor_or_founder());
create policy "announcements editor manage" on public.announcements for all to authenticated using(public.is_editor_or_founder()) with check(public.is_editor_or_founder());
create policy "products read available" on public.products for select to anon,authenticated using(is_available=true or public.is_founder());
create policy "products founder manage" on public.products for all to authenticated using(public.is_founder()) with check(public.is_founder());
create policy "quizzes read published" on public.quizzes for select to anon,authenticated using(is_published=true or public.is_editor_or_founder());
create policy "quizzes editor manage" on public.quizzes for all to authenticated using(public.is_editor_or_founder()) with check(public.is_editor_or_founder());
create policy "attempts own read" on public.quiz_attempts for select to authenticated using(member_id=auth.uid() or public.is_founder());
create policy "attempts own insert" on public.quiz_attempts for insert to authenticated with check(member_id=auth.uid());
-- IMPORTANT: Create your own account first, then run this once in SQL Editor,
-- replacing the email with the exact founder signup email:
-- update public.profiles p set role='founder' from auth.users u
-- where p.id=u.id and u.email='YOUR_FOUNDER_EMAIL';
-- Assign editor role only through a trusted, private founder-controlled process.
