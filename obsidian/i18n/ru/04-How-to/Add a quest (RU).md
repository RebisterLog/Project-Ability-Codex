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

## API сервера

- `QuestService:GiveQuest(player, questId, temporaryOverride?)` выдаёт квест со всеми целями на нуле; `temporaryOverride` переопределяет `Temporary` из конфига. Возвращает `false`, если ID неизвестен или квест уже есть у игрока (см. `Repeatable`).
- `QuestService:Progress(player, objectiveId, amount?)` прибавляет положительное целое число (по умолчанию 1) ко всем подходящим активным целям, не превышая их максимум. Возвращает число изменённых целей и ID квестов, завершённых этим вызовом; завершение наград не выдаёт.
- `QuestService:ClaimQuest(player, questId)` выдаёт награды завершённого квеста и возвращает, удалось ли выдать все.
- `QuestService:RemoveQuest(player, questId)` удаляет квест без выдачи наград.

Обработчик награды получает `(player, rewardValue, questId, playerComponent)`. Ошибка или `false` оставляют награду неотмеченной, поэтому следующий `ClaimQuest` попробует снова.

## Существующая заготовка

`src/shared/configs/Quests/Test.luau` — минимальный рабочий пример; его текст — заглушка. См. [[Quest seeds (RU)]].

## Проверка

- В Studio: `giveQuest`, `progressObjective`, `claimQuest` — цели доходят до максимума, проставляются `CompletedAt` и `ClaimedAt`, `RewardsGranted` остаётся в прокси.
- Попробуйте забрать награды дважды: второй `ClaimQuest` вернёт false; `giveQuest` с тем же ID тоже не сработает, если не задан `Repeatable = true`.
- Для квеста с `Repeatable = true`: заберите награды, снова выдайте тот же ID, пройдите квест и заберите награды ещё раз — награды выдадутся повторно.
- Отформатируйте код: `lune run tools/format.luau --fix --src`.

Связанные: [[Services and dependencies (RU)]], [[Lore home (RU)]], [[Quest template (RU)]]. Оригинал: [[Add a quest]].
