# Owner / Reviewer matrix

**Owner** — відповідає за компонент: реалізує, підтримує, пояснює рішення.
**Reviewer** — перевіряє PR і теж має вміти пояснити рішення.

Проєкт виконується однією людиною, тому Owner і Reviewer збігаються. Щоб review не був формальним, кожен PR перед merge проходить self-review за чеклістом з [PR template](../.github/pull_request_template.md): diff переглянуто ще раз, зміну перевірено, rollback зрозумілий.

| Component | Owner | Reviewer | Sessions |
|---|---|---|---|
| Repository, Git workflow, docs | @myroslavtokar | @myroslavtokar (self-review) | 01 |
| Infrastructure as Code (Terraform, state) | @myroslavtokar | @myroslavtokar (self-review) | 02 |
| Network & Security (VPC, subnets, SG) | @myroslavtokar | @myroslavtokar (self-review) | 02–03 |
| Database (RDS PostgreSQL, migrations) | @myroslavtokar | @myroslavtokar (self-review) | 03 |
| Runtime (Docker, ECS, ALB, health checks) | @myroslavtokar | @myroslavtokar (self-review) | 04 |
| Build pipeline (GitHub Actions, ECR) | @myroslavtokar | @myroslavtokar (self-review) | 05 |
| Deployment pipeline & rollback | @myroslavtokar | @myroslavtokar (self-review) | 06 |
| Secrets & authentication | @myroslavtokar | @myroslavtokar (self-review) | 03–06 |
| Load testing | @myroslavtokar | @myroslavtokar (self-review) | 09 |
| Monitoring, logging, alerting | @myroslavtokar | @myroslavtokar (self-review) | 10–11 |
