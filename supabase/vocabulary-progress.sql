-- TinyTest vocabulary progress: one saved record per learner and vocabulary word.
-- Run this AFTER schema.sql in the Supabase SQL Editor.

create table if not exists public.vocabulary_progress (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  word_id text not null,
  topic text not null,
  english text not null,
  vietnamese_meaning text not null,
  submitted_answer text not null,
  is_correct boolean not null default false,
  answered_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint vocabulary_progress_student_word_uq unique (student_id, word_id),
  constraint vocabulary_progress_word_id_length check (char_length(word_id) between 1 and 100),
  constraint vocabulary_progress_answer_length check (char_length(submitted_answer) between 1 and 500)
);

create index if not exists vocabulary_progress_student_topic_idx
  on public.vocabulary_progress (student_id, topic);

alter table public.vocabulary_progress enable row level security;

drop policy if exists "students read own vocabulary progress" on public.vocabulary_progress;
create policy "students read own vocabulary progress"
  on public.vocabulary_progress for select to authenticated
  using (student_id = auth.uid());

drop policy if exists "approved students save own vocabulary progress" on public.vocabulary_progress;
create policy "approved students save own vocabulary progress"
  on public.vocabulary_progress for insert to authenticated
  with check (
    student_id = auth.uid()
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid()
        and p.role = 'student'
        and p.status = 'approved'
    )
  );

-- No UPDATE or DELETE policy: a word can only be recorded once per learner.
