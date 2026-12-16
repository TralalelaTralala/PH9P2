# 🎓 Student Grade Tracker (Flutter + SQLite)

**Практична робота 9.2: Робота з SQLite та Hive у Flutter. Варіант 5: Student Grade Tracker з SQLite**

**Назва додатку:** Student Grade Tracker  
**Варіант:** 5 - Student Grade Tracker з SQLite

## Опис

Трекер оцінок студента: семестри, курси, завдання з вагами та відвідуваність зберігаються в
реляційній базі SQLite (`sqflite`). Додаток рахує зважену поточну оцінку кожного курсу, GPA за
шкалою 4.0 для семестру і загальний, показує, скільки балів треба набрати на решті завдань для
цільової оцінки (what-if), веде облік відвідуваності у відсотках і будує графіки статистики.

Схема БД використовує зовнішні ключі з `ON DELETE CASCADE`, складні запити з `JOIN` та агрегатами
(`SUM`, `COUNT`, `AVG`), фільтрацію за датою для поточного семестру і транзакції.

## Скріншоти

| Головна | Семестр | Курс | Відвідуваність |
|---------|---------|------|----------------|
| ![](screenshots/1_home.png) | ![](screenshots/2_semester.png) | ![](screenshots/3_course.png) | ![](screenshots/4_attendance.png) |

| Калькулятор | Нове завдання | Статистика | Пошук |
|-------------|---------------|------------|-------|
| ![](screenshots/5_calculator.png) | ![](screenshots/6_assignment_form.png) | ![](screenshots/7_statistics.png) | ![](screenshots/8_search.png) |

## Формула розрахунку оцінок і GPA

**1. Поточна оцінка курсу (weighted average)**

```
weighted_earned = SUM(earned_score / max_score * weight)   -- по оцінених завданнях
graded_weight   = SUM(weight)                              -- по оцінених завданнях

current_grade % = weighted_earned / graded_weight * 100
```

`weight` - частка завдання в підсумковій оцінці (%). Сума ваг усіх завдань курсу не може
перевищувати 100 % (перевіряється в транзакції перед збереженням).

Приклад: ДЗ 45/50 з вагою 40 % і іспит ще не оцінений (вага 60 %):
`weighted_earned = 45/50 * 40 = 36`, `graded_weight = 40`, поточна оцінка `= 36 / 40 * 100 = 90 %`.

**2. Переведення у шкалу 4.0**

| % | Літера | Бали |
|---|--------|------|
| 93-100 | A | 4.0 |
| 90-92.9 | A- | 3.7 |
| 87-89.9 | B+ | 3.3 |
| 83-86.9 | B | 3.0 |
| 80-82.9 | B- | 2.7 |
| 77-79.9 | C+ | 2.3 |
| 73-76.9 | C | 2.0 |
| 70-72.9 | C- | 1.7 |
| 67-69.9 | D+ | 1.3 |
| 60-66.9 | D | 1.0 |
| < 60 | F | 0.0 |

**3. GPA (семестру або загальний)**

```
GPA = SUM(grade_points(course) * credits(course)) / SUM(credits(course))
```

Враховуються лише курси, які мають хоча б одне оцінене завдання. Загальний GPA рахується по
всіх курсах усіх семестрів.

Приклад: A (4.0) за курс на 5 кредитів і B (3.0) за курс на 3 кредити:
`(4.0*5 + 3.0*3) / (5+3) = 29 / 8 = 3.63`.

**4. What-if: скільки треба на решті завдань**

```
total_weight     = SUM(weight)  -- по всіх завданнях
remaining_weight = total_weight - graded_weight

needed % = (target / 100 * total_weight - weighted_earned) / remaining_weight * 100
```

Якщо `needed > 100 %` - ціль недосяжна, якщо `needed <= 0` - ціль уже гарантована.

**5. Відвідуваність**

```
attendance % = (present + late) / total * 100
```

## Функції

- [x] Схема БД: `semesters`, `courses`, `assignments`, `attendance` з `FOREIGN KEY ... ON DELETE CASCADE`
- [x] `DatabaseService` як Singleton, ініціалізація БД при старті (`main`)
- [x] CRUD для семестрів, курсів, завдань, відміток відвідуваності
- [x] Зважена оцінка курсу через SQL `SUM(earned/max * weight)`
- [x] GPA за шкалою 4.0: семестровий і загальний
- [x] What-if калькулятор: слайдери гіпотетичних балів, прогноз, потрібний % для цілі та для A/B/C
- [x] Відвідуваність: відмітка за сьогодні або іншу дату, відсоток, лічильники
- [x] Статистика: графік GPA по семестрах, розподіл оцінок A-F, середній бал за типом завдань, агрегати COUNT/SUM/AVG
- [x] Поточний семестр: прапорець `is_current` або фільтр `? BETWEEN start_date AND end_date`
- [x] Найближчі дедлайни поточного семестру (фільтр за датою + `JOIN`)
- [x] Транзакції: зміна поточного семестру, перевірка суми ваг, відвідуваність, демо-дані
- [x] Обробка помилок: `DbException`, повідомлення у SnackBar, валідація форм, `CHECK` обмеження в таблицях
- [x] Пошук курсів за назвою, кодом, викладачем (`LIKE`)
- [x] Тести: 10 тестів (розрахунки + БД з каскадом, транзакціями, пошуком)

