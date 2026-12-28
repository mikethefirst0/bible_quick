# Спецификация распакованного EPUB (`tools/epub_unpacked/nwt`)

> Документ составлен исключительно по фактам, наблюдаемым в файлах `tools/epub_unpacked`.
> В каталоге присутствует только одно издание (`nwt`); структура других переводов из имеющихся файлов **не видно**.
> Все текстовые фрагменты в примерах ниже — **синтетические** (реальный текст стихов и сносок не цитируется).

---

## 1. Структура контейнера EPUB

Корень распакованного архива: `tools/epub_unpacked/nwt/`.

| Путь | Назначение | Ключевые факты из файлов |
|---|---|---|
| `mimetype` | MIME-тип контейнера | `application/epub+zip` |
| `META-INF/container.xml` | Точка входа EPUB | `<rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>` |
| `META-INF/com.apple.ibooks.display-options.xml` | Настройки Apple Books | `specified-fonts = true` |
| `OEBPS/content.opf` | Пакет EPUB 3.0 (`version="3.0"`) | `dc:title`: `Перевод «Новый мир» (2021) (nwt-U)`, `dc:language`: `ru`, `dc:creator`: `WATCHTOWER`, `dc:identifier`: `urn:uuid:35801EC7-E5F3-4A57-A30F-3A00E43F2C30`, `dcterms:modified`: `2026-03-06T04:19:47Z` |
| `OEBPS/toc.xhtml` | EPUB 3 Navigation Document (`properties="nav"`) | `<nav epub:type="toc" id="toc">` (196 плоских `<li>`, без вложенности по главам) и скрытый `<nav epub:type="page-list" hidden="hidden">` (часть страниц печатного издания) |
| `OEBPS/toc.ncx` | EPUB 2 NCX (`toc="ncx"`) | `<navMap>` (196 плоских `<navPoint>`, `dtb:depth="1"`) и `<pageList>` (номера страниц печатного издания, включая страницы внутри глав) |
| `OEBPS/biblebooknav.xhtml` | Навигационная таблица 66 книг | Содержит сокращения книг и деление на два раздела (`Еврейские Писания` 1–39 и `Греческие Писания` 40–66) |
| `OEBPS/biblechapternav{B}.xhtml` | Навигационные таблицы глав (61 файл) | Есть только для многоглавых книг; для 5 одноглавых книг файл отсутствует |
| `OEBPS/bibleversenav{B}_{C}.xhtml` | Навигационные таблицы стихов (1189 файлов) | Ровно по одному файлу на каждую из 1189 глав, включая одноглавые книги (`B_1`) |
| `OEBPS/css/epubs.css`, `fonts/`, `images/` | Стили, шрифты, иллюстрации | 1 CSS, 2 TTF, 71 JPEG |

### Устройство `content.opf` (`manifest` и `spine`)

- **`<manifest>`**: 4024 элемента `<item>`:
  - `application/xhtml+xml` — 3949
  - `application/x-dtbncx+xml` — 1 (`toc.ncx`)
  - `text/css` — 1 (`css/epubs.css`)
  - `font/ttf` — 2
  - `image/jpeg` — 71
- **`<spine toc="ncx" page-progression-direction="ltr">`**: 3949 элементов `<itemref>` (включает все 3949 XHTML-файлов):
  1. `#1–#2`: `cover.xhtml`, `toc.xhtml` (оба с `linear="no"`).
  2. `#3` (`chapter1`): `biblebooknav.xhtml`.
  3. `#4–#28` (`chapter2`–`chapter26`): вводные разделы (`1001061100`–`1001061103`, `1001061250`–`1001061270`).
  4. `#29–#1344` (`chapter27`–`chapter1342`): **66 книг Библии**. Для каждой книги `B` (1..66) последовательно идут:
     - файл краткого содержания `1001061{299 + B}.xhtml` (`1001061300.xhtml`..`1001061365.xhtml`);
     - навигатор глав `biblechapternav{B}.xhtml` — **только если в книге больше 1 главы** (61 файл);
     - файл 1-й главы `1001061{104 + B}.xhtml` (`1001061105.xhtml`..`1001061170.xhtml`);
     - файлы глав `2..N`: `1001061{104 + B}-split{C}.xhtml` (для многоглавых книг).
  5. `#1345–#1412` (`chapter1343`–`chapter1410`): справочники и приложения (`1001061171`..`1001061237`). Внимание: `1001061173.xhtml` («Указатель библейских слов») тоже разбит на `-split2.xhtml`..`-split31.xhtml` (30 файлов), поэтому **нельзя** отбирать библейские главы просто по суффиксу `-splitN`.
  6. `#1413–#2760` (`chapter1411`–`chapter2758`): 1348 файлов `*-extracted.xhtml` / `*-extracted{N}.xhtml`, все с `linear="no"`. В текущем EPUB во всех библейских файлах (и, по выборочной проверке, в самых крупных из небиблейских) `<div class="groupExt"></div>` пустой.
  7. `#2761–#3949` (`chapter2759`–`chapter3947`): 1189 файлов `bibleversenav{B}_{C}.xhtml` (атрибут `linear` не задан, т. е. по умолчанию `yes`).
- **`<guide>`**: одна ссылка `type="cover"` на `cover.xhtml`.

---

## 2. Как найти файл каждой книги и главы

### Рекомендуемый алгоритм (независимо от числовых ID)

