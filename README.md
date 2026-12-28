# Bible Quick

## Скачать / Download

| Платформа / Platform | Файл / File |
|---|---|
| **Android** (любой телефон / any phone) | [⬇ bible_quick-universal.apk](https://github.com/mikethefirst0/bible_quick/releases/latest/download/bible_quick-universal.apk) |
| Android, только новые телефоны (arm64) / modern phones only, smaller | [⬇ bible_quick-arm64-v8a.apk](https://github.com/mikethefirst0/bible_quick/releases/latest/download/bible_quick-arm64-v8a.apk) |
| **Windows** — установщик / installer | [⬇ bib_go-Setup.exe](https://github.com/mikethefirst0/bible_quick/releases/latest/download/bib_go-Setup.exe) |
| Windows — без установки / portable | [⬇ bib_go-portable-x64.zip](https://github.com/mikethefirst0/bible_quick/releases/latest/download/bib_go-portable-x64.zip) |
| Веб-версия / Web | [⬇ bib_go-web.zip](https://github.com/mikethefirst0/bible_quick/releases/latest/download/bib_go-web.zip) |

Ссылки всегда ведут на последнюю версию. Все версии: [страница релизов](https://github.com/mikethefirst0/bible_quick/releases/latest).
Links always point to the latest version. All versions: [releases page](https://github.com/mikethefirst0/bible_quick/releases/latest).

**Как установить на Android:** скачайте APK на телефон, откройте файл и разрешите установку из этого источника. Если не знаете, какой файл выбрать, берите первый.
**Android install:** download the APK on your phone, open it and allow installs from this source. If unsure, pick the first file.

Android-приложение для мгновенного перехода к любому стиху Библии. Вводите код книги, главу и стих со своей клавиатуры, и через пару касаний открывается нужное место. Всё работает офлайн.

<p>
  <img src="docs/screenshots/01_home.png" width="200" alt="Главный экран">
  <img src="docs/screenshots/02_reader.png" width="200" alt="Чтение главы">
  <img src="docs/screenshots/03_verse_menu.png" width="200" alt="Меню стиха">
</p>
<p>
  <img src="docs/screenshots/04_translation_picker.png" width="200" alt="Выбор перевода">
  <img src="docs/screenshots/05_settings.png" width="200" alt="Настройки">
  <img src="docs/screenshots/06_search.png" width="200" alt="Полнотекстовый поиск">
</p>

## Возможности

### Быстрый ввод
- Своя клавиатура: двухбуквенные коды книг (`ИН`, `ПС`, `1КОР`), затем глава и стих. Недоступные буквы гаснут, поэтому опечатку сделать нельзя.
- Схема ввода сокращений и цветной справочник всех 66 кодов, сгруппированных по разделам.
- Кнопка «Последнее» возвращает к последнему открытому месту.
- Поддержка аппаратной клавиатуры.
- Опционально: ввод по номерам книг (1–66). Включается в конце настроек, в разделе «Для опытных».

### Чтение
- Глава открывается сразу на нужном стихе с подсветкой. Соседние главы загружаются заранее.
- Сворачивающийся заголовок, индикатор прогресса и тёплый фильтр для вечернего чтения.
- Настраиваются размер шрифта, межстрочный интервал, ширина колонки и шрифт (Roboto или с засечками).

### Действия со стихом
Долгое нажатие на стих открывает меню:
- копировать один или несколько стихов;
- **Другие переводы**: этот же стих во всех импортированных переводах;
- **Перекрёстные ссылки** по данным OpenBible.info;
- заметка и выделение цветом;
- закладка и ярлык стиха на рабочем столе.

### Поиск
- Полнотекстовый поиск через SQLite FTS с учётом словоформ («любовь», «любви», «любовью»).
- Режимы: авто, текст или ссылка. Совпадения подсвечиваются.

### Переводы
- **Синодальный перевод** встроен и доступен сразу после установки.
- **Восточный перевод** и **Современный русский перевод** импортируются из EPUB-файла пользователя.
- Каждый импорт проверяется строго: 66 книг, число глав по эталону. Пропущенные стихи попадают в отчёт и никогда не досочиняются.
- Нумерация стихов разных переводов сопоставляется автоматически, например Пс 82:19 в синодальной системе и Пс 83:18 в масоретской.

### Оформление
- Material 3, анимированные переходы с раскрытием от точки касания.
- Темы: системная, светлая, тёмная, AMOLED, золотая (светлая и тёмная), серебряная (светлая и тёмная), а также цвета обоев (Material You).
- «Стих дня» на главном экране. Отключён по умолчанию, включается в настройках.

### Дополнительно
- Тренажёр для заучивания стихов.
- Экспорт заметок и выделений.

## Установка

Скачайте APK из раздела [Releases](https://github.com/mikethefirst0/bible_quick/releases) и установите на Android (разрешите установку из неизвестных источников).

| Файл | Для каких устройств |
|---|---|
| `*-arm64-v8a.apk` | Большинство современных смартфонов (рекомендуется) |
| `*-armeabi-v7a.apk` | Старые 32-битные устройства |
| `*-x86_64.apk` | Эмуляторы и x86-планшеты |
| `*-universal.apk` | Любое устройство, если не уверены |

APK собирает и прикладывает к релизу GitHub Actions (`.github/workflows/android.yml`) при публикации тега `v*`.

## Сборка

```powershell
flutter pub get
flutter test
flutter build apk --release
```

Скриншоты генерируются тестом с настоящими шрифтами и данными синодального перевода:

```powershell
flutter test tool/screenshots/screenshots_test.dart
```

## Технологии
- Flutter / Dart, Material 3.
- Хранилище: `sqflite` с FTS-индексом.
- Состояние: только `ValueNotifier` / `ChangeNotifier`.
- Разбор EPUB выполняется в фоновом изоляте (`Isolate.run`).

## Данные и лицензии
- Тексты Восточного перевода и СРП не входят в репозиторий: пользователь импортирует их из собственного EPUB.
- Синодальный перевод (1876) находится в общественном достоянии.
- Перекрёстные ссылки: [OpenBible.info](https://www.openbible.info/labs/cross-references/), лицензия CC BY 4.0.
