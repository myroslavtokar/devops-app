# Architecture

> Статус: **Session 01 — target architecture**, network/DB — as built у Session 03 (розділ 3a). Частини, позначені *(planned)*, будуть реалізовані в наступних сесіях і цей документ оновлюватиметься разом з ними.

## 1. Application flow

```
User (browser)
      │  HTTPS
      ▼
Frontend  ─ Next.js pages / React UI (server-side rendering)
      │  in-process call
      ▼
Backend   ─ Next.js Route Handlers (app/api/*), Server Actions, auth middleware
      │  TCP 5432 (postgres://)
      ▼
PostgreSQL ─ users, teams, team_members, activity_logs, invitations
```

**Рішення: Frontend і Backend — один сервіс (один Next.js process / container).**

Reference application (`nextjs/saas-starter`) побудований як full-stack Next.js: UI і API живуть в одному процесі. Логічно це все одно 3 tiers:

| Tier | Що це в коді | Хто його викликає |
|---|---|---|
| Frontend | `app/(dashboard)`, `app/(login)`, `components/` | Browser користувача |
| Backend / API | `app/api/*`, `app/(login)/actions.ts`, `lib/auth`, `lib/payments`, `middleware.ts` | Frontend (fetch / Server Actions) |
| Database | `lib/db/*` (Drizzle ORM → PostgreSQL) | **Тільки** Backend |

Чому не розділяємо на два deployable сервіси: мета курсу — DevOps-практика, а не переписування application. Один сервіс = один image, один pipeline, менше cost. Ціна рішення: Frontend і Backend масштабуються та деплояться разом.

## 2. Platform choices

| Area | Choice | Чому |
|---|---|---|
| Cloud | **AWS**, region `eu-central-1` (Frankfurt) | Найбільше документації/прикладів Terraform; region близько до користувачів у Європі |
| Git / CI/CD | **GitHub** + GitHub Actions | Repository вже тут; Actions вбудовані, OIDC-інтеграція з AWS без static keys |
| IaC | **Terraform** | Vendor-neutral, `plan` показує зміни до apply, явний state |
| Runtime | **ECS Fargate** *(planned, Session 04)* | Managed containers без керування VM/Kubernetes control plane |
| Database | **Amazon RDS for PostgreSQL** *(planned, Session 03)* | Managed backups, patching; той самий PostgreSQL, що й локально |
| Observability | CloudWatch *(planned, Session 10)* | Cloud-native, без додаткових акаунтів |

Cloud і Git platform не зобов'язані бути одного vendor: Git/CI лише будує image і викликає AWS API для deploy. Зв'язок між ними — це credentials (GitHub OIDC → IAM role), а не спільний vendor.

## 3. Target AWS architecture (public / private boundaries)

```mermaid
flowchart TB
    user([User / Internet])

    subgraph github[GitHub]
        repo[Repository]
        actions[GitHub Actions<br/>build & deploy]
    end

    subgraph aws[AWS account · eu-central-1]
        ecr[(ECR<br/>container images)]
        secrets[[Secrets Manager<br/>POSTGRES_URL, AUTH_SECRET, Stripe keys]]
        cw[CloudWatch<br/>logs & metrics]

        subgraph vpc[VPC 10.0.0.0/16]
            subgraph public[PUBLIC subnets · 2 AZ]
                alb[Application Load Balancer<br/>:80 / :443]
                nat[NAT Gateway]
            end
            subgraph private_app[PRIVATE app subnets · 2 AZ]
                ecs[ECS Fargate service<br/>Next.js container :3000<br/>Frontend + Backend]
            end
            subgraph private_db[PRIVATE DB subnets · 2 AZ]
                rds[(RDS PostgreSQL :5432<br/>publicly_accessible = false)]
            end
        end
    end

    user -- HTTPS --> alb
    alb -- HTTP :3000<br/>SG: only from ALB --> ecs
    ecs -- TCP :5432<br/>SG: only from app --> rds
    ecs -- outbound<br/>Stripe API, ECR pull --> nat
    nat --> internet([Internet])
    repo --> actions
    actions -- push image --> ecr
    actions -- deploy new task definition --> ecs
    ecr -. image pull .-> ecs
    secrets -. injected as env .-> ecs
    ecs -. logs .-> cw
```

### Де закінчується public Internet

| Zone | Доступно з Internet? | Що там живе |
|---|---|---|
| Public subnets | **Так**, але тільки ALB на 80/443 | ALB, NAT Gateway |
| Private app subnets | **Ні** — немає public IP, вхід лише від ALB | ECS tasks (Next.js) |
| Private DB subnets | **Ні** — вхід лише від app security group | RDS PostgreSQL |