1. Прочитать `META-INF/container.xml` → получить `full-path` пакета OPF (`OEBPS/content.opf`) и базовый каталог (`OEBPS/`).
2. В `content.opf` найти:
   - элемент `<manifest>/<item properties="nav">` → `toc.xhtml` (для полных названий книг);
   - файл `biblebooknav.xhtml` (по `href="biblebooknav.xhtml"` в `manifest` или по первой ссылке `nav#toc ol > li > a` в `toc.xhtml`).
3. Разобрать `biblebooknav.xhtml`:
   - Все ячейки книг: CSS `table.w_navigation.w_bibleBook td.w_bibleBook > a`, XPath `//x:table[contains(@class,'w_bibleBook')]//x:td[contains(@class,'w_bibleBook')]/x:a`.
   - Порядок ссылок даёт канонический номер книги `bookNumber` (`1..66`).
   - Текст ссылки `<a>` даёт **сокращённое название** книги.
   - Принадлежность к Завету определяется по предшествующей строке таблицы `tr > td[colspan="5"] > strong`: первые 39 книг — «Еврейские Писания», последние 27 книг — «Греческие Писания».
   - **Полное название** книги берётся либо из `toc.xhtml` (ссылка `<a href="{href}">` в `nav#toc`, где `href` совпадает с `href` из `biblebooknav.xhtml`), либо из `<title>` / `h2.w_bibleChapter > a` файла `biblechapternav{B}.xhtml` (для одноглавой книги — из `<title>` или `p.w_biblebookname > a[href="biblebooknav.xhtml"]` самой главы).
4. Для каждой книги по `href` из `biblebooknav.xhtml`:
   - **Если `href` указывает на `biblechapternav{B}.xhtml`** (многоглавая книга, 61 из 66):
     - Открыть `biblechapternav{B}.xhtml`.
     - Извлечь все ссылки глав: CSS `table.w_navigation.w_bibleChapter td.w_bibleChapter > a`, XPath `//x:table[contains(@class,'w_bibleChapter')]//x:td[contains(@class,'w_bibleChapter')]/x:a`.
     - Текст ссылки (после `trim`) = номер главы `C` (`1..chapterCount`), атрибут `href` = имя файла главы.
   - **Иначе** (`href` указывает напрямую на `{docId}.xhtml` — одноглавая книга, 5 из 66):
     - В книге ровно 1 глава (`C = 1`), файл главы = этот `href`.
5. **Альтернативный / перекрёстный источник (`bibleversenav{B}_{C}.xhtml`)**:
   - Для каждой пары `(B, C)` существует `bibleversenav{B}_{C}.xhtml`.
   - Первая ссылка `table.w_navigation.w_bibleVerse a` имеет `href="{chapterFile}#chapter{C}_verse{V}"`: часть до `#` всегда совпадает с файлом главы, а список всех ссылок даёт точный список присутствующих номеров стихов главы.

### Наблюдаемая схема именования в `nwt` (проверено на всех 66 книгах / 1189 главах)

- `docId` книги `B` (`1..66`): `1001061104 + B` (`1001061105` для книги 1 … `1001061170` для книги 66).
- Файл 1-й главы: `{docId}.xhtml` (также на `<body>` стоит класс `docClass-1` и `docId-{docId}`).
- Файл главы `C >= 2`: `{docId}-split{C}.xhtml` (`-split1` не существует).
- Файл краткого содержания книги `B`: `1001061{299 + B}.xhtml` (`1001061300`..`1001061365`, на `<body>` стоит класс `docClass-115`).
- 5 одноглавых книг (без `biblechapternav{B}.xhtml`):
  - книга 31 (`1001061135.xhtml`), книга 57 (`1001061161.xhtml`), книга 63 (`1001061167.xhtml`), книга 64 (`1001061168.xhtml`), книга 65 (`1001061169.xhtml`).

---

## 3. Точные селекторы и XPath для элементов главы

Пространства имён в XPath:
- `x` = `http://www.w3.org/1999/xhtml`
- `epub` = `http://www.idpf.org/2007/ops`

Все файлы глав имеют одинаковую корневую структуру `<body>` с ровно 9 типами прямых дочерних элементов:
`p.w_navigation.w_biblebookname`, `header` (только в 1-й главе каждой книги), `p.pN.sb`, `p.pN.sl`, `p.pN.sz`, `p.pN.ss`, `p.pN.sw`, `p.pN.sd` (единичный случай), `div.groupFootnote`.

### 3.1. Номер главы

| Источник | CSS-селектор | XPath | Примечание |
|---|---|---|---|
| **Канонический якорь (есть в 1189/1189 глав)** | `body > p > span[id^="chapter"]:not([id*="_verse"])` | `//x:body/x:p/x:span[starts-with(@id,'chapter') and not(contains(@id,'_verse'))]/@id` | Значение `chapter{C}` → извлечь целое `C` по `^chapter(\d+)$`. Работает и для одноглавых книг (`chapter1`). |
| Визуальный маркер номера главы (1184/1189 глав) | `span.w_ch > strong` | `//x:span[@class='w_ch']/x:strong/text()` | **Отсутствует** в 5 одноглавых книгах! Внутри `span.w_ch` после `</strong>` всегда стоит обычный пробел `U+0020`. |
| Навигационная строка | `p.w_navigation.w_biblebookname > a[href^="biblechapternav"]` | `//x:p[contains(@class,'w_biblebookname')]/x:a[starts-with(@href,'biblechapternav')]/text()` | Отсутствует в 5 одноглавых книгах (тогда `C = 1`, ссылка на `bibleversenav{B}_1.xhtml`). |
| `<title>` | `head > title` | `/x:html/x:head/x:title/text()` | Формат `{Книга} {C}`; для 5 одноглавых книг — только `{Книга}` (для Псалмов — `Псалом {C}`). |

