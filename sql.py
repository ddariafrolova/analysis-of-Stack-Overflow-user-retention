import pandas as pd
import matplotlib.pyplot as plt
from sqlalchemy import create_engine
import seaborn as sns

db_config = {
    'user': 'praktikum_student',  # имя пользователя
    'pwd': 'Sdf4$2;d-d30pp',  # пароль
    'host': 'rc1b-wcoijxj3yxfsf3fs.mdb.yandexcloud.net',
    'port': 6432,  # порт подключения
    'db': 'data-analyst-advanced-sql'  # название базы данных
}

connection_string = 'postgresql://{}:{}@{}:{}/{}'.format(
    db_config['user'],
    db_config['pwd'],
    db_config['host'],
    db_config['port'],
    db_config['db']
)

engine = create_engine(connection_string)

# Задание 1
'''Рассчитайте аналог Retention Rate по месяцам для пользователей StackOverflow. 
   Объедините пользователей в когорты по месяцу их первого поста. 
   Возвращение определяйте по наличию поста в текущем месяце.
   Постройте тепловую карту Retention Rate. Какие аномалии или другие необычные явления удалось выявить? Сформулируйте гипотезы о возможных причинах.'''

# Задание 2
'''На сколько процентов менялось количество постов ежемесячно с 1 сентября по 31 декабря 2008 года? Отобразите таблицу со следующими полями:
    номер месяца;
    количество постов за месяц;
    процент, который показывает, насколько изменилось количество постов в текущем месяце по сравнению с предыдущим.
   Если постов стало меньше, значение процента должно быть отрицательным, если больше — положительным. Округлите значение процента до двух знаков после запятой.
   Постройте круговую диаграмму с количеством постов по месяцам.'''

query1 = '''
        WITH user_cohorts AS (
            SELECT user_id,
                   DATE_TRUNC('month', MIN(creation_date)) AS cohort
            FROM stackoverflow.posts
            GROUP BY 1
        ), 
        profile as (
            SELECT user_id,
                   cohort,
                   COUNT(*) OVER (PARTITION BY cohort) AS cohort_users_cnt
            FROM user_cohorts
        ), 
        posts AS (
            SELECT DISTINCT user_id,
                  DATE_TRUNC('month', creation_date) AS post_date
           FROM stackoverflow.posts
        ) 

        select pr.cohort::date,
                po.post_date::date, 
                count(DISTINCT po.user_id) users_cnt,
                pr.cohort_users_cnt, 
                ROUND(COUNT(DISTINCT po.user_id) * 100.0 / pr.cohort_users_cnt, 2) AS retention_rate
         from profile pr join posts po on pr.user_id=po.user_id 
         group by 1, 2, 4
         order by 1, 2
'''
df1 = pd.io.sql.read_sql(query1, con=engine)
print(df1.head(10))
print("========================================================================")


query2 = '''
    SELECT *, 
       ROUND(posts_count * 100.0 / LAG(posts_count) OVER (ORDER BY creation_month) - 100, 2) AS percentage
    FROM (
        SELECT EXTRACT(MONTH FROM creation_date) AS creation_month, 
               COUNT(id) AS posts_count
        FROM stackoverflow.posts 
        WHERE DATE_TRUNC('day', creation_date) BETWEEN '2008-09-01' AND '2008-12-31'
        GROUP BY creation_month
    ) AS source
    ORDER BY creation_month
'''

df2 = pd.io.sql.read_sql(query2, con=engine)
print(df2.head())


data = df1.pivot(index='cohort', columns='post_date', values='retention_rate')
data.index = [str(x)[0:10] for x in data.index]
data.columns = [str(x)[0:10] for x in data.columns]

plt.figure(figsize=(10, 7))  # задаём размер графика
sns.heatmap(data,  # указываем датафрейм с данными
            annot=True,  # включаем подписи
            fmt='',
            cmap='PuRd',  # цветовая палитра
            cbar=True,  # показывать цветовую шкалу
            linewidths=0.5,  # тонкие линии между ячейками
            linecolor='white', # цвет линий
            ) # задаём исходный формат
plt.title('Retention Rate по когортам') # заголовок
plt.xlabel('Месяцы')  # подпись оси х
plt.ylabel('Которты')  # подпись оси у
plt.show()

'''
1) Все когорты, кроме первой (июль 2008), показывают плавное снижение Retention — без резких скачков, что соответствует естественному оттоку пользователей.
2) Первая когорта демонстрирует нестабильные колебания (66% → 33% → 66%), что, вероятно, связано с малым размером выборки или тестовыми данными на этапе запуска платформы.
3) Наиболее заметное падение происходит между первым и вторым месяцем для всех когорт.
4) Наблюдается тренд снижения Retention на втором месяце от когорты к когорте — с 73% (август) до 40% (ноябрь). Это может говорить о снижении качества аудитории с ростом платформы.
'''


colors = [
    '#e37dbe',
    '#CE93D8',
    '#7E57C2',
    '#6504bf'
]
months = {
    9: 'Сентябрь',
    10: 'Октябрь',
    11: 'Ноябрь',
    12: 'Декабрь'
}
df2['month'] = df2['creation_month'].map(months) # создаем столбец с названием месяца
df2.index = df2['month'] # для удобства построения переводим месяцы в индексы
df2['posts_count'].plot(
    kind='pie',               # тип графика — круговая диаграмма
    figsize=(7, 7),           # размер графика (ширина 7, высота 7 дюймов)
    title='Количество постов по месяцам',  # заголовок
    autopct='%1.1f%%',        # формат подписей: 1 знак после запятой + знак %
    wedgeprops={'edgecolor': 'white', 'linewidth': 2},  # белые линии
    colors=colors,           # цвета секторов
)
plt.ylabel('')                # убирает подпись оси Y
plt.show()
