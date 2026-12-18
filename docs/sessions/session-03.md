# Session 03 — Cloud Networking & Database

**Status:** ✅ done · **PR:** _TBD_

## Ціль сесії

Побудувати безпечний network path і підключити Backend до managed PostgreSQL.

**Gate:** Backend працює з managed PostgreSQL через обґрунтований security path.

## Прийняті рішення

| Питання | Рішення | Обґрунтування |
|---|---|---|
| Managed DB | **RDS PostgreSQL 16**, `db.t4g.micro`, 20 GiB gp3, single-AZ, encrypted | Та сама major-версія, що локально (docker-compose `16.4`). Найменший Graviton-клас; Multi-AZ — для prod |
| Мережа DB | Private DB subnets, `publicly_accessible = false`, `db-sg` ← 5432 тільки від SG-клієнтів | Немає public IP і маршруту з Internet; firewall за identity (SG), а не за IP |
| Пароль | `manage_master_user_password = true` → RDS сам генерує пароль і зберігає в **Secrets Manager** | Пароля немає в code, tfvars **і в Terraform state**; можлива rotation |
| `POSTGRES_URL` | Збирається під час запуску: host/port/db/user з `terraform output`, password — з Secrets Manager (`infra/scripts/with-rds-env.sh`) | Секрет живе тільки в env процесу, не у файлах; код app не змінювався |
| TLS | `sslmode=require` | RDS PostgreSQL 15+ має `rds.force_ssl=1`: без TLS з'єднання відхиляється |
| Як дістатися до private DB до Session 04 | **SSM port forwarding** через тимчасовий `t4g.nano` у public subnet, у SG немає **жодного inbound rule** | Без SSH і відкритих портів; доступ — через IAM, сесії в CloudTrail. EC2 Instance Connect Endpoint відкинуто: AWS обмежує його порти 22/3389 |
| Вартість | Перемикачі `enable_database`, `enable_db_tunnel` (default `false`) | Платні ресурси живуть лише на час сесії, skeleton вони не чіпають |
| Lifecycle dev DB | `skip_final_snapshot`, без `deletion_protection` (у prod — навпаки, через `var.environment`) | Дані dev відтворюються командами `db:migrate` + `db:seed` |

## Що створено в AWS (`eu-central-1`)

`enable_database=true enable_db_tunnel=true` → **9 resources** (≈ $0.03/h разом).

| Ресурс | ID / назва | Примітки |
|---|---|---|
| RDS PostgreSQL | `devops-app-dev-postgres` (`db-HJ2W7EEZVYVLFQ2PT22IUDCKVY`) | 16.13, `eu-central-1a`, private IP `10.0.20.33`, створювався 8 хв 11 с |
| Secret (managed by RDS) | `rds!db-48f57fee-…` | JSON `{username, password}`; ARN = `terraform output db_master_secret_arn` |
| Tunnel host | `i-0ddefb84fd684d81c` (`t4g.nano`, AL2023 arm64) | public subnet 1a, private IP `10.0.0.146`, IMDSv2 only |
| `db-tunnel-sg` | `sg-07732a056ac52d1f0` | inbound: нічого; egress: 443 → `0.0.0.0/0`, 5432 → `db-sg` |
| Rule у `db-sg` | `sgr-03b4964f81efdc2c5` | 5432 від `db-tunnel-sg` (тимчасовий другий consumer) |
| IAM | role `devops-app-dev-db-tunnel-role` + instance profile | тільки `AmazonSSMManagedInstanceCore`, без доступу до secrets/RDS API |

## Що змінено в репозиторії

| Файл | Що |
|---|---|
| [`infra/variables.tf`](../../infra/variables.tf) | Перемикачі `enable_database` / `enable_db_tunnel` (з cross-variable validation), параметри DB |
| [`infra/database.tf`](../../infra/database.tf) | `aws_db_instance` (`count` від перемикача) |
| [`infra/db-tunnel.tf`](../../infra/db-tunnel.tf) | Tunnel host, IAM, `db-tunnel-sg`, rule у `db-sg` |
| [`infra/outputs.tf`](../../infra/outputs.tf) | `db_address`, `db_port`, `db_name`, `db_username`, `db_master_secret_arn`, `db_tunnel_instance_id` |
| [`infra/scripts/db-tunnel.sh`](../../infra/scripts/db-tunnel.sh) | `localhost:15432 → RDS:5432` через SSM |
| [`infra/scripts/with-rds-env.sh`](../../infra/scripts/with-rds-env.sh) | Запускає команду з `POSTGRES_URL` з Secrets Manager |
| [`docs/architecture.md`](../architecture.md) | §3a: network diagram as built, таблиця шляхів, DB config source |
| [`infra/README.md`](../../infra/README.md) | Workflow платних ресурсів, вартість, DB troubleshooting по шарах |
| [`pnpm-workspace.yaml`](../../pnpm-workspace.yaml) | `allowBuilds` для esbuild, sharp, `@tailwindcss/oxide` (pnpm 12 блокує install scripts за замовчуванням) |