Синтетическая строка-пример (многоглавая книга):
```xml
<p id="p2" data-pid="2" class="p2 sb"><span id="pos10"></span><span id="chapter1"></span><span id="chapter1_verse1"></span><span class="w_ch"><strong>1</strong> </span>Синтетический текст первого стиха.</p>
```

### 3.2. Номер стиха

| Элемент | CSS-селектор | XPath | Примечание |
|---|---|---|---|
| **Канонический якорь начала стиха (31 078/31 078)** | `body > p > span[id^="chapter"][id*="_verse"]` | `//x:body/x:p/x:span[starts-with(@id,'chapter') and contains(@id,'_verse')]` | Атрибут `@id` строго соответствует `^chapter(\d+)_verse(\d+)$`. Пустой `<span>`, всегда стоит непосредственно в `<p class="pN sb">` (23 702) или `<p class="pN sl">` (7376). |
| Визуальный номер стиха (29 895 шт.) | `body > p > strong > sup` | `//x:body/x:p/x:strong/x:sup` | Присутствует у всех стихов `V >= 2`, у стиха `1` в 5 одноглавых книгах, и у стиха `12` в `1001061147-split8.xhtml`. **Отсутствует** у стиха `1` в 1183 многоглавых главах (его роль выполняет `span.w_ch`). |

**Точная последовательность маркеров в начале стиха:**
1. Обычный стих `V >= 2` (и стих `1` в одноглавых книгах):
   - `<span id="chapter{C}_verse{V}"></span>` + необязательный `U+00A0` (в `sl` для однозначных стихов `2..9`, а также в 6 случаях в `sb`) + `<strong><sup>{V}</sup></strong>` + обязательный узкий неразрывный пробел `U+202F`.
2. Стих `1` в многоглавой главе (1183 главы):
   - `<span id="chapter{C}"></span><span id="chapter{C}_verse1"></span><span class="w_ch"><strong>{C}</strong> </span>` (без `<strong><sup>1</sup></strong>`).
3. Глава, начинающаяся не со стиха `1` (`1001061147-split8.xhtml`, стих 12):
   - `<span id="chapter8"></span><span id="chapter8_verse12"></span><span class="w_ch"><strong>8</strong> </span><strong><sup>12</sup></strong> ` (**оба** маркера подряд).

Синтетическая строка-пример (стих `V >= 2` в поэзии с выравнивающим `U+00A0` и разделителем `U+202F`):
```xml
<p id="p5" data-pid="5" class="p5 sl"><span id="chapter1_verse2"></span>&#x00A0;<strong><sup>2</sup></strong>&#x202F;Синтетическая строка второго стиха.</p>
```

### 3.3. Текст стиха

Единого оборачивающего тега вроде `<span class="verse">...</span>` в файлах **нет** — стихи размечены **потоково (milestone-разметка)** и могут:
- идти по нескольку стихов внутри одного `<p class="pN sb">` (5357 абзацев);
- продолжаться на следующих `<p>` без нового якоря стиха (12 334 абзаца-продолжения: в основном `sz`, 119 `sb` и 1 `sl`).

**Контейнеры контента стихов:**
- CSS: `body > p.sb, body > p.sl, body > p.sz`
- XPath: `//x:body/x:p[contains(concat(' ',@class,' '),' sb ') or contains(concat(' ',@class,' '),' sl ') or contains(concat(' ',@class,' '),' sz ')]`

**Правило сегментации текста стиха `(C, V)`:**
1. Обходить прямых потомков `body` в порядке документа, игнорируя `p.w_navigation`, `header`, `p.sw`, `p.ss`, `p.sd`, `div.groupFootnote`.
2. Внутри выбранных `<p>` (`sb`, `sl`, `sz`) при встрече якоря `<span id="chapter{C}_verse{V}">` закрывать предыдущий стих и начинать новый `(C, V)`.
3. Все последующие узлы до следующего якоря `span#chapter{C}_verse{V2}` (включая следующие `<p>` классов `sb`, `sl`, `sz`, если между ними даже встретился `<p class="... ss">`!) относятся к текущему стиху `(C, V)`.
   - На границе между двумя `<p>` одного стиха следует сохранять разрыв строки (`\n` для поэтических `sz`/`sl`, разрыв абзаца `\n\n` или пробел для прозаического `sb` — в зависимости от модели отображения).
4. **Исключать из чистого текста стиха** следующие служебные поддеревья внутри `sb`/`sl`/`sz`:
   - `span[id^="chapter"]` (пустые якоря глав и стихов);
   - `span[id^="pos"]` (пустые якоря для оглавления/словаря);
   - `span.pageNum` (пустой тег с `aria-hidden="true"` и `data-before-text="{page}"` — не читать его атрибуты как текст!);
   - `span.w_ch` (визуальный номер главы);
   - `strong` (во всех 1189 главах используется исключительно для номеров глав/стихов: 1184 внутри `span.w_ch` и 29 895 обёрток над `<sup>`);
   - `span[id^="footnotesource"]` и `a[epub:type="noteref"]` (маркер сноски `*`, сохранять его позицию/связь отдельно).
5. **Сохранять из инлайн-тегов**:
   - `<em>` (встречается в `sz` — 74 раза, в `sl` — 1, в `sb` — 1; в основном ремарки в скобках в поэзии).
