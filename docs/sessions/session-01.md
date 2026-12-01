# Session 01 — Architecture, Git & Project Kickoff

**Status:** ✅ done · **PR:** [#1](https://github.com/myroslavtokar/devops-app/pull/1)

## Ціль сесії

Запустити проєкт: зафіксувати high-level architecture, Git workflow, backlog та ownership.

**Gate:** Repository, architecture, backlog і ownership існують; команда може пояснити delivery target.

## Прийняті рішення

| Питання | Рішення | Обґрунтування |
|---|---|---|
| Cloud | **AWS**, region `eu-central-1` | Найбільше документації та прикладів Terraform; region близько до Європи |
| Git / CI/CD | **GitHub + GitHub Actions** | Код уже на GitHub; з AWS з'єднується через OIDC, без статичних ключів |
| IaC | **Terraform** | Не прив'язаний до одного cloud; `plan` показує зміни до `apply` |
| Runtime (план) | **ECS Fargate** | Managed containers: не треба керувати ні VM, ні Kubernetes |
| Database (план) | **RDS PostgreSQL** | Managed service; той самий PostgreSQL, що й локально |
| Application | **Next.js SaaS Starter** (MIT), **один сервіс** | Frontend і Backend в одному Next.js; три рівні розділені логічно, без переписування коду |
| Команда | Одна людина: Owner = Reviewer | Review через self-review за чеклістом у PR template |

## Що створено в репозиторії

| Файл | Призначення |
|---|---|
| [`README.md`](../../README.md) | Опис проєкту, вибір платформ, локальний запуск, структура, Git workflow |
| [`docs/architecture.md`](../architecture.md) | Application flow, діаграма AWS із межами public/private, security groups, де зберігаються секрети, delivery target |
| [`docs/backlog.md`](../backlog.md) | Backlog по сесіях 1–11 |
| [`docs/ownership.md`](../ownership.md) | Owner/Reviewer matrix для кожного великого компонента |
| [`.github/pull_request_template.md`](../../.github/pull_request_template.md) | Шаблон PR: What / Why / How to verify / Risk & rollback / Checklist |
| [`docker-compose.yml`](../../docker-compose.yml) | Локальна PostgreSQL для розробки, з healthcheck |
| [`.env.example`](../../.env.example) | Список env variables без секретів (`.env` у `.gitignore`) |

## Git workflow

- Зміни сесії зроблені в гілці `session-01/kickoff` → PR #1 → merge у `main`.
- На `main` увімкнено ruleset (`~DEFAULT_BRANCH`, enforcement: active):
  - **Require a pull request before merging** (0 approvals, бо працюю сам);
  - **Block force pushes**;
  - **Restrict deletions**.

## Архітектура (коротко)

```
User ─HTTPS─▶ ALB (public subnets) ─:3000─▶ Next.js on ECS Fargate (private app subnets) ─:5432─▶ RDS PostgreSQL (private DB subnets)
```

- Межа public/private проходить на ALB.
- Security groups: `alb-sg` приймає трафік з усього Інтернету, `app-sg` — тільки від `alb-sg`, `db-sg` — тільки від `app-sg`.
- Єдиний, хто звертається до бази, — Backend.

Детально: [docs/architecture.md](../architecture.md).

## Відповіді на self-check

1. **Де закінчується public Internet і починається private application path?**
   На ALB. Застосунок і база стоять у private subnet без публічного IP.
2. **Чому cloud і Git platform можуть бути від різних vendor?**
   CI лише збирає image і викликає API AWS. Для цього потрібні тільки доступи (OIDC → IAM role).
3. **Що робить PR reviewable?**
   Невеликий diff; що змінено і навіщо; як перевірити; ризики і rollback; секретів у diff немає.

## Відкрите

- Backlog поки лежить файлом; переносити в GitHub Issues чи на Project board не обов'язково.
- Локальний запуск за README треба перевірити з увімкненим Docker Desktop.
