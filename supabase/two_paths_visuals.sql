-- عکس‌های «آینه‌ی تصمیم». این فایل را یک بار در Supabase → SQL Editor اجرا کن.
-- باکت خصوصی است: هر کاربر (فقط حسابِ غیرمهمان) فقط فایل‌ها و سطرهای خودش را می‌بیند.

create table if not exists public.two_paths_visuals (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  goal_key text not null check (char_length(goal_key) <= 40),  -- درهم‌شده‌ی هدف
  dim_key text not null check (char_length(dim_key) <= 40),    -- درهم‌شده‌ی بُعد
  stay_url text check (char_length(stay_url) <= 300),          -- مسیرِ فایل در باکت یا scene:<id>
  act_url text check (char_length(act_url) <= 300),
  updated_at timestamptz not null default now(),
  primary key (user_id, goal_key, dim_key)
);
alter table public.two_paths_visuals enable row level security;
revoke all on public.two_paths_visuals from anon;
grant select, insert, update, delete on public.two_paths_visuals to authenticated;

drop policy if exists two_paths_visuals_own on public.two_paths_visuals;
create policy two_paths_visuals_own on public.two_paths_visuals
  for all to authenticated
  using (user_id = auth.uid()
         and not coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false))
  with check (user_id = auth.uid()
         and not coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('two_paths_visuals', 'two_paths_visuals', false, 3145728,
        array['image/webp', 'image/jpeg', 'image/png'])
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists two_paths_visuals_files on storage.objects;
create policy two_paths_visuals_files on storage.objects
  for all to authenticated
  using (bucket_id = 'two_paths_visuals'
         and (storage.foldername(name))[1] = auth.uid()::text
         and not coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false))
  with check (bucket_id = 'two_paths_visuals'
         and (storage.foldername(name))[1] = auth.uid()::text
         and not coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false));
