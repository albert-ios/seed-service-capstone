# Runbook

Выполняйте команды из каталога проекта на хосте выката. На этом хосте должен быть настроен `.env` с уникальным паролем базы. Команды проверки используют локальный адрес по умолчанию. При смене `APP_PORT` укажите новый порт в `BASE_URL`.

## Первый выкат

Укажите путь к своему пакету. Если пакет приватный, войдите в GHCR перед скачиванием образов.

```bash
IMAGE=ghcr.io/owner/repo
BASE_URL=http://127.0.0.1:8000
export APP_IMAGE="$IMAGE:v1.2.0"

docker compose pull app db &&
  docker compose up -d --no-build --pull never --wait --wait-timeout 120 &&
  curl -fsS "$BASE_URL/health" &&
  curl -fsS "$BASE_URL/ready" &&
  curl -fsS "$BASE_URL/version"
```

Ожидаемая версия — `1.2.0`. Для доступа снаружи направьте HTTPS-прокси на локальный порт и ограничьте внешний доступ к `/metrics`.

## Обновление

Проверьте текущую версию командой `curl -fsS "$BASE_URL/version"` и сохраните её тег для отката.

```bash
export APP_IMAGE="$IMAGE:v1.2.1"
docker compose pull app &&
  docker compose up -d --no-deps --no-build --pull never --wait --wait-timeout 120 app &&
  curl -fsS "$BASE_URL/ready" &&
  curl -fsS "$BASE_URL/version"
```

Ожидаемая версия — `1.2.1`. Если готовность не восстановилась или версия отличается, выполните откат.

## Откат

```bash
export APP_IMAGE="$IMAGE:v1.2.0"
if ! docker image inspect "$APP_IMAGE" >/dev/null 2>&1; then
  docker compose pull app
fi
docker compose up -d --no-deps --no-build --pull never --wait --wait-timeout 120 app &&
  curl -fsS "$BASE_URL/health" &&
  curl -fsS "$BASE_URL/ready" &&
  curl -fsS "$BASE_URL/version"
```

После отката ожидается `1.2.0`. Флаг `--no-deps` оставляет PostgreSQL запущенным. Команда `docker compose down -v` удаляет том с данными, для выката и отката она не нужна.

## Сервис не отвечает

```bash
curl -i --max-time 10 "$BASE_URL/health"
curl -i --max-time 10 "$BASE_URL/ready"
docker compose ps
docker compose logs --tail=80 app db
docker compose exec -T db pg_isready -h 127.0.0.1 -U appuser -d appdb
```

- Если `/health` возвращает 200, а `/ready` — 503, проверьте PostgreSQL, его логи и конфигурацию подключения.
- Если ошибка появилась после релиза, верните предыдущий рабочий тег.
- Если сбой сохраняется 15 минут, передайте владельцу сервиса время отказа, текущую версию, вывод `docker compose ps` и логи без секретов.
