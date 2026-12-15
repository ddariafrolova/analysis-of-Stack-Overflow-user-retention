-- Раздел 1. Пользователи, контент и голоса

-- 01.01 | Популярные вопросы: >300 очков или >=100 добавлений в закладки.
SELECT COUNT(*) AS popular_questions
FROM stackoverflow.posts AS p
JOIN stackoverflow.post_types AS pt
    ON pt.id = p.post_type_id
WHERE pt.type = 'Question'
  AND (p.score > 300 OR p.favorites_count >= 100);

-- 01.02 | Среднее число вопросов в календарный день, 01–18.11.2008.
-- Учитываем все 18 дней, в том числе дни без вопросов.
-- SUM/18 эквивалентно среднему по календарю с заполненными нулями.
SELECT ROUND(COUNT(*)::numeric / 18) AS avg_daily_questions
FROM stackoverflow.posts AS p
JOIN stackoverflow.post_types AS pt
    ON pt.id = p.post_type_id
WHERE pt.type = 'Question'
  AND p.creation_date >= DATE '2008-11-01'
  AND p.creation_date <  DATE '2008-11-19';

-- 01.03 | Число пользователей, получивших значок в день регистрации.
SELECT COUNT(DISTINCT u.id) AS users_with_first_day_badge
FROM stackoverflow.users AS u
JOIN stackoverflow.badges AS b
    ON b.user_id = u.id
WHERE b.creation_date::date = u.creation_date::date;

-- 01.04 | Уникальные посты Joel Coehoorn, за которые голосовали.
-- EXISTS не размножает пост, даже если у него несколько голосов.
SELECT COUNT(*) AS posts_with_votes
FROM stackoverflow.posts AS p
JOIN stackoverflow.users AS u
    ON u.id = p.user_id
WHERE u.display_name = 'Joel Coehoorn'
  AND EXISTS (
      SELECT 1
      FROM stackoverflow.votes AS v
      WHERE v.post_id = p.id
  );

-- 01.05 | Обратная нумерация типов голосов при выводе по id.
SELECT
    vt.*,
    ROW_NUMBER() OVER (ORDER BY vt.id DESC) AS rank
FROM stackoverflow.vote_types AS vt
ORDER BY vt.id;

-- 01.06 | Топ-10 пользователей по числу голосов Close.
SELECT
    v.user_id,
    COUNT(*) AS close_votes
FROM stackoverflow.votes AS v
JOIN stackoverflow.vote_types AS vt
    ON vt.id = v.vote_type_id
WHERE vt.name = 'Close'
  AND v.user_id IS NOT NULL
GROUP BY v.user_id
ORDER BY close_votes DESC, v.user_id DESC
LIMIT 10;

-- 01.07 | Топ-10 пользователей по числу значков, 15.11–15.12.2008.
-- Одинаковое число значков дает одинаковое место без пропусков.
WITH badge_counts AS (
    SELECT
        b.user_id,
        COUNT(*) AS badge_count
    FROM stackoverflow.badges AS b
    JOIN stackoverflow.users AS u
        ON u.id = b.user_id
    WHERE b.creation_date >= DATE '2008-11-15'
      AND b.creation_date <  DATE '2008-12-16'
    GROUP BY b.user_id
)
SELECT
    user_id,
    badge_count,
    DENSE_RANK() OVER (ORDER BY badge_count DESC) AS rank
FROM badge_counts
ORDER BY badge_count DESC, user_id
LIMIT 10;

-- 01.08 | Очки каждого подходящего поста и среднее автора.
-- Среднее вычисляется по тому же набору постов, что и результат.
SELECT
    p.title,
    p.user_id,
    p.score,
    ROUND(AVG(p.score) OVER (PARTITION BY p.user_id)) AS avg_user_score
FROM stackoverflow.posts AS p
WHERE p.title IS NOT NULL
  AND p.score <> 0
  AND p.user_id IS NOT NULL
ORDER BY p.user_id, p.id;

-- 01.09 | Заголовки постов авторов, получивших более 1000 значков.
WITH prolific_users AS (
    SELECT b.user_id
    FROM stackoverflow.badges AS b
    GROUP BY b.user_id
    HAVING COUNT(*) > 1000
)
SELECT p.title
FROM stackoverflow.posts AS p
JOIN prolific_users AS u
    ON u.user_id = p.user_id
WHERE p.title IS NOT NULL
ORDER BY p.title, p.id;