6. **Очистка граничных пробелов**:
   - Удалять ведущие `U+202F` и `U+00A0` сразу после `<strong><sup>V</sup></strong>` / `span.w_ch` и хвостовой `U+00A0` перед следующим `<strong><sup>`.
   - Учитывать, что внутри текста стихов присутствуют `U+00A0` (неразрывные пробелы у предлогов/тире) и `U+0301` (комбинирующий знак ударения, 19 681 вхождение) — для отображения их сохраняют, для поискового индекса ударения `U+0301` нужно нормализовать/удалять.

Синтетическая строка-пример (два стиха в одном `sb` и продолжение в `sz`):
```xml
<p id="p10" data-pid="10" class="p10 sb"><span id="chapter2_verse3"></span><strong><sup>3</sup></strong>&#x202F;Синтетический текст третьего <span id="page10" class="pageNum" aria-hidden="true" data-no="10" data-before-text="10"></span>стиха. <span id="chapter2_verse4"></span><strong><sup>4</sup></strong>&#x202F;Начало четвёртого стиха:</p>
<p id="p11" data-pid="11" class="p11 sz">Поэтическое продолжение четвёртого стиха.</p>
```

### 3.4. Сноски

Сноски всегда хранятся **внутри того же файла главы** (внешних ссылок на другие файлы у `noteref` ровно 0; все 1189 файлов `*-extracted*.xhtml` для библейских книг пусты).

| Роль | CSS-селектор | XPath | Примечание |
|---|---|---|---|
| Якорь места сноски в тексте | `span[id^="footnotesource"]` | `//x:span[starts-with(@id,'footnotesource')]` | Пустой `<span>` непосредственно перед `<a>`. Нумерация сквозная по всей книге (`footnotesource1`..`N`), не сбрасывается в новой главе. |
| Ссылка-значок сноски в тексте | `a[epub\|type="noteref"]` *(или `a[href^="#footnote"]`)* | `//x:a[@epub:type='noteref']` | Текст всегда `*` (6880/6880). `href` всегда `#footnote{N}`. |
| Контейнер блока сносок | `body > div.groupFootnote` | `//x:body/x:div[@class='groupFootnote']` | Может отсутствовать (26 глав), быть пустым (66 последних глав книг) или встречаться дважды в одном файле (65 последних глав: первый пустой, второй со сносками). |
| Запись одной сноски | `div.groupFootnote > aside[epub\|type="footnote"] > div[epub\|type="footnote"][id]` | `//x:div[@class='groupFootnote']/x:aside[@epub:type='footnote']/x:div[@epub:type='footnote' and @id]` | Атрибут `id` = `footnote{N}`. Внутри всегда ровно один `<p>`. |
| Обратная ссылка и префикс ссылки на стих | `div[id^="footnote"] > p > a:first-child` и `span.footnoteref` | `./x:p/x:a[1]` и `./x:p/x:a[1]/x:span[@class='footnoteref']` | `a[1]` имеет `href="{chapterFile}#footnotesource{N}"` и текст `^ ` + `<span class="footnoteref">{Сокр. С:В}</span>` (в `epubs.css` `.footnoteref` скрыт через `display:none`). |
| Тело сноски | Содержимое `div[id^="footnote"] > p` после `a:first-child` | `./x:p/node()[position() > 1]` | Может содержать `<em>` (165 шт.) и ссылки `<a>` на словарь `1001061175.xhtml` (560 шт.) или приложения `10010612XX.xhtml` (398 шт.). Ссылок `<a>` на другие библейские стихи нет (0). |

Синтетическая строка-пример:
```xml
<!-- В тексте стиха -->
...синтетическое слово<span id="footnotesource7"></span><a epub:type="noteref" href="#footnote7">*</a>...
<!-- Внизу файла -->
<div class="groupFootnote"><aside epub:type="footnote"><div epub:type="footnote" id="footnote7"><p id="p99" data-pid="99"><a href="1001061105.xhtml#footnotesource7">^ <span class="footnoteref">Кн. 1:2</span></a> Синтетическое пояснение сноски, <em>термин</em>.</p></div></aside></div>
```

### 3.5. Заголовки

Внутри файлов глав **нет** обычных внутриглавных тематических заголовков (перикоп). Наблюдаются следующие 4 вида заголовков/надписаний:

| Вид заголовка | Где встречается | CSS-селектор | XPath | Особенности |
|---|---|---|---|---|
| **Заголовок книги** | Только 1-я глава каждой книги (66 шт.) | `body > header > h1` | `//x:body/x:header/x:h1` | Внутри `span.pageNum` + `<strong>НАЗВАНИЕ КНИГИ</strong>`. |
| **Надписание псалма (суперскрипция)** | Только книга 19 (Псалмы), 116 глав | `body > p.sw` | `//x:body/x:p[contains(concat(' ',@class,' '),' sw ')]` | Всегда стоит **перед** `<span id="chapterC">`. Может содержать `span.pageNum`, `span#posN` и сноски (`noteref`). |
| **Разделители разделов, буквы акростиха, подписка** | 290 шт., только в 4 книгах: Псалмы (179), Притчи (22), Плач Иеремии (88), Аввакум (1) | `body > p.ss` | `//x:body/x:p[contains(concat(' ',@class,' '),' ss ')]` | Используется для: (а) деления Псалтири на 5 книг перед 1-м стихом (`Пс. 1, 42, 73, 90, 107` — по два `<p class="... ss">`); (б) акростиховых букв еврейского алфавита с `<em>` (иногда со сноской!); (в) заключительной подписки в конце Аввакума 3 (после стиха 19). |
| **Тематическое оглавление (вынесено в отдельный файл)** | 66 файлов `1001061300.xhtml`–`1001061365.xhtml` (`body.docClass-115`) | `ul.outline li` (`L1`, `L1.chapterNo`, `L2`, `L2.chapterNo`, `L3`, `L4`, `L5`) | `//x:ul[@class='outline']//x:li` | Каждый пункт содержит ссылку `<a href="{chapterFile}#pos{N}">` с диапазоном стихов, привязанную к якорю `<span id="pos{N}">` внутри текста главы. |

