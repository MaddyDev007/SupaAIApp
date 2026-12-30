-- Student-only quiz answer review.
-- Correct answers remain hidden by get_class_quizzes until an owned result exists.

begin;

create or replace function public.get_student_quiz_review(
  p_class_id uuid,
  p_quiz_id uuid,
  p_result_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_result public.results%rowtype;
  v_questions jsonb;
  v_answers jsonb;
  v_review jsonb;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if not private.is_class_member(p_class_id, v_user_id) then
    raise exception 'Class membership required' using errcode = '42501';
  end if;

  select r.* into v_result
  from public.results r
  where r.id = coalesce(
          p_result_id,
          (
            select r2.id
            from public.results r2
            where r2.quiz_id = p_quiz_id
              and r2.class_id = p_class_id
              and r2.student_id = v_user_id
            order by r2.created_at desc, r2.id desc
            limit 1
          )
        )
    and r.quiz_id = p_quiz_id
    and r.class_id = p_class_id
    and r.student_id = v_user_id;

  if not found then
    raise exception 'Quiz attempt not found' using errcode = 'P0002';
  end if;

  select q.questions into v_questions
  from public.quizzes q
  where q.id = p_quiz_id and q.class_id = p_class_id;

  if not found or v_questions is null then
    raise exception 'Quiz not found' using errcode = 'P0002';
  end if;

  if jsonb_typeof(v_questions) = 'string' then
    v_questions := (v_questions #>> '{}')::jsonb;
  end if;
  if jsonb_typeof(v_questions) is distinct from 'array' then
    raise exception 'Quiz question data is invalid' using errcode = '22023';
  end if;

  v_answers := v_result.answers;
  if jsonb_typeof(v_answers) = 'string' then
    v_answers := (v_answers #>> '{}')::jsonb;
  end if;

  select coalesce(
    jsonb_agg(
      question_value || jsonb_build_object(
        'selected', case
          when jsonb_typeof(v_answers) = 'array'
            and (v_answers -> ((ordinal_position - 1)::integer)) is not null
          then (v_answers -> ((ordinal_position - 1)::integer))
          else 'null'::jsonb
        end
      )
      order by ordinal_position
    ),
    '[]'::jsonb
  ) into v_review
  from jsonb_array_elements(v_questions) with ordinality
       as question_rows(question_value, ordinal_position);

  return jsonb_build_object(
    'result_id', v_result.id,
    'quiz_id', v_result.quiz_id,
    'class_id', v_result.class_id,
    'subject', v_result.subject,
    'score', v_result.score,
    'total_questions', v_result.total_questions,
    'created_at', v_result.created_at,
    'questions', v_review
  );
end;
$$;

revoke all on function public.get_student_quiz_review(uuid, uuid, uuid)
  from public, anon;
grant execute on function public.get_student_quiz_review(uuid, uuid, uuid)
  to authenticated;

commit;
