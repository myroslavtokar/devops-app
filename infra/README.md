# infra/ — Infrastructure as Code (Terraform, AWS)

Уся cloud infrastructure проєкту описана тут. Console AWS використовується тільки щоб **дивитися**, а не щоб змінювати: джерело істини — цей код.

## Структура

```
infra/
├── bootstrap/          # S3 bucket для Terraform state (apply один раз, local state)
│   └── main.tf
├── versions.tf         # версії Terraform і AWS provider
├── backend.tf          # де зберігається state (S3 + lock)
├── backend.hcl.example # назва bucket (копіюється в backend.hcl, який не комітиться)
├── providers.tf        # AWS provider, region, default tags
├── variables.tf        # усе, що конфігурується (region, CIDR, порти, ...)
├── main.tf             # locals: name prefix, список AZ
├── network.tf          # VPC, subnets (public / private app / private db), route tables
├── security.tf         # security groups: alb -> app -> db
├── runtime.tf          # ECR repository, ECS cluster, CloudWatch log group
├── database.tf         # DB subnet group + RDS PostgreSQL (enable_database)
├── db-tunnel.tf        # тимчасовий SSM tunnel host до RDS (enable_db_tunnel)
├── scripts/            # db-tunnel.sh, with-rds-env.sh
├── outputs.tf          # корисні значення: subnet IDs, SG IDs, ECR URL, ...
└── .terraform.lock.hcl # точні версії providers (комітиться)
```

Файли поділені **за призначенням**, а не за типом ресурсу. Terraform читає всі `*.tf` у папці як одну конфігурацію, тому порядок файлів не важливий.

## Що створюється зараз (Session 02 — skeleton)

| Шар | Ресурси | Вартість |
|---|---|---|
| Network | VPC `10.0.0.0/16`, 6 subnets у 2 AZ, Internet Gateway, 3 route tables | $0 |
| Security | `alb-sg`, `app-sg`, `db-sg` + правила між ними | $0 |
| Runtime skeleton | ECR repository, ECS cluster (Fargate), CloudWatch log group | ~$0 (центи за images) |
| DB skeleton | DB subnet group | $0 |
| State | S3 bucket (bootstrap) | центи |

Платні ресурси (NAT Gateway, RDS, ALB, ECS tasks) свідомо **не** створюються до сесій, де вони потрібні.

```
VPC 10.0.0.0/16
├─ public       10.0.0.0/24   10.0.1.0/24    route 0.0.0.0/0 -> IGW
├─ private-app  10.0.10.0/24  10.0.11.0/24   no Internet route (NAT — Session 04)
└─ private-db   10.0.20.0/24  10.0.21.0/24   local only
```

## Передумови (один раз)

1. **AWS account.** Root user — тільки для білінгу; увімкніть на ньому MFA.
2. **IAM user для роботи**: IAM → Users → Create user → policy `AdministratorAccess` (для навчального акаунту) → Security credentials → Create access key (CLI).
3. **AWS CLI**: `brew install awscli`, потім `aws configure` (access key, secret key, region `eu-central-1`). Ключі зберігаються в `~/.aws/credentials`, не в repository.
4. Перевірка: `aws sts get-caller-identity` — має показати ваш IAM user.
5. **Рекомендовано:** Billing → Budgets → monthly budget $10 з email alert.

## Перший запуск

```bash
# 1. State bucket (один раз)
cd infra/bootstrap
terraform init
terraform plan          # прочитайте: має бути 4 to add
terraform apply
terraform output state_bucket

# 2. Основна інфраструктура
cd ..
cp backend.hcl.example backend.hcl   # вставте назву bucket з кроку 1
terraform init -backend-config=backend.hcl
terraform validate
terraform plan -out=tfplan           # прочитайте план перед apply
terraform apply tfplan
terraform output
```

## Щоденний workflow

| Команда | Що робить | Змінює cloud? |
|---|---|---|
| `terraform fmt -recursive` | форматує код | ні |
| `terraform validate` | перевіряє синтаксис і посилання | ні |
| `terraform plan -out=tfplan` | порівнює code ↔ state ↔ реальний cloud, показує diff | ні |
| `terraform apply tfplan` | виконує **саме той** план, який ви прочитали | **так** |
| `terraform destroy` | видаляє все, що в state | **так** |

`plan -out` + `apply tfplan` гарантує, що застосується саме те, що ви бачили, а не новий план, який міг змінитися між командами.

### Як читати plan

```
  + create                       новий ресурс
  ~ update in-place              зміна без перестворення (безпечно)
-/+ destroy and then create      REPLACEMENT — ресурс видаляється і створюється заново
  - destroy                      видалення
```