## Evidence

**Backend → RDS:** через тунель `pnpm db:migrate` (схема), `pnpm db:seed` (user + team), `pnpm dev` → логін `test@test.com` → dashboard працює.

Перевірочний запит з правильними credentials:

```
version: PostgreSQL 16.13 on aarch64-unknown-linux-gnu
users: 1, teams: 1
inet_server_addr(): 10.0.20.33     ← private DB subnet
ssl: true
```

**Класифікація збоїв — кожен шар дає свій симптом:**

| Тест | Результат | Шар |
|---|---|---|
| `dig +short <db_address>` з laptop | `10.0.20.33` | DNS працює, але віддає **приватну** IP |
| `nc -vz <db_address> 5432` з laptop (Internet) | `Operation timed out` через 5 с | **Route**: до `10.0.0.0/16` немає маршруту з Internet → тиша |
| Через тунель, password `wrong` | `28P01 password authentication failed` за 0.3 с | **Credentials**: мережа і TLS працюють, відмовила автентифікація |
| Через тунель, `sslmode=disable` | `28000 no pg_hba.conf entry for host "10.0.0.146" … no encryption` | **TLS**-політика сервера |
| Tunnel host без egress 443 (випадково, див. нижче) | агент SSM не `Online`, без помилок | **Firewall (SG egress)** → тиша |

## Що пішло не так (lessons learned)

1. **`terraform validate` ≠ AWS API validation.** Опис SG rule містив `->`; AWS дозволяє в descriptions лише `a-zA-Z0-9. _-:/()#,@[]+=&;{}!$*`. Apply створив 8 з 9 ресурсів і впав на правилі. Terraform записав створене в state, тому повторний `plan` показав `1 to add`, а не все заново.
2. **Firewall-проблема виглядає як «тиша».** Без egress 443 SSM agent не реєструвався і нічого не писав у помилки. Діагностика: порівняти очікувані правила з реальними (`describe-security-group-rules`) і state.
3. **Config-помилка ≠ мережева.** `db:seed` впав миттєво з `Neither apiKey nor config.authenticator provided`: `lib/payments/stripe.ts` створює Stripe-клієнт під час імпорту. До DB справа не дійшла. Для перевірки використано `STRIPE_SECRET_KEY=sk_test_placeholder`.
4. **pnpm 12** не запускає install scripts залежностей без явного `allowBuilds` (supply-chain захист).

## Відповіді на self-check

1. **Які layers ви перевіряєте при DB timeout і в якому порядку?**
   Знизу вгору, від «чи взагалі є шлях» до «чи пускають»: **DNS** (`dig` → чи резолвиться і в яку IP: приватна з laptop означає, що звідси не дістанешся) → **route** (чи клієнт у тій самій VPC / є маршрут: route table subnet-у) → **firewall** (SG: inbound 5432 у `db-sg` від SG клієнта, egress у клієнта; NACL) → **port / стан instance** (`available`, правильний порт). Timeout — майже завжди route або firewall: пакети мовчки губляться. Credentials на timeout не впливають ніколи.
2. **Чим network failure відрізняється від authentication failure?**
   Network failure — **ніхто не відповів**: timeout (SG/route відкидають пакети) або `ECONNREFUSED` (хост є, порт не слухає), `ENOTFOUND` (DNS). Authentication failure — **сервер відповів**, швидко і зі змістовною помилкою PostgreSQL (`28P01 password authentication failed`): значить DNS, route, firewall, port і TLS уже працюють. Тобто якщо бачиш «password failed», мережу перевіряти не треба, і навпаки: при timeout міняти пароль безглуздо.
3. **Хто реально має бути consumer бази даних у цій architecture?**
   Тільки **Backend** — Next.js у ECS (`app-sg`). Браузер, ALB і Internet — ні. Developer laptop — тільки тимчасово, через контрольований admin path (SSM tunnel, `db-tunnel-sg`), який існує лише під час сесії, для migrations/seed до появи ECS. У Session 04 migrations переїдуть у cloud (one-off ECS task), і tunnel стане непотрібним.

## Відкрите / наступні кроки

- **Session 04:** ECS task отримує credentials з Secrets Manager (secret JSON має лише `username`/`password` → task definition `secrets` + збирання `POSTGRES_URL` в entrypoint або окремі env vars); private app subnets потребують шляху до ECR/Secrets Manager/CloudWatch (NAT або VPC endpoints).
- Migrations у cloud замість laptop.
- `tsx` не в `devDependencies` (`db:seed` / `db:setup` тягнуть його через `npx`).
- Stripe-клієнт створюється під час імпорту → app не стартує без `STRIPE_SECRET_KEY`; для cloud потрібен або test key у Secrets Manager, або lazy init.
