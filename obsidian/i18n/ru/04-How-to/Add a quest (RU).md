# Добавление квеста

Квесты задаются конфигами, а выполняет их `QuestService`. Отдельный серверный модуль квеста не нужен.

## Чек-лист

1. Создайте `src/shared/configs/Quests/<Id>.luau` с `DisplayName`, `Temporary`, необязательным `Repeatable`, `SubQuests` (у каждой — `Objectives`: ID цели -> положительное целое число) и `Rewards` (тип награды -> значение).
2. Конфиг подхватывается автоматически через `Quests/init.luau` и `ConfigService`; регистрация не требуется.
3. Вызывайте `QuestService:Progress(player, objectiveId, amount)` из существующей игровой логики при событии цели (пример — `src/server/skills/Dash.luau`). Не вешайте слушателей на каждый квест.
4. Зарегистрируйте обработчик для каждого типа награды в `src/server/services/QuestService/RewardCallbacks.luau`. Без обработчика получение награды провалится.
5. Выдавайте и забирайте квест через `QuestService:GiveQuest` / `QuestService:ClaimQuest` (админ-команды: `giveQuest`, `claimQuest`, `progressObjective`).

## Флаги

- `Temporary = true` — только на сессию; `PlayersService` не сохраняет такой квест.
- `Repeatable` (по умолчанию `false`) — после получения наград квест остаётся в `PlayerSaveData.Quests` с `ClaimedAt` и картой `RewardsGranted`, и выдать его повторно нельзя. `true` позволяет `GiveQuest` сбросить квест под тем же ID; предыдущая история наград при этом очищается.

Получение наград завершённого квеста выдаёт каждую награду один раз и ставит `ClaimedAt`. Провалившиеся награды не помечаются, поэтому повторный `ClaimQuest` добирает только их. Квест остаётся в прокси, чтобы клиент мог показать, какие награды уже получены. См. [[Data schemas and Proxy (RU)]].

## Существующая заготовка

`src/shared/configs/Quests/Test.luau` — минимальный рабочий пример; его текст — заглушка. См. [[Quest seeds (RU)]].

## Проверка

- В Studio: `giveQuest`, `progressObjective`, `claimQuest` — цели доходят до максимума, проставляются `CompletedAt` и `ClaimedAt`, `RewardsGranted` остаётся в прокси.
- Попробуйте забрать награды дважды: второй `ClaimQuest` вернёт false; `giveQuest` с тем же ID тоже не сработает, если не задан `Repeatable = true`.
- Отформатируйте код: `lune run tools/format.luau --fix --src`.

Связанные: [[Services and dependencies (RU)]], [[Lore home (RU)]], [[Quest template (RU)]]. Оригинал: [[Add a quest]].
