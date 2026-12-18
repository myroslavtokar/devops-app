# Backlog

Кожен пункт — кандидат у GitHub Issue. Формат: `[ ]` todo, `[x]` done.
Labels: `stage-1`, `stage-2`, `infra`, `ci-cd`, `docs`, `security`, `observability`.

## Stage 1 — Build & Deploy

### Session 01 — Architecture, Git & Project Kickoff
- [x] Repository з application source code
- [x] README з локальним запуском
- [x] `docs/architecture.md` + diagram з public/private boundaries
- [x] Backlog (цей файл) і Owner/Reviewer matrix
- [x] PR template
- [x] Branch protection для `main` (require PR before merging)
- [ ] Перенести backlog у GitHub Issues / Project board

### Session 02 — Infrastructure as Code
- [x] `infra/` з Terraform: provider, versions, variables, outputs
- [x] Remote state (S3 + S3 native lock), bootstrap config
- [x] VPC skeleton: public / private app / private DB subnets у 2 AZ
- [x] Security groups: `alb-sg`, `app-sg`, `db-sg`
- [x] Runtime і DB skeleton (ECR, ECS cluster, log group, DB subnet group)
- [x] AWS account + CLI credentials, bootstrap apply, main apply
- [x] Показати `terraform plan`, пояснити state і drift

### Session 03 — Cloud Networking & Database
- [x] RDS PostgreSQL у private DB subnets, `publicly_accessible = false`
- [x] DB password у Secrets Manager, не в code / tfvars у Git (RDS-managed secret)
- [x] Backend → DB connection через `POSTGRES_URL` з secret (SSM tunnel, локальний app)
- [x] Network diagram оновлено
- [x] Troubleshooting notes: DNS / route / SG / port / credentials
- [x] Перемикачі платних ресурсів `enable_database` / `enable_db_tunnel`

### Session 04 — Application Runtime
- [ ] `Dockerfile` (multi-stage, Next.js standalone output)
- [ ] Health endpoint `/api/health` (app + DB check)
- [ ] ECR repository
- [ ] ECS cluster, task definition, service; ALB + target group health check
- [ ] Env vars + secrets references у task definition
- [ ] DB migrations у cloud
- [ ] `POSTGRES_URL` для ECS з RDS-managed secret (лише `username`/`password` у JSON)
- [ ] Шлях з private app subnets до ECR / Secrets Manager / CloudWatch (NAT або VPC endpoints)
- [ ] `STRIPE_SECRET_KEY` у cloud (test key або lazy init Stripe-клієнта)
- [ ] `tsx` у `devDependencies` (зараз `db:seed` тягне його через `npx`)
- [ ] Runtime choice rationale у docs

### Session 05 — Build Pipeline
- [ ] GitHub Actions: lint/build → Docker image
- [ ] Image tag = git SHA (immutable), push до ECR
- [ ] GitHub OIDC → IAM role (без static AWS keys)

### Session 06 — Deployment Pipeline
- [ ] Deploy конкретного image tag в ECS
- [ ] Post-deploy health verification
- [ ] Rollback на попередню known-good версію

### Session 07 — Domain, DNS & HTTPS *(optional)*
- [ ] Route 53 + ACM certificate + HTTPS listener

### Session 08 — Milestone 1 defense

## Stage 2 — Performance & Observability
- [ ] Load tests: smoke / average / stress / spike (Session 09)
- [ ] Baseline + numeric thresholds (Session 09)
- [ ] Metrics, centralized logs, dashboard (Session 10)
- [ ] ≥ 2 meaningful alerts (Session 10)
- [ ] Incident: evidence → root cause → fix → same-test retest (Session 11)
