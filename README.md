# Seed Service Capstone

Сервис FastAPI с PostgreSQL. Основа проекта — [seed-service-starter](https://github.com/agkondakov91/seed-service-starter).

## Локальный запуск

Нужны Docker с Compose v2 и свободный порт 8000.

```bash
cp -n .env.example .env
docker compose up --build --wait --wait-timeout 120
curl -fsS http://127.0.0.1:8000/ready
```

| Маршрут | Назначение |
|---|---|
| `/` | Приветствие из конфигурации |
| `/health` | Проверка живости процесса |
| `/ready`, `/db-check` | Проверка PostgreSQL. При сбое возвращает HTTP 503 |
| `/version` | Версия запущенного приложения |
| `/metrics` | Метрики Prometheus |

Конфигурация Compose читается из `.env`. Для запуска Python вне Docker можно передать `DATABASE_URL` и `DATABASE_PASSWORD`. Перед выкатом задайте уникальный `POSTGRES_PASSWORD` в `.env`. База сохраняет данные в томе `pgdata`.

## Проверки и публикация

```bash
uv sync --locked
uv run --locked ruff check .
uv run --locked pytest
```

На каждый push и pull request GitHub Actions выполняет эти проверки и поднимает стек с PostgreSQL. После зелёного CI push в `main` публикует `ghcr.io/<owner>/<repo>:latest`. Тег вида `vX.Y.Z` публикует образ с тем же тегом, если коммит входит в историю `main` и версия совпадает с `pyproject.toml`. Для публикации используется `GITHUB_TOKEN` с правом `packages: write`. Имена в адресе GHCR указываются строчными буквами.

В архиве репозитория подготовлены два тега, `v1.2.0` и `v1.2.1`. При первом размещении отправьте их отдельно после push ветки `main`, дождитесь успешной публикации каждого образа во вкладке Actions.

```bash
git push -u origin main
git push origin v1.2.0
git push origin v1.2.1
```

## Выкат и откат

На отдельном хосте начните с `v1.2.0`, выкатите `v1.2.1` и верните `v1.2.0` по [инструкции дежурного](RUNBOOK.md). Для приватного пакета заранее войдите в GHCR с учётными данными, у которых есть право читать пакет.

Для воспроизводимой демонстрации запустите workflow **Rollout and rollback** во вкладке Actions. Он скачает оба образа из GHCR и последовательно запустит `v1.2.0 → v1.2.1 → v1.2.0` на отдельном стеке. На каждом шаге проверяются `/health`, `/ready` и `/version`. После обновления и отката проверяется контрольная строка в том же PostgreSQL. Результат появится в Summary запуска. Тот же сценарий можно выполнить локально.

```bash
bash scripts/rollback-demo.sh ghcr.io/<owner>/<repo> v1.2.0 v1.2.1
```

Для защиты откройте Actions с зелёным CI, теги образов в Packages и Summary сценария отката. На хосте покажите `/version` и `/ready` до выката, после него и после отката.

При выкатывании пересоздаётся только контейнер приложения. PostgreSQL и его том продолжают работу. Для одного экземпляра приложения возможен короткий перерыв при переключении. Версия `v1.2.1` ограничивает время SQL-запроса проверки готовности. DDL и контракт API при этом не меняются, поэтому старый образ может работать с тем же экземпляром PostgreSQL.
