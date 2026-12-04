# devops-app

Навчальний DevOps-проєкт: 3-tier application **Frontend → Backend → PostgreSQL**, який крок за кроком отримує infrastructure as code, CI/CD, deployment в AWS, load testing та observability.

Application — це [Next.js SaaS Starter](https://github.com/nextjs/saas-starter) (MIT License, див. [LICENSE](LICENSE)). Програмування не є метою проєкту — application потрібен як реальний об'єкт для DevOps-практики.

## Architecture (коротко)

```
User ──HTTPS──▶ ALB (public) ──▶ Next.js container (private)  ──▶ RDS PostgreSQL (private)
                                   Frontend + Backend / API
```

- **Frontend** — Next.js pages / React UI (`app/`, `components/`)
- **Backend / API** — Route Handlers (`app/api/*`), Server Actions, auth (`lib/auth`, `middleware.ts`)
- **Database** — PostgreSQL через Drizzle ORM (`lib/db`)

Детально: [docs/architecture.md](docs/architecture.md)

| | Choice |
|---|---|
| Cloud | AWS (`eu-central-1`) |
| Git / CI/CD | GitHub / GitHub Actions |
| IaC | Terraform |
| Runtime | ECS Fargate *(planned)* |
| Database | Amazon RDS for PostgreSQL *(planned)* |

## Локальний запуск

### Вимоги

- Node.js 20+ і [pnpm](https://pnpm.io/installation)
- Docker (для локальної PostgreSQL)

### Кроки

```bash
# 1. Залежності
pnpm install

# 2. Локальна PostgreSQL у Docker (порт 54322)
docker compose up -d

# 3. Environment variables
cp .env.example .env
# згенеруйте AUTH_SECRET і вставте в .env:
openssl rand -base64 32

# 4. Схема БД і тестові дані
pnpm db:migrate
pnpm db:seed

# 5. Dev server
pnpm dev
```

Відкрийте http://localhost:3000. Тестовий користувач після `db:seed`: `test@test.com` / `admin123`.

Stripe для локального запуску не обов'язковий: без реальних ключів не працюватиме лише checkout на `/pricing`. Якщо потрібен — візьміть test keys з https://dashboard.stripe.com/test/apikeys і запустіть `stripe listen --forward-to localhost:3000/api/stripe/webhook`.

### Зупинити / очистити

```bash
docker compose down        # зупинити БД (дані зберігаються у volume)
docker compose down -v     # зупинити й видалити дані
```

## Repository structure

```
app/, components/, lib/   application source code
lib/db/migrations/        SQL migrations (Drizzle)
docs/                     architecture, backlog, ownership
docker-compose.yml        local PostgreSQL (тільки для розробки)
.env.example              список env variables без секретів
infra/                    Terraform для AWS (див. infra/README.md)
.github/                  PR template, CI/CD workflows (planned)
```

## Git workflow

- `main` — завжди робочий стан. Прямі commits у `main` не робимо.
- Кожна зміна — окрема гілка (`session-01/kickoff`, `feat/...`, `fix/...`, `infra/...`) → Pull Request → review → merge.
- PR заповнюється за шаблоном [.github/pull_request_template.md](.github/pull_request_template.md).
- Releases позначаються git tags (`v0.1.0`, ...).

## Project docs

- [docs/architecture.md](docs/architecture.md) — architecture, public/private boundaries, secrets
- [docs/backlog.md](docs/backlog.md) — backlog по сесіях
- [docs/ownership.md](docs/ownership.md) — Owner / Reviewer matrix
- [docs/sessions/](docs/sessions/) — звіти по кожній сесії курсу

## Secrets

`.env` ігнорується Git. У repository є лише `.env.example` з placeholder-значеннями. Реальні secrets у cloud зберігаються в AWS Secrets Manager.
