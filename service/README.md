# service

Сборка и раздача пакетов данных для приложения. Архитектура и схемы пакетов — в [../docs/Architecture-service.md](../docs/Architecture-service.md), раздел «Схемы пакетов».

## Требования

- [uv](https://docs.astral.sh/uv/). Python 3.12 uv подтянет сам (версия записана в `.python-version`).

## Установка и проверки

```sh
cd service
uv sync                      # создаёт .venv и ставит pytest, ruff
uv run pytest                # тесты
uv run ruff check            # линтер
uv run ruff format --check   # формат (без --check — переформатировать)
```

## Структура

```
build/      сборка пакетов: schema.py (DDL и нормализация), packdb.py (запись SQLite и manifest), fixtures.py, kaikki.py (дамп kaikki.org), pack_en_levels.py, zipf_thresholds.py, pack_en_forms.py, pack_en_en.py, manifest.py (build all, manifest.json)
serve/      HTTP-раздача: python -m serve
dicts/      словари на сервисе: en-en, en-forms, StarDict, поиск слова и фразы
data/       дампы и собранные пакеты, не в git
fixtures/   мини-пакеты для тестов приложения: manifest.json + packs/*.sqlite; cefr/ — выборки CSV для тестов en-levels
tests/
```

## Тестовые мини-пакеты

`fixtures/` собирается из данных, написанных вручную в `build/fixtures.py` (20–50 слов на пакет). После правки данных или схемы пересоберите и закоммитьте результат:

```sh
uv run python -m build.fixtures
```

Тесты проверяют, что файлы в `fixtures/` соответствуют схеме из документации, что `manifest.json` совпадает с файлами (размер, sha256) и что скрипт воспроизводит содержимое.

Папку `fixtures/` можно раздавать как корень сервиса (`python -m http.server -d fixtures 8080`): в ней есть `manifest.json` и `packs/`.

## Дамп kaikki.org

Источник для пакетов `en-en` и `en-forms` (T-032, T-033). Данные — Wiktionary, CC BY-SA 4.0.

```sh
uv run python -m build.kaikki fetch           # ≈3,4 ГБ в data/, с докачкой; версия — в data/*.jsonl.version
uv run python -m build.kaikki count           # потоковый проход по data/kaikki.org-dictionary-English.jsonl
uv run python -m build.kaikki count путь.jsonl --strict
```

`fetch` можно прерывать и запускать снова: недокачанное лежит в `*.part`, докачка идёт через HTTP Range (`If-Range` по `Last-Modified`). Версия дампа — дата `Last-Modified` сервера (`YYYYMMDD`), записывается в `kaikki.org-dictionary-English.jsonl.version` рядом с файлом. Если версия на сервере та же, повторный `fetch` ничего не качает.

Парсер (`build.kaikki.iter_entries` / `read_entries`) читает построчно и отдаёт датаклассы `Entry(word, pos, senses, sounds, forms)`. Плохие строки (не JSON, нет `word`/`pos`) пропускаются и считаются; `count --strict` возвращает код 1, если такие есть. Записи с `lang_code` не `en` пропускаются. Подробности — в докстринге модуля.

Тесты работают на фрагменте из 100 строк `fixtures/kaikki/kaikki-100.jsonl` (см. `ATTRIBUTION.md`) и на подменённом HTTP, без сети.

## Пакет en-levels

Уровни CEFR (CEFR-J A1–B2, Octanove C1–C2) и частотность Zipf из `wordfreq` (данные внутри пакета `wordfreq`, сеть не нужна).

```sh
uv run python -m build.pack_en_levels fetch   # CSV с GitHub -> data/cefr/ (нужна сеть до raw.githubusercontent.com)
uv run python -m build.pack_en_levels build   # data/cefr/ -> data/packs/en-levels-<дата>.sqlite
```

`build` принимает свои пути: `--cefrj ПУТЬ --octanove ПУТЬ --out-dir ПАПКА --version ГГГГММДД[.N] --extra-words 50000`.

Правила сведения (подробности — в docstring `build/pack_en_levels.py`):

- Заголовок со `/` (`color/colour`, `a.m./A.M./am/AM`) — отдельные леммы на каждый вариант, после нормализации дубли схлопываются.
- `pos` источников приводится к схеме: `adjective` -> `adj`, `modal auxiliary` и `be/do/have-verb` -> `verb`, `infinitive-to` -> `particle`, пустая -> `any`; опечатка `vern` -> `verb`.
- Одна пара (лемма, pos) в нескольких строках или в обоих списках — минимальный уровень.
- `zipf` — для всех лемм; `NULL`, если слова нет в wordfreq. Сверх CEFR добавляются топ-50 000 слов wordfreq (`pos = any`): уровень — оценка по порогам Zipf, `estimated = 1`; без Zipf — `cefr = NULL`. Слова из CEFR-списков — `estimated = 0`.

### Пороги Zipf -> CEFR

Пороги — константа `ZIPF_THRESHOLDS` в `build/zipf_thresholds.py`, описание метода и числа — в [../docs/Data-sources.md](../docs/Data-sources.md), раздел 4. Пересчёт и точность на отложенной выборке (зерно 35, 80/20):

```sh
uv run python -m build.pack_en_levels fit --examples 20 --cefrj data/cefr/cefrj-vocabulary-profile-1.5.csv --octanove data/cefr/octanove-vocabulary-profile-c1c2-1.0.csv
```

Команда печатает подобранные пороги, пороги из конфига и 20 примеров оценённых слов. Если подобранные пороги расходятся с конфигом (другие данные, другая версия wordfreq), обновите константу и таблицу в документации, затем пересоберите пакет (`build`).

## Пакет en-forms

Словоформа -> лемма из дампа kaikki.org (поле `forms` записей-лемм и значения `form-of` записей-форм) плюс Zipf из `wordfreq` для ранга. Сети не нужно, если дамп уже скачан.

```sh
uv run python -m build.pack_en_forms build                      # data/kaikki.org-dictionary-English.jsonl -> data/packs/en-forms-<версия дампа>.sqlite
uv run python -m build.pack_en_forms build --dump ПУТЬ.jsonl --out-dir ПАПКА --version ГГГГММДД[.N]
uv run python -m build.pack_en_forms info [ПУТЬ.sqlite]         # число строк, число форм, размер в байтах
```

Правила (подробности — в docstring `build/pack_en_forms.py`):

- Из `forms` берутся только формы со словоизменением (`plural`, `past`, `comparative`...) без тегов вариантов написания (`alternative`, `pronunciation-spelling`, `table-tags`...); многословные формы (`more left`) пропускаются. Архаичные и нестандартные формы (`goeth`, `goed`) остаются.
- Значение `form-of` даёт `форма -> лемма`; `"good and well"` разбивается на `good` и `well`, если обе части — заголовки.
- Строка `лемма -> лемма` только если у формы есть другие варианты. Ранг: сначала словоизменение (по убыванию Zipf леммы, затем алфавит), затем строки `лемма -> лемма`.
- Тесты работают на выборке `fixtures/kaikki/kaikki-forms.jsonl` (39 строк, атрибуция — как у `kaikki-100.jsonl`, см. `fixtures/kaikki/ATTRIBUTION.md`).

## Пакет en-en

Толкования, IPA, часть речи и примеры из дампа kaikki.org (Wiktionary, CC BY-SA 4.0). Нужен дамп в `data/` (`build.kaikki fetch`, версия лежит рядом в `.version`).

```sh
uv run python -m build.pack_en_en build                 # data/ -> data/packs/en-en-<версия дампа>.sqlite, в конце печатает отчёт
uv run python -m build.pack_en_en report                # отчёт по новейшему data/packs/en-en-*.sqlite
uv run python -m build.pack_en_en report --pack ПУТЬ    # отчёт по конкретному файлу
```

Отчёт: число лемм (разных ключей) и статей, значений и примеров, размер файла, пять статей (`cat`, `run`, `book`, `ephemeral`, `pond`, если они есть, иначе равномерная выборка).

`build` принимает `--dump ПУТЬ --out-dir ПАПКА --version ГГГГММДД --min-zipf X`.

Правила (полностью — в docstring `build/pack_en_en.py`):

- Значения `form-of` («plural of pie») не входят в пакет, они пойдут в en-forms (T-033). Статья, у которой остались только такие значения (`pies`), выбрасывается.
- Значения `alt-of` («Abbreviation of …», «Alternative form of …») остаются, тег `alt-of` попадает в `senses.tags`.
- Толкование — последний элемент `glosses` (в kaikki это цепочка «рубрика -> родитель -> значение»). Примеров не больше 3 на значение. IPA — первая транскрипция в `/…/`.
- `rank`: сначала статьи, у которых `lemma == key` (`polish` перед `Polish`), потом порядок дампа.
- Размер. Если пакет больше 150 МБ и `--min-zipf` не задан, сборка автоматически повторяется с порогом 2.0 (константа `DEFAULT_CUT_ZIPF`): статьи, у которых `wordfreq`-Zipf ниже порога, отбрасываются (слова, которых нет в wordfreq, считаются 0). `--min-zipf X` применяет порог сразу, `--min-zipf 0` не отсекает никогда. Порог записывается в `meta.zipf_threshold`.

## Сборка всех пакетов и раздача

Корень сервиса — `data/out/`: `manifest.json` и `packs/<id>-<версия>.sqlite`. Протокол — [../docs/Architecture-service.md](../docs/Architecture-service.md), раздел 3; формат манифеста такой же, как в `fixtures/manifest.json`.

Полный цикл (нужна сеть, дамп ≈3,4 ГБ, несколько минут):

```sh
cd service
uv run python -m build.kaikki fetch             # дамп kaikki.org -> data/
uv run python -m build.pack_en_levels fetch     # CSV CEFR-J и Octanove -> data/cefr/
uv run python -m build.manifest all             # en-en, en-forms, en-levels -> data/out/packs/ + data/out/manifest.json
uv run python -m serve                          # http://127.0.0.1:8080
curl http://localhost:8080/manifest.json        # в другом терминале
```

`build.manifest all` принимает `--out`, `--dump`, `--cefrj`, `--octanove`, `--version`, `--levels-version`, `--min-zipf`, `--extra-words`. Версии: `en-en` и `en-forms` — версия дампа (`--version` переопределяет), `en-levels` — своя, по умолчанию сегодняшняя дата (`--levels-version`). Автоотсечение `en-en` по размеру — как в `build.pack_en_en`.

`uv run python -m build.manifest manifest [--out ПАПКА]` только переписывает `manifest.json` по пакетам, которые уже лежат в `ПАПКА/packs/`. Id, версия и лицензия берутся из `meta` пакета, размер и sha256 считаются по файлу; имя файла должно быть `<id>-<версия>.sqlite`. Если версий одного id несколько, в манифест идёт новейшая, старые файлы не удаляются.

`serve` (только stdlib): `uv run python -m serve [--dir ПУТЬ] [--port 8080] [--lan]`. По умолчанию слушает `127.0.0.1` и раздаёт `data/out/`; `--lan` — `0.0.0.0` (телефон в той же сети). Отдаёт `GET`/`HEAD`, `Content-Type: application/json` для `.json`, `Content-Length`, `Accept-Ranges: bytes` и один диапазон `Range` (206, `Content-Range`; 416 для невыполнимого) для докачки; несколько диапазонов сразу не поддерживаются (отдаётся весь файл). Каталоги не листаются, выход за корень — 404. Быстрая проверка без сборки: `uv run python -m serve --dir fixtures`.

## Docker

`docker-compose.yml` запускает `python -m serve --lan` на порту 8080. `./data` монтируется в контейнер: туда же пишутся `service.sqlite` (кэш и журнал) и берутся `data/out` и `data/stardict`. Пакеты собираются на хосте, как описано выше; образ их не содержит. Ollama работает на хосте, контейнер ходит к ней по `host.docker.internal:11434`.

Секреты — в `service/.env` (в git не попадает):

```sh
MY_READER_TOKEN=secret
DEEPL_API_KEY=...            # необязательно
```

```sh
cd service
docker compose up -d --build
curl -H "Authorization: Bearer secret" http://localhost:8080/api/v1/health
docker compose logs -f
```

Контейнер подключён к внешней сети `caddy`, она должна существовать до запуска (`docker network create caddy`, если Caddy её ещё не создал). Caddy из той же сети обращается к сервису как `reverse_proxy service:8080`. Порт 8080 по-прежнему открыт на хосте.

Также можно переопределить `OLLAMA_URL`, `OLLAMA_MODEL`, `OLLAMA_PROMPT` и `MY_READER_RATE_LIMIT`.

## Перевод: провайдеры Ollama и DeepL

Пакет `translate/` (пока без HTTP-эндпоинтов: их подключает T-156). Контракт — [../docs/Architecture-service.md](../docs/Architecture-service.md), раздел 5.

Ollama (локальная LLM):

```sh
brew install ollama                 # или приложение с ollama.com
ollama serve                        # если не запущена как приложение
ollama pull hf.co/mradermacher/translategemma-4b-it-GGUF:Q4_K_M   # модель по умолчанию (TranslateGemma 4B)
```

Переменные окружения: `OLLAMA_URL` (по умолчанию `http://localhost:11434`), `OLLAMA_MODEL` (по умолчанию `hf.co/mradermacher/translategemma-4b-it-GGUF:Q4_K_M`), `OLLAMA_PROMPT` (стиль промпта, см. ниже), `DEEPL_API_KEY` (нет ключа - DeepL выключен; ключ `...:fx` - `api-free.deepl.com`).

Проверка по-настоящему (нужна запущенная Ollama; в тестах не вызывается):

```sh
cd service
uv run python -m translate try phrase "gave it up" --sentence "He gave it up after a week."
uv run python -m translate try word bank --sentence "They sat on the bank of the river." --senses "банк" "берег"
uv run python -m translate try phrase "picked it up" --sentence "She picked it up in a month." --context "Maria moved to Madrid. She picked it up in a month."
uv run python -m translate eval     # прогон fixtures/translate/cases.json, печатает долю совпадений
```

`try` и `eval` ищут статьи в словарях сервиса и кладут их в промпт (корень пакетов — `--dir`, по умолчанию `data/out`; StarDict — `MY_READER_STARDICT_DIR`). `--no-dicts` — без словарей, чтобы сравнить качество. `try --context` и поле `context` у случаев в `cases.json` передают отрывок вокруг предложения. `--url`, `--model`, `--dir` и `--no-dicts` пишутся до подкоманды и переопределяют переменные. При смене промпта увеличить `PROMPT_VERSION` в `translate/prompts.py`: он входит в ключ кэша.

## Онлайн-API

`python -m serve` кроме пакетов отвечает на `/api/v1/*` (JSON, UTF-8) на том же порту. Контракт — [../docs/Architecture-service.md](../docs/Architecture-service.md), раздел 5. Маршруты: `GET /api/v1/health` (`ollama` — `available()`, `deepl` — задан ли ключ, `dicts` — что загружено), `POST /api/v1/phrase`, `POST /api/v1/word` (код — `serve/translate_api.py`). Фраза: Ollama, при сбое DeepL; слово — только Ollama. Все упали по таймауту — `504 provider_timeout`, иначе `502 provider_error`; провайдер и код сбоя пишутся в лог процесса (`warning`) без текстов. Поля: `text` до 500, `sentence` до 1000, `context` до 2000, `word`/`lemma` до 100, `senses` до 30 по 300 — длиннее `413 too_long`, нет поля или неверный `mode` — `400 bad_request`. Провайдеры настраиваются при старте из `OLLAMA_URL`, `OLLAMA_MODEL`, `DEEPL_API_KEY`.

`context` (необязательно, у фразы и слова) — отрывок вокруг `sentence`, чтобы модель поняла местоимения и реплики в диалоге; пустой — как нет. В промпте Ollama — строка `Context:` перед `Sentence:` (без `context` промпт прежний), DeepL получает его в своё поле `context` вместо `sentence`, ключ кэша его включает (пробелы схлопнуты).

```sh
curl -H "Authorization: Bearer secret" -H "Content-Type: application/json" \
  -d '{"text": "picked it up", "sentence": "She picked it up in a month.", "context": "Maria moved to Madrid without a word of Spanish. She picked it up in a month. Now she works there as a translator.", "mode": "en-ru"}' \
  http://localhost:8080/api/v1/phrase
```

Кэш — таблица `translate_cache` в `data/service.sqlite` (`serve/cache.py`): только удачные ответы, ключ включает `PROMPT_VERSION` и модель (DeepL — `deepl`), у Ollama — ещё стиль промпта; ответ из кэша — `cached: true`, провайдеры не вызываются, слот лимита возвращается. Очистка: `uv run python -m serve cache clear [--db ПУТЬ]`.

Переменные окружения (читаются при старте):

- `MY_READER_TOKEN` - токен. Не задан: все `/api/v1/*` отвечают `503 api_disabled` (при старте об этом пишется в консоль). Пакеты токена не требуют.
- `MY_READER_RATE_LIMIT` - запросов в минуту, по умолчанию 60; сверх - `429 rate_limit`. Ответ из кэша (`Reply(cached=True)`) в лимит не считается.

```sh
MY_READER_TOKEN=secret uv run python -m serve --lan
curl -H "Authorization: Bearer secret" http://localhost:8080/api/v1/health
# {"ok": true, "providers": {"ollama": false, "deepl": false}, "dicts": {"en_en": false, "stardict": []}}
```

Ошибки: `401 bad_token`, `404 not_found`, `400 bad_request` (не JSON), `413 too_long` (тело больше 64 КБ), `500 internal` (стек в логе процесса). Маршруты - таблица `ROUTES` в `serve/api.py`: `(метод, путь) -> f(body: dict) -> (status, dict)` или `Reply(status, body, provider, cached)`.

Журнал запросов - `data/service.sqlite` (`--db ПУТЬ`), таблица `request_log`: время, путь, код, провайдер, из кэша, длительность в мс. Тел запросов и токена в нём нет. Сводка по дням и путям: `uv run python -m serve stats [--db ПУТЬ]`.

### Стиль промпта Ollama (`OLLAMA_PROMPT`)

Модели TranslateGemma обучены на одном шаблоне и на промпт `chat` (системный промпт, контекст, словари, ответ в JSON) отвечают хуже. Для них есть отдельный стиль:

```sh
OLLAMA_PROMPT=translategemma MY_READER_TOKEN=secret uv run python -m serve --lan
uv run python -m translate --prompt translategemma try phrase "gave it up"   # флаг важнее OLLAMA_PROMPT
```

- `chat` (по умолчанию, и при пустой переменной) — промпты из 5.3 и 5.6, всё как раньше.
- `translategemma` — одно сообщение `user` по шаблону из карточки модели (`TRANSLATEGEMMA_TEMPLATE` в `translate/prompts.py`), без системного промпта и без `format`; ответ — просто текст перевода (обрезается, кавычки по краям снимаются; пустой — `bad_response`).
- Другое значение — сервис и `translate` не запускаются и пишут, какие значения можно.
- `health` отдаёт текущий стиль в поле `prompt`. Стиль входит в ключ кэша Ollama: при переключении старые ответы не подмешиваются.

Что теряется в режиме `translategemma`:

- **Контекст**: `sentence` и `context` модель не получает, переводится только `text` (фраза) или `word` (слово), поэтому многозначные слова и местоимения переводятся хуже.
- **Словари**: статьи en-en и StarDict не ищутся и не попадают в промпт; отпечаток словарей не входит в ключ кэша.
- **Пояснения**: `note` и `base` всегда `null`. `sense` — индекс первого значения из `senses`, в котором встречается перевод (без учёта регистра), иначе `null`.
- **Слово `en-en`**: тот же шаблон с целевым английским («English (en) to English (en)… into English»); модель отвечает английским толкованием, `sense` подбирается так же.

## Словари на сервисе

Пакет `dicts/` (T-164): сервис сам ищет слово или фразу в словарях, и кладёт найденное в промпт Ollama (T-165, Architecture-service.md, 5.6). `python -m serve` загружает словари один раз при старте (корень — `--dir`) и пишет в консоль, сколько их и статей. Промпт: разделы «Wiktionary (English)» и «StarDict EN-RU: <имя>» без номеров, до 20 значений по 300 символов, всего до 4000 (первым режется StarDict); DeepL словари не получает. `PROMPT_VERSION` = `3` (T-166: `context`), у Ollama `num_ctx` = 8192. Ключ кэша Ollama включает отпечаток словарей (ключ DeepL — нет).

- **en-en и en-forms** — новейшие `packs/en-en-*.sqlite` и `packs/en-forms-*.sqlite` из корня раздачи (`data/out/`), открываются только на чтение. Нет пакета — словарь выключен без ошибок.
- **StarDict EN-RU** — каталог `MY_READER_STARDICT_DIR` (по умолчанию `data/stardict/`). Один словарь — один подкаталог с `.ifo`, `.idx` (или `.idx.gz`) и `.dict` (или `.dict.dz`), например `data/stardict/mueller7/mueller7.ifo`. Это те же словари, что импортированы в приложение. `.syn` не читается. Файлы читаются в память при старте сервиса: после замены словаря сервис нужно перезапустить. Битый словарь пропускается с `warning` в логе, остальные работают.
- HTML и разметка StarDict (`h`, `x`, `g`, `m`) снимаются, статья делится на значения по строкам.
- Что загружено — в `health`: `"dicts": {"en_en": bool, "stardict": ["<bookname из .ifo>", …]}` . Отпечаток словарей для ключа кэша — версия en-en и имена и размеры файлов StarDict.

Мини-словари для тестов (`fixtures/stardict/`) пересоздаются командой `uv run python -m dicts.fixtures`; тест проверяет, что результат совпадает байт в байт.