Синтетические строки-примеры:
```xml
<header><h1 id="p1" data-pid="1"><span id="page10" class="pageNum" aria-hidden="true" data-no="10" data-before-text="10"></span><strong>НАЗВАНИЕ КНИГИ</strong></h1></header>
<p id="p2" data-pid="2" class="p2 ss">РАЗДЕЛ ПЕРВЫЙ</p>
<p id="p3" data-pid="3" class="p3 sw"><span id="pos50"></span>Синтетическое надписание псалма<span id="footnotesource1"></span><a epub:type="noteref" href="#footnote1">*</a>.</p>
<p id="p4" data-pid="4" class="p4 ss">א [<em>синтетическая транскрипция</em>]</p>
```

### 3.6. Что из файлов не видно

- Структура других переводов/изданий (кроме `nwt`) — **не видно**.
- Перекрёстные ссылки / параллельные места (cross-references) в тексте глав или сносках — **не видно** (отсутствуют).
- Внутриглавные тематические подзаголовки непосредственно в DOM глав — **не видно** (отсутствуют; вынесены в `1001061300`..`1001061365`).
- Стандартные машинные коды книг (USFM/OSIS вроде `GEN`, `PSA`) — **не видно** (есть только порядковые номера `1..66`, `docId` и русские названия/сокращения).
- Разметка слов Иисуса отдельным классом (red-letter) — **не видно**.
- CSS-правила для `.w_ch` в `OEBPS/css/epubs.css` — **не видно** (0 вхождений).
- Формат непустого `div.groupExt` в `*-extracted*.xhtml` — **не видно** (в проверенных файлах блок пустой).

---

## 4. Крайние случаи (проверено по всем 1189 главам)

1. **5 одноглавых книг** (`1001061135.xhtml`, `1001061161.xhtml`, `1001061167.xhtml`, `1001061168.xhtml`, `1001061169.xhtml`):
   - нет `biblechapternav{B}.xhtml` (в `biblebooknav.xhtml`, `toc.xhtml` и `toc.ncx` ссылка ведёт прямо на `{docId}.xhtml`);
   - нет `<span class="w_ch">`: стих 1 помечен обычным `<strong><sup>1</sup></strong> `;
   - в `p.w_biblebookname` только 2 ссылки (без номера главы и без двоеточия `:`);
   - в `<title>` нет номера главы;
   - в `span.footnoteref` нет номера главы (формат `Сокр. В` вместо `Сокр. С:В`);
   - в «Кратком содержании» (`1001061330.xhtml` и аналоги) вместо `li.L1.chapterNo` сразу идут тематические `li.L1`.
2. **Глава начинается не со стиха 1 (`1001061147-split8.xhtml`, книга 43, глава 8)**:
   - единственный разрыв нумерации стихов во всём EPUB: стихи `1..11` отсутствуют полностью (глава начинается со стиха `12`, и в `bibleversenav43_8.xhtml` диапазон `12 - 59`);
   - на первом присутствующем стихе (`chapter8_verse12`) стоят **одновременно** `<span class="w_ch"><strong>8</strong> </span>` и `<strong><sup>12</sup></strong> `.
   - аналогично, в `1001061147-split7.xhtml` глава заканчивается на стихе `52`, а в `1001061145-split16.xhtml` — на стихе `8`.
3. **16 опущенных стихов с прочерком `——` (`U+2014 U+2014`)**:
   - стих присутствует в DOM и в `bibleversenav`, но его текст состоит только из `——` и сноски (`noteref`):
   - `1001061144-split17.xhtml` (ст. 21), `-split18` (11), `-split23` (14); `1001061145-split7` (16), `-split9` (44, 46), `-split11` (26), `-split15` (28); `1001061146-split17` (36), `-split23` (17); `1001061147-split5` (4); `1001061148-split8` (37), `-split15` (34), `-split24` (7), `-split28` (29); `1001061149-split16` (24).
   - Парсер **не должен** отбрасывать эти стихи как «пустые» и не должен падать на отсутствии букв.
4. **Единственная редакционная пометка `p.sd` (`1001061143-split4.xhtml`, книга 39, глава 4, `p45 sd`)**:
   - стоит после последнего стиха Еврейских Писаний; не содержит якоря стиха и **не является** частью стиха 6 (должна исключаться из текста стиха или храниться отдельно).
5. **Подзаголовки `p.ss` внутри одного стиха и после последнего стиха**:
   - в 5 псалмах (`1001061123-split10`, `-split25`, `-split37`, `-split111`, `-split112`) акростиховый `<p class="pN ss">` вставлен **между строками одного и того же стиха** (30 случаев; например, в Псалме 111 стих 1 и стих 2 разорваны буквами `ss` между `sl` и `sz`);
   - в `1001061139-split3.xhtml` (книга 35, глава 3, `p115 ss`) `<p class="... ss">` стоит **после** последнего стиха (заключительная ремарка).
   - Следовательно, встреча `p.ss` **не закрывает** текущий открытый стих (если за ним следует `sz`), но сам текст `p.ss` не должен попадать в текст стиха!