-- 01.10 | Сегментация пользователей из Канады по просмотрам профиля.
SELECT
    u.id AS user_id,
    u.views,
    CASE
        WHEN u.views >= 350 THEN 1
        WHEN u.views >= 100 THEN 2
        ELSE 3
    END AS view_group
FROM stackoverflow.users AS u
WHERE u.location ILIKE '%Canada%'
  AND u.views > 0
ORDER BY view_group, u.views DESC, user_id;

-- 01.11 | Все лидеры каждого сегмента, включая равные максимумы.
WITH segments AS (
    SELECT
        u.id AS user_id,
        u.views,
        CASE
            WHEN u.views >= 350 THEN 1
            WHEN u.views >= 100 THEN 2
            ELSE 3
        END AS view_group
    FROM stackoverflow.users AS u
    WHERE u.location ILIKE '%Canada%'
      AND u.views > 0
),
ranked AS (
    SELECT
        user_id,
        view_group,
        views,
        DENSE_RANK() OVER (
            PARTITION BY view_group
            ORDER BY views DESC
        ) AS view_rank
    FROM segments
)
SELECT user_id, view_group, views
FROM ranked
WHERE view_rank = 1
ORDER BY views DESC, user_id;

-- 01.12 | Регистрации по дням ноября 2008 и накопительный итог за месяц.
-- Календарь сохраняет дни без новых пользователей.
WITH calendar AS (
    SELECT day::date AS day
    FROM GENERATE_SERIES(
        TIMESTAMP '2008-11-01',
        TIMESTAMP '2008-11-30',
        INTERVAL '1 day'
    ) AS days(day)
),
daily AS (
    SELECT
        u.creation_date::date AS day,
        COUNT(*) AS new_users
    FROM stackoverflow.users AS u
    WHERE u.creation_date >= DATE '2008-11-01'
      AND u.creation_date <  DATE '2008-12-01'
    GROUP BY u.creation_date::date
)
SELECT
    EXTRACT(DAY FROM c.day)::integer AS day_of_month,
    COALESCE(d.new_users, 0) AS new_users,
    SUM(COALESCE(d.new_users, 0)) OVER (
        ORDER BY c.day
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_users
FROM calendar AS c
LEFT JOIN daily AS d
    ON d.day = c.day
ORDER BY c.day;

-- 01.13 | Время от регистрации до первого опубликованного поста.
SELECT
    u.id AS user_id,
    MIN(p.creation_date) - u.creation_date AS time_to_first_post
FROM stackoverflow.users AS u
JOIN stackoverflow.posts AS p
    ON p.user_id = u.id
GROUP BY u.id, u.creation_date
ORDER BY u.id;

-- Раздел 2. Активность, когорты и временные ряды

-- 02.01 | Суммарные просмотры постов по месяцу публикации, 2008.
-- Это просмотры постов, опубликованных в месяце, а не просмотры,
-- совершенные именно в этом месяце: в схеме нет событий просмотров.
SELECT
    DATE_TRUNC('month', p.creation_date)::date AS month,
    SUM(p.views_count) AS total_views
FROM stackoverflow.posts AS p
WHERE p.creation_date >= DATE '2008-01-01'
  AND p.creation_date <  DATE '2009-01-01'
GROUP BY DATE_TRUNC('month', p.creation_date)::date
ORDER BY total_views DESC NULLS LAST, month;

-- 02.02 | Имена пользователей, давших >100 ответов в первый месяц.
-- Сначала порог проверяется для каждого user_id, затем группируем
-- прошедших порог пользователей с одинаковым display_name.
-- Период: день регистрации включительно, дата + 1 месяц исключительно.
WITH active_users AS (
    SELECT
        u.id AS user_id,
        u.display_name
    FROM stackoverflow.users AS u
    JOIN stackoverflow.posts AS p
        ON p.user_id = u.id
    JOIN stackoverflow.post_types AS pt
        ON pt.id = p.post_type_id
    WHERE pt.type = 'Answer'
      AND p.creation_date >= u.creation_date::date
      AND p.creation_date <  u.creation_date::date + INTERVAL '1 month'
    GROUP BY u.id, u.display_name
    HAVING COUNT(*) > 100
)
SELECT
    display_name,
    COUNT(DISTINCT user_id) AS user_count
FROM active_users
GROUP BY display_name
ORDER BY display_name;

-- 02.03 | Посты 2008 года от сентябрьской когорты, активной в декабре.
WITH cohort AS (
    SELECT u.id AS user_id
    FROM stackoverflow.users AS u
    WHERE u.creation_date >= DATE '2008-09-01'
      AND u.creation_date <  DATE '2008-10-01'
      AND EXISTS (
          SELECT 1
          FROM stackoverflow.posts AS p
          WHERE p.user_id = u.id
            AND p.creation_date >= DATE '2008-12-01'
            AND p.creation_date <  DATE '2009-01-01'
      )
)
SELECT
    DATE_TRUNC('month', p.creation_date)::date AS month,
    COUNT(*) AS post_count
FROM stackoverflow.posts AS p
JOIN cohort AS c
    ON c.user_id = p.user_id
WHERE p.creation_date >= DATE '2008-01-01'
  AND p.creation_date <  DATE '2009-01-01'
GROUP BY DATE_TRUNC('month', p.creation_date)::date
ORDER BY month DESC;

-- 02.04 | Накопительные просмотры постов каждого автора.
-- id разрешает совпадения времени создания; ROWS - пост за постом.
SELECT
    p.user_id,
    p.creation_date,
    p.views_count,
    SUM(p.views_count) OVER (
        PARTITION BY p.user_id
        ORDER BY p.creation_date, p.id
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_views
FROM stackoverflow.posts AS p
WHERE p.user_id IS NOT NULL
ORDER BY p.user_id, p.creation_date, p.id;

-- 02.05 | Среднее число дней публикации среди активных пользователей,
-- 01–07.12.2008. Пользователи без публикаций в период не входят.
WITH user_activity AS (
    SELECT
        p.user_id,
        COUNT(DISTINCT p.creation_date::date) AS active_days
    FROM stackoverflow.posts AS p
    WHERE p.creation_date >= DATE '2008-12-01'
      AND p.creation_date <  DATE '2008-12-08'
      AND p.user_id IS NOT NULL
    GROUP BY p.user_id
)
SELECT ROUND(AVG(active_days)) AS avg_active_days
FROM user_activity;

-- 02.06 | Изменение количества постов месяц к месяцу, сентябрь–декабрь.
-- Если предыдущий месяц пуст или сравнивать не с чем, процент NULL.
WITH calendar AS (
    SELECT month::date AS month
    FROM GENERATE_SERIES(
        TIMESTAMP '2008-09-01',
        TIMESTAMP '2008-12-01',
        INTERVAL '1 month'
    ) AS months(month)
),
monthly AS (
    SELECT
        DATE_TRUNC('month', p.creation_date)::date AS month,
        COUNT(*) AS post_count
    FROM stackoverflow.posts AS p
    WHERE p.creation_date >= DATE '2008-09-01'
      AND p.creation_date <  DATE '2009-01-01'
    GROUP BY DATE_TRUNC('month', p.creation_date)::date
),
filled AS (
    SELECT
        c.month,
        COALESCE(m.post_count, 0) AS post_count
    FROM calendar AS c
    LEFT JOIN monthly AS m
        ON m.month = c.month
),
with_previous AS (
    SELECT
        month,
        post_count,
        LAG(post_count) OVER (ORDER BY month) AS previous_count
    FROM filled
)
SELECT
    EXTRACT(MONTH FROM month)::integer AS month_number,
    post_count,
    ROUND(
        100.0 * (post_count - previous_count)
        / NULLIF(previous_count, 0),
        2
    ) AS month_over_month_pct
FROM with_previous
ORDER BY month;

-- 02.07 | Последний пост лидера по числу публикаций в каждую ISO-неделю
-- октября 2008. Лидер определяется по всей истории.
-- При равенстве числа постов выбираем наименьший user_id.
WITH top_user AS (
    SELECT p.user_id
    FROM stackoverflow.posts AS p
    WHERE p.user_id IS NOT NULL
    GROUP BY p.user_id
    ORDER BY COUNT(*) DESC, p.user_id
    LIMIT 1
)
SELECT
    EXTRACT(WEEK FROM p.creation_date)::integer AS iso_week,
    MAX(p.creation_date) AS last_post_at
FROM stackoverflow.posts AS p
JOIN top_user AS u
    ON u.user_id = p.user_id
WHERE p.creation_date >= DATE '2008-10-01'
  AND p.creation_date <  DATE '2008-11-01'
GROUP BY EXTRACT(WEEK FROM p.creation_date)::integer
ORDER BY iso_week;