## Запуск

Потрібен Flutter SDK 3.x.

```powershell
git clone https://github.com/TralalelaTralala/PH9P2.git
cd PH9P2
flutter pub get
flutter run
```

На першому екрані натисніть **«Завантажити демо-дані»**, щоб отримати 3 семестри з курсами.

- Android / iOS: працює стандартний `sqflite`.
- Web (`flutter run -d chrome`): SQLite у WebAssembly через `sqflite_common_ffi_web`
  (файли `web/sqlite3.wasm` і `web/sqflite_sw.js` уже в репозиторії).
- Тести: `flutter test` (використовують `sqflite_common_ffi` з базою в памʼяті).

## Технічні деталі

**Пакети**

| Пакет | Призначення |
|-------|-------------|
| `sqflite` | SQLite для Android / iOS |
| `path` | шлях до файлу БД |
| `sqflite_common_ffi_web` | SQLite для web (wasm) |
| `fl_chart` | графіки статистики |
| `intl`, `flutter_localizations` | формат дат, українська локаль |
| `sqflite_common_ffi` (dev) | SQLite у тестах |

**Архітектура**

```
lib/
├── main.dart                     # init БД, MaterialApp
├── models/models.dart            # Semester, Course, Assignment, Attendance, CourseStats
├── services/
│   ├── database_service.dart     # Singleton: схема, CRUD, JOIN/агрегати, транзакції
│   ├── grade_calculator.dart     # оцінка курсу, GPA, what-if, відвідуваність
│   ├── db_factory_stub.dart      # фабрика БД для мобільних
│   └── db_factory_web.dart       # фабрика БД для web
├── screens/
│   ├── semesters_screen.dart     # список семестрів з GPA, дедлайни
│   ├── semester_screen.dart      # курси семестру
│   ├── course_screen.dart        # деталі курсу: завдання, відвідуваність
│   ├── calculator_screen.dart    # what-if калькулятор
│   ├── statistics_screen.dart    # графіки
│   ├── search_screen.dart        # пошук
│   └── forms.dart                # форми семестру, курсу, завдання
└── widgets/common.dart           # бейдж оцінки, плитки, діалоги, обробка помилок
```

**Ключовий запит** (курси з агрегатами одним запитом):

```sql
SELECT c.*, a.weighted_earned, a.graded_weight, a.total_weight, t.present, t.late, t.absent
FROM courses c
LEFT JOIN (
  SELECT course_id,
    SUM(CASE WHEN earned_score IS NOT NULL THEN earned_score * 1.0 / max_score * weight END) AS weighted_earned,
    SUM(CASE WHEN earned_score IS NOT NULL THEN weight END) AS graded_weight,
    SUM(weight) AS total_weight, COUNT(*) AS cnt, COUNT(earned_score) AS graded
  FROM assignments GROUP BY course_id
) a ON a.course_id = c.id
LEFT JOIN (
  SELECT course_id, COUNT(*) AS total,
    SUM(CASE WHEN status = 'present' THEN 1 ELSE 0 END) AS present, ...
  FROM attendance GROUP BY course_id
) t ON t.course_id = c.id
WHERE c.semester_id = ?
```

## Труднощі та рішення

| Проблема | Рішення |
|----------|---------|
| SQLite за замовчуванням ігнорує FOREIGN KEY | `PRAGMA foreign_keys = ON` в `onConfigure` |
| Для списку курсів потрібні оцінка й відвідуваність кожного курсу | Один запит з `LEFT JOIN` на агреговані підзапити замість N окремих |
| Сума ваг завдань курсу могла перевищити 100 % | Перевірка в транзакції перед insert / update, `DbException` з поясненням |
| Лише один семестр має бути поточним | Скидання прапорця й встановлення нового в одній транзакції |
| `sqflite` не працює у браузері | Умовний імпорт: на web використовується `sqflite_common_ffi_web` (SQLite у wasm) |
| Тестування БД без емулятора | `sqflite_common_ffi` з базою в памʼяті в `flutter test` |
| Оцінка курсу до кінця семестру | Нормування на вагу лише оцінених завдань |

## Посилання

- Відео: https://github.com/TralalelaTralala/PH9P2/blob/main/demo/demo.webm

## 🤖 Декларація використання ШІ

- **Інструмент:** ChatGPT.
- **Мета використання:** ChatGPT створив текст звіту про Student Grade Tracker і підготував пояснення розрахунків та технічних рішень; під час розробки застосунку також надавав окремі консультації.
- **Текстовий запит:** «Допоможи оформити звіт про мій Flutter-застосунок Student Grade Tracker: опиши структуру SQLite, CRUD-операції, розрахунок зважених оцінок і GPA, what-if-калькулятор, відвідуваність, статистику та труднощі розробки».
- **Фрагменти згенерованого контенту:** Текст звіту в цьому README: опис застосунку, формули оцінювання та GPA, перелік функцій, технічні пояснення й розділ «Труднощі та рішення».
- **Власне доопрацювання та перевірка:** Самостійно розробив основну частину застосунку, адаптував матеріали до власного коду, перевірив розрахунки оцінок і GPA, CRUD-операції, пошук, відвідуваність та тести, а потім вніс необхідні виправлення.