6. **Сноски вне стихов (в заголовках `p.sw` и `p.ss`) — 46 случаев (все в книге 19, Псалмы)**:
   - сноски встречаются внутри надписаний `p.sw` (до `<span id="chapterC_verse1">`) и внутри подзаголовков акростиха `p.ss` (например, `1001061123-split42.xhtml`, `-split111`, `-split119`);
   - в их `span.footnoteref` указан ближайший стих (часто `Пс. C:1`), но в DOM `noteref` находится не внутри стихового `<p>`. Парсер должен уметь привязывать сноски и к заголовкам/надписаниям, а не только к стихам.
7. **Многоабзацные стихи и единственный `p.sl` без якоря стиха**:
   - прозаический стих может продолжаться в следующем `<p class="pN sb">` без якоря (119 случаев, например `1001061170-split22.xhtml` ст. 20);
   - поэтический стих регулярно продолжается в одном или нескольких `<p class="pN sz">` (12 214 абзацев);
   - в `1001061113-split2.xhtml` (книга 9, глава 2, `p11 sl`) строка класса `sl` продолжает стих 1, начатый в `p10 sb`, **без нового якоря стиха** (единственный такой случай во всём корпусе).
8. **Дублирующиеся `data-pid` и `<p>` без `id` (8532 элемента)**:
   - несколько последовательных `<p>` (обычно поэтические строки `sl`/`sz` и встроенные `ss`) разделяют один и тот же `data-pid` и класс `p{pid}`, при этом атрибут `id="p{pid}"` есть только у первого из них. Нельзя использовать `id` или `data-pid` как уникальный ключ абзаца.
9. **Поведение `div.groupFootnote`**:
   - 26 не-последних глав без сносок — `0` блоков `div.groupFootnote`;
   - 1 последняя глава без сносок (`1001061151-split13.xhtml`) — `1` пустой `<div class="groupFootnote"></div>`;
   - 1097 обычных глав со сносками — `1` непустой `div.groupFootnote`;
   - 65 последних глав книг со сносками — `2` блока `div.groupFootnote` (первый пустой, второй со сносками).
   - Следовательно, собирать сноски нужно по всем `div.groupFootnote` документа (игнорируя пустые), а не только по первому.
10. **Типографика, пробелы и редкие теги**:
    - после `<strong><sup>V</sup></strong>` в 100% случаев (29 895/29 895) стоит `U+202F`, а не обычный пробел;
    - перед `<strong><sup>V</sup></strong>` в `sl` (2815 раз) и в 6 случаях в `sb` (`1001061109-split33` ст. 7–8, `1001061122-split40` ст. 3, 6, `1001061125-split3` ст. 2, `1001061127-split56` ст. 5) стоит `U+00A0`;
    - в названиях книг с числом в `toc.xhtml`, `toc.ncx` и `p.w_biblebookname` используется `U+00A0` (например `1\u00A0Самуила`), тогда как в `<title>` и `biblebooknav.xhtml` — обычный пробел `U+0020`;
    - в `1001061145-split11.xhtml` (книга 41, глава 11, ст. 2) встречается артефакт вёрстки `<em>,</em>` внутри прозаического `sb`;
    - `span.pageNum` может разрывать предложение (иногда прямо между словами без доп. пробелов или перед словом).

---

## 5. Инварианты проверки (валидатор конвертера)

При парсинге данного EPUB должны выполняться следующие строгие инварианты (при нарушении любого — ошибка сборки/импорта):

### 5.1. Инварианты структуры книг и глав
- [ ] `META-INF/container.xml` указывает на существующий `content.opf`; все файлы из `manifest` физически существуют.
- [ ] В `biblebooknav.xhtml` ровно **66** книг (39 ВЗ + 27 НЗ).
- [ ] Суммарное количество глав по всем 66 книгам равно **1189** (61 многоглавая книга через `biblechapternav{B}.xhtml` + 5 одноглавых книг).
- [ ] Для каждой пары `(B, C)` существует `bibleversenav{B}_{C}.xhtml`, и все его ссылки указывают на тот же XHTML-файл главы, что получен из `biblebooknav` / `biblechapternav`.
- [ ] В каждом из 1189 файлов глав присутствует ровно один `<span id="chapter{C}">` с номером, совпадающим с ожидаемым `C`.
- [ ] `<header><h1>` присутствует ровно в **66** файлах — исключительно в 1-й главе каждой книги.
- [ ] `<span class="w_ch">` присутствует ровно в **1184** главах (во всех, кроме 5 одноглавых книг), и его текст после `trim` равен `C`.