Межа public → private проходить **на ALB**: усе, що за ним, недосяжне напряму з Internet.

### Security groups (ланцюжок довіри)

| Security group | Inbound rule | Source |
|---|---|---|
| `alb-sg` | 80, 443 | `0.0.0.0/0` |
| `app-sg` | 3000 | тільки `alb-sg` |
| `db-sg` | 5432 | тільки `app-sg` |

Єдиний consumer бази даних — Backend (ECS tasks). Ні браузер, ні ALB, ні developer laptop не мають прямого доступу до RDS.

## 3a. Network diagram — as built (Session 03)

```mermaid
flowchart LR
    internet([Internet])
    dev([Developer laptop<br/>AWS CLI + IAM])

    subgraph aws[AWS · eu-central-1]
        ssm[SSM API<br/>HTTPS, IAM-authenticated]
        sm[[Secrets Manager<br/>rds!db-… username/password<br/>managed by RDS]]

        subgraph vpc[VPC 10.0.0.0/16]
            igw[Internet Gateway]
            subgraph pub[public 10.0.0.0/24 · 10.0.1.0/24<br/>route 0.0.0.0/0 → IGW]
                alb[ALB · Session 04]
                tun[db-tunnel host t4g.nano<br/>db-tunnel-sg: NO inbound<br/>temporary, enable_db_tunnel]
            end
            subgraph app[private-app 10.0.10.0/24 · 10.0.11.0/24<br/>no Internet route]
                ecs[ECS tasks · Session 04<br/>app-sg]
            end
            subgraph db[private-db 10.0.20.0/24 · 10.0.21.0/24<br/>local route only]
                rds[(RDS PostgreSQL 16<br/>db.t4g.micro · single-AZ<br/>publicly_accessible=false<br/>db-sg)]
            end
        end
    end

    internet -- 80/443 --> igw --> alb
    alb -- 3000 --> ecs
    ecs -- 5432 · SG: app-sg --> rds
    tun -- 5432 · SG: db-tunnel-sg --> rds
    tun -- outbound 443 --> ssm
    dev -- start-session port forwarding --> ssm
    dev -. GetSecretValue .-> sm
    internet -. "5432: no route, no public IP → timeout" .-x rds
```

| Path | Route | Firewall (SG) | Auth |
|---|---|---|---|
| App → DB (target, Session 04) | private-app → private-db, `local` route | `db-sg` ← 5432 from `app-sg` | password from Secrets Manager, TLS |
| Admin → DB (temporary) | laptop → SSM API → tunnel host → private-db | `db-sg` ← 5432 from `db-tunnel-sg`; tunnel host has no inbound rules | IAM (SSM session) + DB password |
| Internet → DB | **none**: no public IP, DB subnets have no IGW route | no rule | — |

**Consumer бази даних** — тільки Backend (Next.js). Tunnel host — тимчасовий admin path для migrations/seed і перевірки, поки app ще не в ECS; вмикається `enable_db_tunnel=true` і видаляється разом зі своїм SG rule.

### DB config source (без secret value)

| Що | Звідки | Secret? |
|---|---|---|
| host | `terraform output db_address` | ні |
| port, db name, user | `terraform output db_port / db_name / db_username` | ні |
| password | Secrets Manager, ARN = `terraform output db_master_secret_arn` | **так** — генерує і зберігає RDS, не потрапляє в code, tfvars чи Terraform state |
| `POSTGRES_URL` | збирається з цього в момент запуску (`infra/scripts/with-rds-env.sh`) | живе тільки в env процесу |

## 4. Configuration & secrets

| Variable | Secret? | Локально | В AWS |
|---|---|---|---|
| `POSTGRES_URL` | так (містить пароль) | `.env` | Secrets Manager |
| `AUTH_SECRET` | так | `.env` | Secrets Manager |
| `STRIPE_SECRET_KEY` | так | `.env` | Secrets Manager |
| `STRIPE_WEBHOOK_SECRET` | так | `.env` | Secrets Manager |
| `BASE_URL` | ні | `.env` | ECS task definition env |

Правило: **у Git тільки `.env.example` з placeholder-значеннями**. Реальні значення — ніколи.

## 5. Delivery target (Stage 1)

```
git push / merge to main
   → GitHub Actions: build Docker image, tag = git SHA       (Session 05)
   → push image to ECR (immutable tag)                        (Session 05)
   → deploy that exact tag to ECS, wait for health check     (Session 06)
   → rollback = redeploy previous known-good tag              (Session 06)
```
