## What

<!-- Що змінюється, 1–3 речення -->

## Why

<!-- Навіщо: issue / backlog item / проблема -->

Closes #

## How to verify

<!-- Команди або кроки, якими reviewer може перевірити зміну.
     Для infra: вивід `terraform plan` (summary: X to add, Y to change, Z to destroy). -->

## Risk & rollback

<!-- Що може зламатися? Як відкотити? Чи є destroy/replace ресурсів? -->

## Checklist

- [ ] Diff переглянуто повністю (self-review)
- [ ] Немає secrets / `.env` / ключів у diff
- [ ] Docs оновлено (README / docs/*), якщо змінилась поведінка чи архітектура
- [ ] Зміну перевірено локально або в cloud