### 5.2. Инварианты стихов
- [ ] Общее число извлечённых стихов равно **31 078**.
- [ ] В каждой главе множество извлечённых номеров стихов **точно совпадает** со множеством ссылок в `bibleversenav{B}_{C}.xhtml` (0 расхождений по 1189 главам).
- [ ] Внутри каждой главы номера стихов строго возрастают (`V[i] > V[i-1]`, дубликатов 0).
- [ ] Нумерация стихов непрерывна `1..maxV` во всех главах, **кроме** `1001061147-split8.xhtml` (книга 43, глава 8: `12..59`).
- [ ] Ни один извлечённый стих не имеет пустой текст (после `trim`; минимальный валидный непустой текст — `——` в 16 опущенных стихах).
- [ ] В чистом тексте стихов **не встречаются**:
  - номера страниц из `span.pageNum` (`data-before-text`);
  - значки сносок `*` из `a[epub:type="noteref"]` (если сноски извлекаются отдельно);
  - дублирующиеся в начале текста номера главы/стиха (`span.w_ch`, `<strong><sup>V</sup></strong>`);
  - ведущие/хвостовые `U+202F` и `U+00A0`;
  - текст из `p.w_navigation`, `header`, `p.sw`, `p.ss`, `p.sd`, `div.groupFootnote`.

### 5.3. Инварианты сносок
- [ ] Количество ссылок `a[epub:type="noteref"]` в главе равно количеству определений `div.groupFootnote aside > div[id]` в той же главе; суммарно по всему EPUB — ровно **6880** к **6880**.
- [ ] Каждая ссылка `a[epub:type="noteref"]` имеет `href="#footnote{N}"`, для которого в том же файле существует `<div id="footnote{N}">` (0 битых ссылок), и текст ссылки равен `*`.
- [ ] Каждое определение `<div id="footnote{N}">` содержит ровно один `<p>`, один `<span class="footnoteref">` и обратную ссылку `a[1]` на `#footnotesource{N}` в том же файле.
- [ ] Все **46** сносок из `p.sw`/`p.ss` учтены и не потеряны (либо привязаны к заголовку/надписанию, либо к указанному стиху).

### 5.4. Инварианты полноты охвата DOM
- [ ] Все прямые дочерние элементы `<body>` в 1189 файлах глав принадлежат строго известному множеству из 9 шаблонов (`p.w_navigation.w_biblebookname`, `header`, `p.sb`, `p.sl`, `p.sz`, `p.ss`, `p.sw`, `p.sd`, `div.groupFootnote`) — при появлении неизвестного тега или класса парсер должен падать с диагностикой.
- [ ] Все инлайн-теги внутри `p.sb`/`p.sl`/`p.sz` принадлежат строго известному множеству (`span`, `span.pageNum`, `span.w_ch`, `strong`, `sup`, `a[epub:type="noteref"]`, `em`) — неизвестные теги фиксируются как ошибка.

## 7. «Восточный перевод» (`vostochniy.epub`, CARS, Biblica, 2013)

Пользователь скачивает файл сам; в git и assets не попадает. Факты проверены на реальном файле (66 книг, 1189 глав).

### 7.1. Контейнер
- `META-INF/container.xml` → `full-path="content.opf"`; spine — 100 файлов `index_split_NNN.xhtml`.
- `dc:title` «Священное писание. Современный перевод (CARS)».

### 7.2. Разметка
- `h1` — разделы канона (Таурат, Забур…), игнорируются.
- `h2` — название книги (66 шт.). Порядок НЗ синодальный: соборные послания перед Павловыми, поэтому книга определяется по таблице названий (`vostochniyBookIds`), а не по позиции.
- `h3` — «Введение», «Содержание» (пропуск до следующей главы), заголовок главы: «Глава N» (1018), «Песнь N» в Забуре (150, у 18 в `h3` есть `sup` сноски), «Иохан N» в Евангелии от Иоанна (21).
- `h4` — подзаголовки разделов; `h4` «Примечания» открывает блок сносок до следующей главы (пример: `<div class="paragraph"><sup>a</sup> <strong>Начало 1:1</strong> текст</div>`).
- Стихи — `div.paragraph`; номер — `sup` с цифрами; буквенные `sup` (a…z, aa) — маркеры сносок, отбрасываются.
- `ul`/`li` — оглавления введений, отбрасываются.

### 7.3. Нумерация
- Число глав каждой книги совпадает с `books.csv` (Мал — 4, Иоиль — 3).
- Объединённые стихи `sup` «N-M» (33 шт.) и «N~» (4 шт.): текст пишется в стих N, стихи N+1..M попадают в отчёт отсутствующих.
- 34 стиха отсутствуют в самом издании (например, Мф 17:21, 18:11) — в отчёт, текст не выдумывается.
- Версификация синодальная: число стихов во всех главах совпадает с синодальным текстом, кроме Нав 24, Притч 4 и Притч 13 (синодальные вставки) и славословия Рим 16:25–27 (в Синодальном — 14:24–26). Псалмы — в греческой (синодальной) нумерации глав, надписания пронумерованы как стихи (Пс 9 — 39 стихов).

## 8. «Современный русский перевод» (`sovremennyy.epub`, РБО, 2011)

### 8.1. Контейнер
- `full-path="OPS/content.opf"`; файлы `OPS/ch1-N.xhtml`; тегов `h1`–`h6` нет.

### 8.2. Заголовки
- Любой `div` с классом `title*` (`title`, `title1`…`title6`, уровень зависит от вложенности) содержит `p.p`. Текст «Глава N» — глава (1175 шт.); текст из таблицы `srpBookIds` — книга; прочее («Пятикнижие», «Послания апостола Павла») — разделы, игнорируются.
- Названия книг описательные («Матфей рассказывает об Иисусе», «Христианам в Риме»), порядок протестантский.

### 8.3. Стихи
- Абзацы и строки поэзии — `p.p1`; номер стиха — `sup.sup`. У первого стиха главы номера нет (стих 1 неявный).
- Объединённые стихи «N–M» (20 шт.): как в 7.3.
- Единичные опечатки маркеров: «З» (кириллица) вместо 3 (Быт 23:3, Исх 18:3), «1 8» вместо 18 (Нав 1:18), «6б-11» (Мф 1).

