# Session 02 — Infrastructure as Code

**Status:** ✅ done · **PR:** [#3](https://github.com/myroslavtokar/devops-app/pull/3)

## Ціль сесії

Створити відтворювану базову cloud infrastructure через Terraform.

**Gate:** Base infrastructure створюється IaC; команда може показати plan і пояснити state/drift.

## Прийняті рішення

| Питання | Рішення | Обґрунтування |
|---|---|---|
| IaC tool | **Terraform** (`>= 1.10`), AWS provider `~> 6.0` (lock: 6.74.0) | Vendor-neutral; `plan` показує зміни до `apply` |
| State | **Remote state в S3**, native locking (`use_lockfile`) | State не залежить від ноутбука; CI (Session 05–06) бачитиме той самий state; lock захищає від паралельних `apply` |
| State bucket | Окрема конфігурація `infra/bootstrap` з local state | Bucket має існувати до `terraform init` основної конфігурації |
| Захист state | Versioning, SSE (AES256), public access block, `prevent_destroy` | State можна відновити; у ньому з'являться secrets |
| Назва bucket | Не в Git: partial backend config через `backend.hcl` | Містить AWS account ID |
| Структура коду | Плоска, файли за призначенням (`network.tf`, `security.tf`, ...) | Легко читати; модулі — пізніше, якщо з'являться dev/prod |
| Обсяг skeleton | Тільки безкоштовні ресурси | NAT (~$35/міс), RDS, ALB створюються в сесіях, де вони потрібні |
| Credentials | IAM user `Devops` + `aws configure` (`~/.aws/credentials`) | Root тільки для білінгу; ключі поза repository |

## Що створено в AWS (`eu-central-1`)

`terraform apply`: **31 resources**, вартість ≈ $0.

| Шар | Ресурси | ID |
|---|---|---|
| VPC | `devops-app-dev-vpc` `10.0.0.0/16`, Internet Gateway | `vpc-09150613ccf62894b` |
| Public subnets | `10.0.0.0/24` (1a), `10.0.1.0/24` (1b) → route `0.0.0.0/0` → IGW | `subnet-0525d64ef7dc8b343`, `subnet-023a05560e642e4f3` |
| Private app subnets | `10.0.10.0/24` (1a), `10.0.11.0/24` (1b), без Internet route | `subnet-0e232128272c62473`, `subnet-0b25a0b3fcd05567d` |
| Private DB subnets | `10.0.20.0/24` (1a), `10.0.21.0/24` (1b), тільки `local` | `subnet-0ea9463e476bfc4ac`, `subnet-0c4588e9b89e6783f` |
| Security groups | `alb-sg` ← 80/443 з Internet · `app-sg` ← 3000 тільки з `alb-sg` · `db-sg` ← 5432 тільки з `app-sg` | `sg-0a56de20a9cdcf521`, `sg-0eb70877bb195a9e4`, `sg-0241ee9f8a77fe17c` |
| Runtime skeleton | ECR `devops-app-dev-app` (IMMUTABLE tags, scan on push, keep last 20), ECS cluster `devops-app-dev-cluster`, log group `/ecs/devops-app-dev-app` (14 днів) | — |
| DB skeleton | DB subnet group `devops-app-dev-db-subnets` (private DB subnets) | — |
| State | S3 bucket `devops-app-tfstate-<account-id>` (bootstrap, 4 resources) | — |

## Що створено в репозиторії

| Файл | Призначення |
|---|---|
| [`infra/bootstrap/main.tf`](../../infra/bootstrap/main.tf) | S3 bucket для state |
| [`infra/versions.tf`](../../infra/versions.tf) | Версії Terraform і provider |
| [`infra/backend.tf`](../../infra/backend.tf) + `backend.hcl.example` | S3 backend, lock |
| [`infra/providers.tf`](../../infra/providers.tf) | Region, `default_tags`, список AZ |
| [`infra/variables.tf`](../../infra/variables.tf) | Region, CIDR, AZ count (з validation), порти |
| [`infra/main.tf`](../../infra/main.tf) | `locals`: name prefix, AZ |
| [`infra/network.tf`](../../infra/network.tf) | VPC, subnets, route tables |
| [`infra/security.tf`](../../infra/security.tf) | Security groups і rules |
| [`infra/runtime.tf`](../../infra/runtime.tf) | ECR, ECS cluster, log group |
| [`infra/database.tf`](../../infra/database.tf) | DB subnet group |
| [`infra/outputs.tf`](../../infra/outputs.tf) | IDs, ECR URL тощо |
| [`infra/README.md`](../../infra/README.md) | Workflow, читання plan, state vs drift |
| `.gitignore` | `.terraform/`, `*.tfstate*`, `*.tfvars`, `backend.hcl` |
| `.claude/settings.json` | AI-асистенту заборонено читати `.env`, `backend.hcl`, `~/.aws` |

## Workflow, який використовувався

```bash
terraform fmt -recursive && terraform validate
terraform plan -out=tfplan     # прочитати: Plan: 31 to add, 0 to change, 0 to destroy
terraform apply tfplan         # застосовується саме прочитаний план
terraform plan                 # після apply: "No changes" = code == state == AWS
```

## Drift — вправа

1. У AWS Console на `devops-app-dev-app-sg` вручну додано тег `Owner = manual`.
2. `terraform plan` виявив різницю: `~ update in-place` — тег буде видалено, бо його немає в code.
3. `terraform apply` — Terraform повернув ресурс до стану з code.
4. Перевірка: тега `Owner` немає, `terraform plan` → *No changes*.

**Evidence в S3:** `devops-app/terraform.tfstate` має 2 версії (перший apply 2026-12-04, apply після drift 2026-12-09), а історія версій `terraform.tfstate.tflock` показує, що lock створювався і знімався на кожному `plan`/`apply`.

**Висновок:** ручна зміна в console живе лише до наступного `apply`. Джерело істини — code.

**Lesson learned:** ресурси в console видно тільки у своєму region. Спершу група «не знайшлася», бо console була не в `eu-central-1`.

## Відповіді на self-check

1. **Чому green `terraform plan` важливіший за «в console все виглядає нормально»?**
   Console показує тільки те, на що ви подивились, і не каже, чи це збігається з code. `plan` порівнює **всі** ресурси (code ↔ state ↔ реальний AWS) і показує кожну розбіжність. *No changes* — доказ, що infrastructure відтворювана з repository.
2. **Що станеться, якщо втратити state?**
   Terraform «забуде» свої ресурси: наступний `plan` захоче створити все заново (дублікати, конфлікти імен), а наявні ресурси залишаться неврахованими. Відновлення — через `terraform import` вручну. Тому state у S3 з versioning і `prevent_destroy`.
3. **Коли resource replacement прийнятний, а коли небезпечний?**
   Прийнятний для stateless ресурсів, які не мають даних і на які ніхто не посилається напряму (route table association, log group у dev). Небезпечний для ресурсів із даними або ідентичністю: RDS (втрата даних), S3 state bucket, security group, на яку посилаються інші (короткий розрив доступу), VPC/subnet (перестворення всього, що всередині). У `plan` шукати `-/+` і `# forces replacement`.

## Відкрите / наступні кроки

- NAT Gateway або VPC endpoints для private app subnets — Session 04 (потрібно для ECR pull).
- RDS PostgreSQL + Secrets Manager — Session 03.
- Модулі / окремі environments (dev/prod) — bonus, пізніше.