Рядок `# forces replacement` пояснює, яке поле спричинило replacement. Перед кожним apply дивіться на підсумок `Plan: X to add, Y to change, Z to destroy`: **несподіване `destroy` — привід зупинитися**.

## Платні ресурси: database (Session 03)

Платне вмикається перемикачами і живе тільки на час робочої сесії. Skeleton вони не чіпають.

| Variable | Що створює | ≈ Вартість |
|---|---|---|
| `enable_database` | RDS PostgreSQL 16, `db.t4g.micro`, 20 GiB gp3, single-AZ + secret у Secrets Manager | ~$0.02/h + storage ~$2.3/міс (поки існує) + secret $0.40/міс |
| `enable_db_tunnel` | EC2 `t4g.nano` + public IPv4, IAM role, `db-tunnel-sg`, rule у `db-sg` | ~$0.01/h |

Сесія ~3 години ≈ **$0.10–0.15**. Не забудьте вимкнути.

```bash
# Увімкнути (RDS створюється ~5–10 хв)
terraform plan -out=tfplan -var enable_database=true -var enable_db_tunnel=true
terraform apply tfplan

# Термінал 1: tunnel  localhost:15432 -> RDS:5432
brew install --cask session-manager-plugin   # один раз
infra/scripts/db-tunnel.sh

# Термінал 2: app з POSTGRES_URL з Secrets Manager (пароль не пишеться у файли)
infra/scripts/with-rds-env.sh pnpm db:migrate
infra/scripts/with-rds-env.sh pnpm db:seed
infra/scripts/with-rds-env.sh pnpm dev

# Вимкнути (дані dev-бази видаляються: skip_final_snapshot у dev)
terraform plan -out=tfplan        # очікується: N to destroy — тільки RDS/tunnel ресурси
terraform apply tfplan
```

**Важливо:** якщо ресурси увімкнені, кожен наступний `plan` теж має отримати `-var enable_database=true ...`, інакше Terraform запропонує їх видалити.

## DB troubleshooting: шари по черзі

Timeout і «password authentication failed» — це **різні** проблеми з різних шарів.

| # | Шар | Перевірка | Симптом, якщо зламано |
|---|---|---|---|
| 1 | DNS | `dig +short $(terraform output -raw db_address)` → `10.0.20.x/21.x` | `getaddrinfo ENOTFOUND` |
| 2 | Route | клієнт у VPC? з laptop приватна IP недосяжна | **timeout** |
| 3 | Firewall (SG) | `db-sg` має inbound 5432 від SG клієнта | **timeout** (SG мовчки відкидає пакети) |
| 4 | Port / процес | порт 5432, instance `available` | `ECONNREFUSED` (швидка відмова) |
| 5 | TLS | `sslmode=require` | `no pg_hba.conf entry ... no encryption` |
| 6 | Credentials | user/password з secret, правильна DB | `password authentication failed` — мережа **працює** |

Правило: **timeout = мережа (2–3), швидка помилка = хтось відповів (4–6)**. Пароль не може спричинити timeout.

## Configuration vs state vs real infrastructure

| | Що це | Де живе |
|---|---|---|
| **Configuration** | що ми *хочемо* мати | `*.tf` у Git |
| **State** | що Terraform *думає*, що створив (IDs, атрибути) | S3: `devops-app/terraform.tfstate` |
| **Real infrastructure** | що *реально* є в AWS | AWS |

`plan` спершу оновлює state з реального AWS (refresh), а потім порівнює з configuration.

- **Втратити state** = Terraform «забуває» свої ресурси. Наступний `apply` спробує створити все заново (конфлікти імен, дублікати). Тому state у S3 з versioning і `prevent_destroy`.
- **State може містити secrets** → bucket зашифрований і закритий від public access, state не комітиться в Git. Пароль RDS туди не потрапляє (`manage_master_user_password`).
- **Lock** (`use_lockfile = true`) — під час `apply` у S3 лежить `.tflock`; другий `apply` чекає/падає, а не псує state.

## Drift — вправа

Drift = реальна infrastructure відрізняється від configuration через ручну зміну.

1. AWS Console → VPC → Security groups → `devops-app-dev-app-sg` → Tags → додайте тег `Owner = manual`.
2. `terraform plan` → Terraform покаже `~ update in-place` і видалення цього тегу: він поверне ресурс до стану з code.
3. Варіанти: `terraform apply` (code перемагає) або перенести зміну в code, якщо вона правильна.

Висновок: ручна зміна в console живе лише до наступного `apply`.

## Прибирання

```bash
cd infra && terraform destroy
```

Bootstrap bucket захищений `prevent_destroy` — видаляти state bucket слід лише свідомо, коли проєкт закрито.