### 8.4. Главы без заголовка (14 случаев)
- 8 глав размечены `<p class="p1"><strong>N</strong></p>` (Быт 12, 2 Цар 20, 4 Цар 20, Пс 52, 54, 61, 137, Иер 39).
- 4 главы начинаются абзацем с ведущим номером главы без `sup` («6Господь…» Исх 6, «13 На…» 4 Цар 13, «3Потом…» Зах 3) или вообще без номера (Деян 15). Признак: после стиха ≥ 2 снова идёт `sup` «2» — абзац с ним начинает следующую главу, ведущий номер главы удаляется.
- Однoглавые Авдий и Филимон не имеют заголовка главы: текст после названия книги — глава 1.
- Итог после этих правил: 1189 глав, совпадает с `books.csv`; иначе импорт отклоняется.
- Версификация синодальная, как в 7.3 (отличия: Нав 24, Притч 4, Рим 16:25–27 и единичные объединённые стихи: 1 Пар 8, Пс 114, Притч 18, Соф 3, 2 Кор 11, Откр 12).


## Chuvash Bible EPUB (observed structure, file: tool/Чув.Библия.epub)
Source: inspected from the user-provided file on 2026-12-27. Never commit the file (tool/ is gitignored).
- Container: META-INF/container.xml -> OEBPS/content.opf. Book files: OEBPS/Text/<USFM_CODE>.xhtml (e.g. MAT.xhtml, JUD.xhtml).
- Non-book files to skip: index, titlepage, cover, copyright-imprimatur, _page_map_.xml.
- Book title: `<h1 class="book_title">` (inner <a> text), e.g. "Иуда ҫырӑвӗ". Also in <head><title>.
- Chapter: `<div class="chapter">` containing `<h1 class="label"><a id="chapter_N_0">Abbr N</a></h1>`; chapter number = N from id.
- Verse: `<span class="verse"><span class="label"><a>V</a></span></span>` marks the start of verse V; verse text runs until the next verse span or chapter end. Verses span across/inside `<p class="p">` paragraphs (paragraph break = new <p>).
- Ignore: `<div class="book_chapters">` (chapter nav), empty anchors `<a id="GBS.*">` (page markers), `&nbsp;` -> normal space.
- Canon: Synodal order, EXCLUDING deuterocanonical/apocrypha. Skip codes: 1ES 2ES TOB JDT WIS SIR BAR LJE 1MA 2MA 3MA. Import the remaining 66 books.
- Open question: whether EST/DAN contain Greek additions inline — verify during implementation; if found, record as blocker, do not guess.
### Chuvash EPUB decisions (user, 2026-12-27)
1. Drop non-canonical additions: DAN chapters 13-14 and DAN 3:24-90 (Greek additions; the canonical DAN 3 ends at its original last verse, renumbering not applied, i.e. keep verses 1-23 and 91-end as present in the file), EST unnumbered blocks (any text not under a verse label), PSA 151.
2. Import footnotes: `a.note_link.f` (text "#", href="#notetarget_N", id="notelink_N") inside verses marks a footnote anchor; strip the "#" from verse text and attach the note to the current verse. Note body: `p.note_body.f[id="notetarget_N"]` at end of the book file, outside `div.chapter`; content = `span.fr` (reference) + `span.ft` (text). Store like NWT footnotes (F5).
3. Verse ranges "N-M" in a verse label: store as one merged verse; text goes to verse N, verses N+1..M are recorded in `missingVerses`.
4. Paragraphs: `p.q` (poetry lines) and `p.pmr` (e.g. "Мухтав:") belong to the current verse, joined with "\n". Empty `p.b` paragraphs are skipped.
## 9. Translation detection for batch import (observed 2026-12-28)

Read only `META-INF/container.xml` -> `content.opf` metadata. Values below were read from the real files (jw.org files downloaded via `GETPUBMEDIALINKS`, `tool/jw/`, gitignored).

| File | `dc:title` | `dc:language` | `dc:creator` / `dc:publisher` | Translation |
|---|---|---|---|---|
| nwt (U) | `Перевод «Новый мир» (2021) (nwt-U)` | `ru` | `WATCHTOWER` | `nwt` |
| nwt (E) | `New World Translation (nwt-E)` | `en` | `WATCHTOWER` | `nwtEn` |
| nwt (CV) | `Bag-ong Kalibotang Hubad (nwt-CV)` | `ceb` (Cebuano, not Chuvash) | `WATCHTOWER` | not recognized |
| nwt (CU) | `«Ҫӗнӗ тӗнче» куҫару (nwt-CU)` | `cv` | `WATCHTOWER` | `nwtCv` (jw.org code `CU`) |
| vostochniy.epub | `Священное писание. Современный перевод (CARS)` | `ru` | `Восточный перевод. Biblica` | `vostochniy` |
| sovremennyy.epub | `Библия. Современный русский перевод (РБО)` | `ru` | `Российское Библейское Общество` | `srp` |
| Чув.Библия.epub | `БИБЛИ` | `cv` | `РАҪҪЕЙ БИБЛИ ПӖРЛӖХӖ`; entry `OEBPS/Text/MAT.xhtml` | `chuvash` |

Anything else is skipped as unrecognized. A translation that is already imported is skipped, never overwritten (user decision, 2026-12-28).
