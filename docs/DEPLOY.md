# Развертывание и раздача списков (GitHub Pages)

Инструкция описывает процесс публикации файлов `list.json` и `list.json.sig` в ветку `gh-pages` для раздачи мобильному приложению в соответствии с разделом 4.4 [SPEC.md](file:///d:/Reprutator/docs/SPEC.md#L58-L63).

---

## 1. Настройки хостинга (CORS, .nojekyll, MIME-типы)

### Нужен ли файл `.nojekyll`?
**Да, обязательно.**
* По умолчанию GitHub Pages запускает обработчик Jekyll для каждого коммита.
* Пустой файл `.nojekyll` в корне ветки `gh-pages` полностью отключает обработку Jekyll.
* Это гарантирует:
  1. Прямую раздачу статических файлов «как есть» без попыток трансформации.
  2. Быструю публикацию (считанные секунды вместо времени ожидания сборки Jekyll).
  3. Корректную отдачу любых файлов без исключения или фильтрации (включая файлы подписи `.sig`).

### Нужна ли специальная настройка CORS?
**Нет, спецнастройки не требуются.**
* GitHub Pages по умолчанию возвращает заголовок `Access-Control-Allow-Origin: *` для статических файлов.
* Кроме того, мобильное приложение на Flutter (Dart `HttpClient` / TDLib на Android) работает нативно и не ограничено политикой браузерного CORS (Same-Origin Policy).

### MIME-типы и протокол
* `list.json` автоматически отдаётся серверами GitHub с заголовком `Content-Type: application/json; charset=utf-8`.
* `list.json.sig` отдаётся как `application/octet-stream` (или `text/plain`), что подходит для побайтового скачивания приложением.
* Всегда используется **HTTPS** (валидный SSL-сертификат от GitHub).

---

## 2. Разовая первоначальная настройка в GitHub

1. Откройте репозиторий на GitHub в браузере.
2. Перейдите в **Settings** → **Pages**.
3. В секции **Build and deployment**:
   * **Source**: выберите `Deploy from a branch`.
   * **Branch**: выберите `gh-pages`, каталог `/ (root)`.
   * Нажмите **Save**.
4. Убедитесь, что активна опция **Enforce HTTPS**.

---

## 3. Регламент сборки и публикации

Вся генерация и подпись данных происходят строго локально на ПК разработчика.

### Шаг 1. Локальная сборка и подпись

```bash
# 1. Формирование list.json из кэша SQLite и manual.json
python scripts/build.py

# 2. Подпись файла приватным ключом Ed25519
python scripts/sign.py --key scripts/release_ed25519.key
```

На выходе в корне проекта создаются:
* `list.json` — структурированный список;
* `list.json.sig` — цифровая подпись Base64.

---

### Шаг 2. Публикация в ветку `gh-pages`

Ветка `gh-pages` должна содержать **только** публичные файлы дистрибуции (`list.json`, `list.json.sig`, `.nojekyll`) и не должна содержать исходный код, историю `main` или служебные файлы.

#### Рекомендуемый способ: через `git worktree`
Этот способ не переключает рабочую ветку `main` и исключает случайный коммит лишних файлов.

1. **Создание отдельной папки публикации (выполняется 1 раз):**
   ```bash
   git worktree add gh-pages gh-pages
   # если ветки gh-pages ещё нет в удаленном репозитории:
   # git worktree add --orphan -B gh-pages gh-pages
   ```

2. **Копирование файлов и публикация при каждом обновлении:**
   ```bash
   # Скопировать файлы в рабочую копию gh-pages
   cp list.json gh-pages/
   cp list.json.sig gh-pages/
   touch gh-pages/.nojekyll

   # Закоммитить и отправить в GitHub
   cd gh-pages
   git add .nojekyll list.json list.json.sig
   git commit -m "Update list.json and signature"
   git push origin gh-pages
   cd ..
   ```

#### Альтернативный способ: через orphan-ветку
Если `git worktree` не используется:
```bash
# Временно переключаемся на чистую ветку
git checkout --orphan gh-pages-temp
git rm -rf .

# Оставляем только нужные файлы
git add -f list.json list.json.sig
touch .nojekyll && git add .nojekyll

git commit -m "Deploy list.json"
git push origin gh-pages-temp:gh-pages --force

# Возвращаемся в main
git checkout main
git branch -D gh-pages-temp
```

---

## 4. Проверка доступности по прямой ссылке

После пуша файлы будут доступны по постоянным прямым адресам:

* Список: `https://<organization-or-username>.github.io/<repository>/list.json`
* Подпись: `https://<organization-or-username>.github.io/<repository>/list.json.sig`

Проверка через `curl`:
```bash
# Проверка HTTP 200, Content-Type и CORS
curl -I https://<organization-or-username>.github.io/<repository>/list.json
```

Ожидаемые заголовки в ответе:
* `HTTP/2 200`
* `content-type: application/json; charset=utf-8`
* `access-control-allow-origin: *`

---

## 5. Требования безопасности

> [!CAUTION]
> Ветка `gh-pages` является публичной. Ни при каких обстоятельствах не отправляйте в неё:
> * Приватный ключ `release_ed25519.key`;
> * Файлы сессий Telegram (`*.session`);
> * Файлы переменных окружения (`.env`);
> * Локальную базу кэша `cache.db`.
