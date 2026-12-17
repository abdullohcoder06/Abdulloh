# MrCasino v4.0-alpha — материалы для независимого аудита

> **Режим: только исследование и демо-счёт.** Робот не прошёл ни одного шага приёмки из ТЗ р.13. На реальный счёт не ставить.
>
> **Компиляция MQL5 не выполнялась.** MetaEditor (F7) ни разу не запускался: в облачном контейнере, где писался код, Wine падает при старте. Код проверен **только через g++** (перевод MQL5 → C++ с заглушками API, см. раздел 9) и численными тестами. Такая проверка ловит опечатки, необъявленные имена, неверное число аргументов и несовпадение типов. Ошибки, которые видит только компилятор MQL5, она может пропустить. Ни одного прогона в тестере MT5 не было.

- Версия: `v4.0-alpha`, тег git `v4.0-alpha`, ветка `main`.
- Источник требований: «ТЗ: робот MrCasino v4.0 для XAUUSD (реальный счёт XM)», 19 страниц, Dec 17 2026, разделы 1–14. В репозитории ТЗ нет.
- Номера строк ниже даны для файла `mt5/MrCasino_v4.mq5` на теге `v4.0-alpha` (3671 строка).

## 1. Файлы репозитория

| Файл | Назначение |
|---|---|
| `mt5/MrCasino_v4.mq5` | Советник MQL5, один файл (так просил заказчик). UTF-8 с BOM, переводы строк CRLF |
| `AUDIT.md` | Этот документ |
| `audit/gpp-check/run.sh` | Запуск синтаксической проверки g++ и численных тестов |
| `audit/gpp-check/mq2cpp.py` | Грубый перевод MQL5 → C++ только для проверки (не для исполнения) |
| `audit/gpp-check/mql5_stub.h` | Заглушки MQL5 API (типы, перечисления, сигнатуры функций, CTrade) |
| `audit/gpp-check/stubs_impl.cpp` | Пустые тела заглушек; для тестов лота заданы параметры золота XM (тик 0.01 = $1 на лот, шаг лота 0.01) |
| `audit/gpp-check/test_lot_patterns.cpp` | Тесты: таблица лота ТЗ р.2, пример ТЗ р.9, распознавание SFU/BIW/Doji/Negation |
| `audit/gpp-check/test_hcs.cpp` | Тесты HCS по шагам ТЗ р.8 |

Что робот создаёт во время работы (не в репозитории):

| Где | Что |
|---|---|
| `MQL5/Files/MrCasino_v4_trades.csv` | CSV сделок (UTF-8, разделитель `;`) |
| `MQL5/Files/MrCasino_v4_used_<magic>.txt` | Ключи зон, давших сделку (после перезапуска остаются USED) |
| `MQL5/Files/MrCasino_v4_open_<magic>.txt` | Данные открытой сделки для CSV, переживают перезапуск |
| Глобальные переменные терминала | `MC4_R_<posId>` — размер 1R позиции; `MC4_PEAK_<login>` — пик баланса |
| Объекты графика | Префикс `MC4_` (панель, зоны, уровни, метки) |

## 2. Модули (разделы файла)

ТЗ р.11 просит отдельные файлы .mqh. Заказчик просил один файл, поэтому модули оформлены как разделы с заголовком `// МОДУЛЬ N. <имя>`.

| Модуль ТЗ | Строки | Функции | За что отвечает |
|---|---|---|---|
| (параметры, типы, глобальные) | 1–351 | — | `#property`, константы, 114 input (р.11), структуры `Zone`, `LiqLevel`, `Retest`, `Signal`, `TradeInfo`, глобальные переменные |
| (утилиты, время) | 352–521 | `PT`, `ToPts`, `LogMsg`, `LogSkip`, `ServerGMTOffset`, `ToBishkek`, `InRollover`… | Пункт ТЗ = $1, форматирование, лог, время сервера XM и Бишкека, летнее время США |
| 1. MarketData | 779–906 | `LoadRates`, `BuildSuffixHL/C`, `OldestIdxSince`, `ExtremeSince`, `LevelTaken`, `H1CloseBeyondSince`, `NewBar`, `DataReady` | Свечи W1…M5 как серии (`[1]` — последняя закрытая), быстрый поиск «снят ли уровень» |
| 2. HTFStructure | 907–1039 | `LastStrongSignal`, `StructureBias`, `H4NegationInOB`, `TFVoice`, `ComputeBias` | Bias D1/H4 (сильный / обычный / слабый / NONE), р.4 |
| 3. Liquidity | 1040–1378 | `FindRetest`, `RebuildRetest`, `BreakZonesInRetest`, `RetestL4ForZone`, `LiqSwings`, `LiqEqual`, `LiqDoji`, `LiqFVG`, `LiqBigWick`, `LiqDayWeek`, `LiqTrendline`, `BuildLiquidity`, `FindLAL` | HTF re-test levels, карта major/minor, LAL, р.7 |
| 4. Manipulation (свечи) | 522–778 | `IsDoji`, `IsTrueDoji`, `Swept`, `FUTypeRef`, `FUType`, `ThreeCandleFU`, `NegationType`, `NegationX3`, `HCSGap`, `HCSReturnFU`, `HCSPrev`, `HCSSeries`, `HCSCount`, `IsSwing`, `ATRAt` | Свечи в цифрах (р.5), HCS пошагово (р.8) |
| 4. Manipulation (триггеры) | 1885–2123 | `SetSignal`, `TriggerBigFVG`, `CheckTriggersTF`, `UpdateCycle`, `MarkPatterns`, `EvaluateSignals` | Триггеры H/N/M/R/D и выбор лучшего сигнала (р.8) |
| 5. Zones | 1379–1884 | `FindZonesOnTF`, `IsImpulse`, `ScanFU`, `FindZoneFU`, `RefineZone`, `ZoneHCS`, `ZoneNegation`, `SweptSwingOn`, `ZoneOnRetest`, `ScoreZone`, `ZoneScoreTxt`, `ZoneBar`, `ReplayZone`, `RebuildZones`, `CheckZoneBreaks`, `UpdateZonesLive` | Order Block, скоринг, статусы, отбор 3+3 зон (р.6) |
| 6. Risk (стоп, тейк, лот) | 2124–2347 | `CalcStop`, `MergeStop`, `MergeFUExt`, `CalcTP`, `ValuePerPointPerLot`, `CalcLot`, `ProfitFactor`, `Phase2`, `PhaseText`, `SignalRiskPct` | True Stop, тейк по LAL, лот от стопа, этапы риска (р.2, р.9) |
| 6. Risk (фильтры, лимиты) | 2348–2567 | `TimeBlockReason`, `NewsBlockReason`, `EntryBlockReason`, `LoadNews`, `CheckDayWeek`, `StopDay`, `CheckProtections`, `CheckFridayClose` | Окна времени, новости, спред, дневные и недельные лимиты, аварийный стоп (р.2, р.3) |
| 7. Execution | 2568–2857 | `SelectMyPosition`, `HasMyPosition`, `CloseMyPosition`, `ProcessSignal`, `OpenTrade`, `RecoverTradeInfo`, `ManagePosition`, `CheckReverseExit` | Фильтры перед входом, рыночный ордер, безубыток, подтяжка, выход по развороту (р.8, р.9) |
| 8. Reporting (история, CSV, Telegram) | 2858–3280 | `InitFromHistory`, `LossStreakFromHistory`, `LoadTradeStats`, `WriteCsv`, `SaveOpenInfo`, `LoadOpenInfo`, `OnPositionClosed`, `TgSend`, `SendDailyReport`, `CheckNoQuotes`, `LoadUsedKeys`, `SaveUsedKey` | Восстановление после перезапуска, CSV, Telegram, отчёт 23:00 (р.12) |
| 8. Reporting (панель, график) | 3281–3515 | `UpdatePanel`, `StateText`, `NearestZoneText`, `DrawZones`, `DrawLiquidity`, `MarkText` | Панель слева вверху, зоны, уровни, метки (р.12) |
| (главный цикл) | 3516–3671 | `RefreshData`, `OnNewM5`, `OnInit`, `OnDeinit`, `OnTick`, `OnTimer`, `OnTradeTransaction` | Порядок пересчёта по закрытию свечей, события терминала |

Поток решений: `OnTick` → защиты и сопровождение на каждом тике (`CheckProtections`, `CheckFridayClose`, `ManagePosition`) → на открытии новой свечи M5: `RefreshData` (пересчёт зон, Bias и ликвидности на закрытиях H1/H4/D1) → `EvaluateSignals` → `ProcessSignal` → `OpenTrade`. Решения о входе принимаются только по закрытым свечам.

## 3. Где в коде каждый раздел ТЗ

| Раздел ТЗ | Где в коде (функция:строка) |
|---|---|
| 1. Назначение и рамки | Только GOLD#: `OnInit:3557`. Одна позиция, без усреднения: `HasMyPosition:2584`, `EntryBlockReason:2392`, `EvaluateSignals:2085`. Пункт = $1: `PT:356`, `ToPts:357`, input `InpPointSize`. Без входа без стопа: стоп и тейк сразу в ордере, `OpenTrade:2691` |
| 2. Риск-менеджмент | Лот: `CalcLot:2256`. Риск по силе сигнала: `SignalRiskPct:2316`. Этапы: `Phase2:2304`, `ProfitFactor:2298`, `LoadTradeStats:2941`, `AddTradeStat:2934`. 2 стопа в день и серия стопов: `OnPositionClosed:3050`, `InitFromHistory:2876`, `LossStreakFromHistory:2916`, `StopDay:2516`. −7% день, −15% неделя, 70% аварийный: `CheckProtections:2526`. 5 сделок в день: `EntryBlockReason:2392`. Сброс по дню и неделе: `CheckDayWeek:2477` |
| 3. Режим 23/5 и фильтры | Ролловер, понедельник 60 мин, пятница 22:00: `TimeBlockReason:2357`, `InRollover:514`. Пятница 23:30: `CheckFridayClose:2558`. Время сервера и Бишкека: `ServerGMTOffset:488`, `ToBishkek:504`. Новости ±15 мин: `LoadNews:2409`, `NewsBlockReason:2368`. Спред 0.50: `EntryBlockReason:2392`. Анти-FOMO 2×ATR M5: `ProcessSignal:2615`. Нет котировок 5 мин: `CheckNoQuotes:3243`, `InTradingSession:3224` |
| 4. Таймфреймы и Bias | Пересчёт по закрытиям: `RefreshData:3518`. Bias: `ComputeBias:998`, `TFVoice:982`, `LastStrongSignal:913` (сигнал без счёта свечей, отмена закрытием за экстремумом), `StructureBias:946` (фрактал 2+2), `H4NegationInOB:965`. Порог скора 8 при слабом Bias: `ProcessSignal:2615` |
| 5. Свечи в цифрах | Doji: `IsDoji:542`, `IsTrueDoji:555`, `Is100Doji:564`. Снятие ликвидности: `Swept:548`. FU, SFU №1/№2, AFU №3/№4–7: `FUTypeRef:579`, `FUType:603`. 3 Candle FU: `ThreeCandleFU:613`. Negation обычный/сильный/x3: `NegationType:624`, `NegationX3:646`. Big Wick: `LiqBigWick:1250`. Odd candle: `FindZonesOnTF:1717`. FVG: `LiqFVG:1227`, `InsideFVG:1442`, `TriggerBigFVG:1896`. Сила манипуляции 7…1: константы `STR_*` (строки 33–39) |
| 6. Order Block и сила зоны | Импульс: `IsImpulse:1427`. OB и границы по телам: `FindZonesOnTF:1717`. FU после OB: `FindZoneFU:1493`, `ScanFU:1452`. Ширина ≤ 10 и уточнение на M15: `RefineZone:1506`. HCS в тенях OB: `ZoneHCS:1556`, `ZoneHCSOn:1538`. Не из имбаланса: `InsideFVG:1442`. Статусы NEW/ACTIVE/CONFIRMED/USED: `ZoneBar:1664`, `ReplayZone:1697`. BROKEN: `CheckZoneBreaks:1853`, `BreakZonesInRetest:1096`. Скоринг: `ScoreZone:1617`, `ZoneScoreTxt:1642`. 3+3 зоны в 60 п.: `RebuildZones:1773` |
| 7. Ликвидность, LAL, ретест | Карта: `BuildLiquidity:1326`, `LiqSwings:1162`, `LiqEqual:1179`, `LiqDoji:1211`, `LiqFVG:1227`, `LiqBigWick:1250`, `LiqDayWeek:1274`, `LiqTrendline:1289`. Снятый уровень убирается: `LevelTaken:866`. LAL: `FindLAL:1357`. FVG ≥ 1.0 → риск −1%: `SignalRiskPct:2316`. HTF re-test levels: `FindRetest:1051`, `RebuildRetest:1113`, `RetestL4ForZone:1132`. Правила 3, 4 и 6 — см. раздел 6 этого документа |
| 8. Правила входа | Выбор сигнала: `EvaluateSignals:2085`. H, N, R, D: `CheckTriggersTF:1923`. HCS пошагово: `HCSSeries:715`, `HCSPrev:679`, `HCSReturnFU:663`, `HCSGap:653`. M (точки 1→2→3): `UpdateCycle:1995`. Фильтры перед входом: `ProcessSignal:2615`. Рыночный ордер, проскальзывание 0.30, одна сделка из зоны: `OpenTrade:2691` |
| 9. Стоп, тейк, сопровождение | True Stop: `CalcStop:2140`, `MergeStop:2126`, `MergeFUExt:2132`. Тейк по LAL, запасной RR 1:3, встречная зона: `CalcTP:2177`. Безубыток +1R и подтяжка 80%: `ManagePosition:2790`. Выход по развороту на M15: `CheckReverseExit:2838` |
| 10. Книга «Oddiy savdo kitobi» | Отдельного кода нет. Паттерны книги работают как ликвидность (`LiqEqual`, `LiqSwings`, `LiqDoji`), поглощение = SFU №2 или Negation, Morning/Evening Star = 3 Candle FU, R:R 1:3 = запасной тейк в `CalcTP`, анти-FOMO в `ProcessSignal` |
| 11. Входные параметры, архитектура | Input: строки 50–195 (таблица в разделе 4). Модули: разделы файла (раздел 2). CSV со слагаемыми скора: `WriteCsv:2997` |
| 12. Панель, логи, Telegram | Панель: `UpdatePanel:3356`, `StateText:3340`, `NearestZoneText:3321`. График: `DrawZones:3433`, `DrawLiquidity:3477`, `MarkText:3397`, `MarkPatterns:2069`. Лог с причиной пропуска: `LogSkip:365`, `ProcessSignal:2615`. CSV: `WriteCsv:2997`. Telegram: `TgSend:3155`, отчёт 23:00: `SendDailyReport:3176`, `CheckDailyReport:3214` |
| 13. Тестирование и приёмка | Кода нет. Ни один шаг не выполнен. Есть только проверка g++ (раздел 9) |
| 14. Риски и решения | Doji ≤ 25%, равные уровни ≤ 0.30, крупный FVG ≥ 1.0, FU ≥ 40%, Big Wick ≥ 60% — input. Бычьи уровни ретеста зеркальны: `FindRetest:1051`. Точка 3 — возврат за Prev. LOW/HIGH: `UpdateCycle:1995`. AFU слабее FU: `STR_AFU = 1`, балл «только AFU» −2. Фид: `InpSymbol = GOLD#`. Трендовые только через свинги: `LiqTrendline:1289` |

## 4. Все входные параметры (114)

Значения по умолчанию взяты прямо из кода. Описание — комментарий из кода, как его видно в окне настроек.

| Группа | Параметр | Тип | По умолчанию | Описание |
|---|---|---|---|---|
| Общее | `InpSymbol` | string | `"GOLD#"` | Символ (на другом робот не запускается) |
| Общее | `InpMagic` | long | `404000` | Магический номер |
| Общее | `InpTimezoneBishkek` | int | `6` | Часовой пояс Бишкека (UTC+) |
| Общее | `InpPointSize` | double | `1.0` | Пункт ТЗ в цене ($1 движения золота) |
| Риск | `InpRiskPct` | double | `2.0` | Риск на сделку, целевой (этап 1 и обычные сигналы), % |
| Риск | `InpPhase1Trades` | int | `50` | Сделок на этапе 1 (до этапа 2) |
| Риск | `InpRiskStrongPct` | double | `3.0` | Этап 2: риск сильных сигналов (HCS x2/x3, Negation в OB H4 по сильному Bias), % |
| Риск | `InpPhase2MinPF` | double | `1.2` | Этап 2 включается при Profit Factor от |
| Риск | `InpRiskMaxPct` | double | `4.0` | Потолок риска после округления лота (выше - пропуск), % |
| Риск | `InpLotPer100` | double | `0.02` | Потолок лота на каждые $100 баланса |
| Риск | `InpFixedLot` | double | `0.0` | Фиксированный лот (0 = авто) |
| Риск | `InpLossStreak` | int | `2` | Стопов подряд -> минимальный лот до первого тейка |
| Риск | `InpRiskFVGPenaltyPct` | double | `1.0` | Минус к риску, если триггер оставил крупный FVG, % |
| Лимиты | `InpMaxSLPerDay` | int | `2` | Стопов за день, потом торговля до завтра закрыта |
| Лимиты | `InpMaxTradesPerDay` | int | `5` | Сделок за день (0 = без лимита) |
| Лимиты | `InpDailyLossPct` | double | `7.0` | Дневной убыток от баланса на начало дня, % |
| Лимиты | `InpWeeklyLossPct` | double | `15.0` | Недельная просадка от баланса на понедельник, % |
| Лимиты | `InpEquityStopPct` | double | `70.0` | Аварийный стоп: equity ниже % от стартового депо |
| Лимиты | `InpStartBalance` | double | `300.0` | Стартовый депозит, $ |
| Время (сервер) | `InpRolloverFrom` | string | `"23:50"` | Ролловер: начало (сервер) |
| Время (сервер) | `InpRolloverTo` | string | `"01:10"` | Ролловер: конец (сервер) |
| Время (сервер) | `InpMondayDelayMin` | int | `60` | Понедельник: не входить первые N минут |
| Время (сервер) | `InpFridayNoEntry` | string | `"22:00"` | Пятница: без новых сделок после (сервер) |
| Время (сервер) | `InpFridayClose` | string | `"23:30"` | Пятница: закрыть позицию в (сервер) |
| Время (сервер) | `InpNoTicksMin` | int | `5` | Нет тиков N минут в торговое время -> Telegram |
| Фильтры | `InpMaxSpread` | double | `0.50` | Максимальный спред, пунктов |
| Фильтры | `InpNewsFilter` | bool | `true` | Фильтр новостей USD высокой важности |
| Фильтры | `InpNewsMinutes` | int | `15` | Не входить за N минут до и после новости |
| Фильтры | `InpNewsTimes` | string | `"" (пусто)` | Ручной список новостей (сервер): "2026.12.18 15:30;16:00" |
| Фильтры | `InpMaxCandleATR` | double | `2.0` | Анти-FOMO: свеча входа не больше N x ATR M5 |
| Фильтры | `InpATRPeriod` | int | `14` | Период ATR |
| Фильтры | `InpAllowCounter` | bool | `false` | Разрешить сделки против Bias |
| Фильтры | `InpCounterMinScore` | int | `9` | Скор зоны для сделки против Bias, от |
| Bias | `InpWeakBiasMinScore` | int | `8` | Слабый Bias: торговать зоны со скором от |
| Bias | `InpFractalBars` | int | `2` | Свинг-фрактал: свечей слева и справа |
| Свечи | `InpDojiBodyPct` | double | `25` | Doji: тело не больше % от Range |
| Свечи | `InpFUWickPct` | double | `40` | FU: тень не меньше % от Range |
| Свечи | `InpLiqMinPierce` | double | `0.10` | Снятие ликвидности: прокол от, пунктов |
| Свечи | `InpEqualLevelTol` | double | `0.30` | Равные хаи/лои: разница до, пунктов |
| Свечи | `InpFVGMin` | double | `0.30` | FVG: разрыв от, пунктов |
| Свечи | `InpFVGBig` | double | `1.0` | FVG «крупный»: от, пунктов |
| Свечи | `InpNegStrongWick2Pct` | double | `15` | Сильный Negation: тень свечи [2] не больше % |
| Свечи | `InpNegStrongWick1Pct` | double | `30` | Сильный Negation: тень свечи [1] не меньше % |
| Свечи | `InpBigWickPct` | double | `60` | Big Wick: тень не меньше % от Range |
| Свечи | `InpOddWickPct` | double | `20` | Odd candle: каждая тень не больше % |
| Зоны | `InpZoneMaxWidth` | double | `10` | Ширина зоны до, пунктов |
| Зоны | `InpZoneMinScore` | int | `7` | Минимальный скор зоны для сделки |
| Зоны | `InpZoneMaxDist` | double | `60` | Держать зоны в пределах N пунктов от цены |
| Зоны | `InpZoneMaxTouches` | int | `3` | Касаний до статуса USED |
| Зоны | `InpZonesPerSide` | int | `3` | Активных зон сверху и снизу |
| Зоны | `InpImpulseBars` | int | `3` | Импульс: свечей одного цвета подряд |
| Зоны | `InpImpulseATR` | double | `3.0` | Импульс: движение от N x ATR |
| Зоны | `InpZoneActiveMult` | double | `2.0` | ACTIVE: цена ушла на N x ширину зоны |
| Зоны | `InpZoneLookbackH4` | int | `120` | Глубина поиска OB на H4, свечей |
| Зоны | `InpZoneLookbackH1` | int | `240` | Глубина поиска OB на H1, свечей |
| Скоринг зоны | `InpScoreOBH4` | int | `3` | OB на H4 |
| Скоринг зоны | `InpScoreOBH1` | int | `2` | OB на H1 |
| Скоринг зоны | `InpScoreFU` | int | `2` | FU после OB |
| Скоринг зоны | `InpScoreSFU` | int | `3` | SFU после OB |
| Скоринг зоны | `InpScoreHCS` | int | `2` | HCS внутри OB |
| Скоринг зоны | `InpScoreHCSx2` | int | `3` | HCS x2/x3 внутри OB |
| Скоринг зоны | `InpScoreNegation` | int | `2` | Negation в зоне |
| Скоринг зоны | `InpScoreBias` | int | `1` | Зона по Bias |
| Скоринг зоны | `InpScoreBiasStrong` | int | `2` | Зона по сильному Bias |
| Скоринг зоны | `InpScoreLiqSwept` | int | `1` | Снята крупная ликвидность рядом с зоной |
| Скоринг зоны | `InpScoreRetest` | int | `1` | Зона совпадает с HTF re-test level |
| Скоринг зоны | `InpScoreFresh` | int | `1` | Зона свежая (первое касание) |
| Скоринг зоны | `InpScoreSecondary` | int | `-1` | Зона вторичная (уже было касание) |
| Скоринг зоны | `InpScoreOnlyAFU` | int | `-2` | В зоне только AFU, без SFU/HCS |
| Ликвидность | `InpLiqDojiTF` | ENUM_TIMEFRAMES | `PERIOD_M15` | Doji как major-ликвидность: от ТФ |
| Ликвидность | `InpLiqFVGTF` | ENUM_TIMEFRAMES | `PERIOD_M5` | Незакрытый FVG как major-ликвидность: от ТФ |
| Ликвидность | `InpBigWickLevelPct` | double | `50` | Big Wick: уровень на % тени |
| Ликвидность | `InpTrendlineTol` | double | `1.0` | Трендовая по 3 свингам: допуск, пунктов |
| Ликвидность | `InpLiqLookback` | int | `300` | Глубина карты ликвидности, свечей на ТФ |
| Ликвидность | `InpRetestLookbackD1` | int | `30` | HTF re-test levels: глубина поиска на D1, свечей |
| Ликвидность | `InpRetestLookbackH4` | int | `60` | HTF re-test levels: глубина поиска на H4, свечей |
| Ликвидность | `InpHTFBigCandleATR` | double | `1.5` | HTF re-test levels: большая свеча от N x ATR |
| Ликвидность | `InpHTFWickMinPct` | double | `20` | HTF re-test levels: тень большой свечи от % |
| Вход | `InpUseTrigH` | bool | `true` | Триггер H: HCS / HCS x2-x3 |
| Вход | `InpUseTrigN` | bool | `true` | Триггер N: Negation |
| Вход | `InpUseTrigM` | bool | `true` | Триггер M: Manipulation Cycle |
| Вход | `InpUseTrigR` | bool | `true` | Триггер R: FU re-test |
| Вход | `InpUseTrigD` | bool | `true` | Триггер D: прямой вход BIW + Doji |
| Вход | `InpHCSMaxGapBars` | int | `48` | HCS: между соседними FU серии не больше N свечей M5 |
| Вход | `InpPierceMax` | double | `5` | Manipulation Cycle: прокол до, пунктов |
| Вход | `InpPierceMaxBars` | int | `6` | Manipulation Cycle: прокол длится до N свечей M5 |
| Вход | `InpCycleTimeoutBars` | int | `12` | Точка 3 должна появиться за N свечей M5 |
| Вход | `InpCycleP1MaxBars` | int | `48` | Точка 1 ждёт точку 2 не дольше N свечей M5 |
| Вход | `InpMaxSlippage` | double | `0.30` | Проскальзывание до, пунктов |
| Вход | `InpMaxEntryDist` | double | `10` | Вход не дальше N пунктов от дальней границы зоны |
| Вход | `InpMaxDriftPct` | double | `30` | Отмена: цена ушла больше % стопа от закрытия триггера |
| Стоп и тейк | `InpStopMin` | double | `3` | Стоп от, пунктов (меньше -> расширяем) |
| Стоп и тейк | `InpStopMax` | double | `15` | Стоп до, пунктов (больше -> пропуск) |
| Стоп и тейк | `InpStopBuffer` | double | `1.0` | Буфер за True Stop, пунктов |
| Стоп и тейк | `InpStopBufferSpread` | double | `1.5` | Буфер за True Stop: N x текущий спред |
| Стоп и тейк | `InpTrueStopMerge` | double | `1.5` | True Stop: манипуляции старшего ТФ в пределах ±N пунктов |
| Стоп и тейк | `InpMinRR` | double | `1.3` | Минимальный RR |
| Стоп и тейк | `InpTPFrontRun` | double | `0.30` | Тейк раньше LAL на N пунктов |
| Стоп и тейк | `InpLALMaxDist` | double | `60` | LAL дальше N пунктов -> запасной тейк |
| Стоп и тейк | `InpFallbackRR` | double | `3.0` | Запасной тейк по RR 1:N |
| Сопровождение | `InpBEAtR` | double | `1.0` | Безубыток при +N R |
| Сопровождение | `InpBEOffset` | double | `0.5` | Безубыток + N пунктов |
| Сопровождение | `InpTrailAtPct` | double | `80` | Подтяжка после % пути до тейка |
| Сопровождение | `InpTrailToR` | double | `0.5` | Подтяжка стопа на +N R |
| Сопровождение | `InpExitOnReverse` | bool | `true` | Закрыть в плюсе при сильном развороте на M15 |
| Telegram | `InpTgToken` | string | `"" (пусто)` | Токен бота (только здесь, не в коде) |
| Telegram | `InpTgChatId` | string | `"" (пусто)` | Chat ID |
| Telegram | `InpTgDailyReport` | string | `"23:00"` | Ежедневный отчёт (время Бишкека) |
| Telegram | `InpTgSignalsNoEntry` | bool | `true` | Слать сигналы без входа (лимиты, новости...) |
| График и логи | `InpDrawZones` | bool | `true` | Рисовать зоны |
| График и логи | `InpDrawLiquidity` | bool | `true` | Рисовать ликвидность, LAL, HTF re-test levels |
| График и логи | `InpDrawSignals` | bool | `true` | Рисовать метки FU/SFU/HCS/NEG и точки 1-2-3 |
| График и логи | `InpCsvFile` | string | `"MrCasino_v4_trades.csv"` | CSV сделок (папка MQL5/Files) |
| График и логи | `InpLogVerbose` | bool | `false` | Подробный лог |

## 5. Константы в коде, которые не вынесены в input

Технические, в ТЗ их нет. Стратегию не трогают, но аудитору стоит о них знать.

| Где | Значение | Что делает |
|---|---|---|
| Строки 24–29 `BARS_*` | W1 60, D1 150, H4 300, H1 600, M15 1000, M5 1000 | Сколько свечей грузится. Ограничивает глубину поиска сигнала Bias, зон и ликвидности |
| Строки 33–39 `STR_*` | 7…1 | Сила манипуляции по ТЗ р.5. Хранится в сигнале, на выбор сигнала не влияет (выбор по приоритету триггера) |
| Строки 2158–2159 (в `CalcStop`, вызовы `MergeFUExt`) | 48 свечей H1, 30 свечей H4 | Глубина поиска теней FU старшего ТФ для сдвига True Stop. **Это числа стратегии, а не только техники; в ТЗ их нет** |
| Строка 1152 (в `AddLiq`) | 3000 | Максимум уровней в карте ликвидности |
| Строка 2681 (в `ProcessSignal`) | 900 с | Не чаще раза в 15 минут на зону — Telegram «сигнал без входа» |
| Строка 2822 (в `ManagePosition`) | 10 с | Пауза между повторами переноса стопа после ошибки |
| Строка 2920 (в `LossStreakFromHistory`) | 90 дней | Глубина истории для серии стопов при запуске |
| Строки 2420 (в `LoadNews`) и 3658 (в `OnTimer`) | 2 дня вперёд, раз в час | Окно и частота загрузки календаря |
| Строка 3486 (в `DrawLiquidity`) | 40 | Максимум уровней ликвидности на графике |

## 6. Известные ограничения

1. **Компиляция MQL5 не выполнялась, проверено только g++.** Тестер MT5 не запускался. Визуальная сверка распознавания (ТЗ р.13, шаг 2) не делалась.
2. **Код не запрещает реальный счёт.** Режим «только исследование и демо» держится на дисциплине: проверки типа счёта в коде нет, логику по заданию не меняли.
3. **ТЗ р.7, правила 3, 4 и 6 не реализованы.** Правило 3 («FU после minor — предыдущая major пока не точка разворота»), правило 4 («major, перебитая сильной манипуляцией старшего ТФ, держится») и правило 6 (вход от самой LAL по SFU/HCS) в коде отсутствуют. Правило 2 выполняется только неявно: тейк всегда ставится на ближайшую major.
4. Трендовые линии ищутся только через 3 свинга H1 (открытый вопрос ТЗ р.14).
5. В тестере календарь MT5 недоступен: новостной фильтр работает только по ручному списку `InpNewsTimes`. Telegram в тестере выключен.
6. Состояние Manipulation Cycle (точки 1–2) после перезапуска теряется. Статусы зон восстанавливаются из истории (`ReplayZone`), зоны со сделкой — из файла `used`.
7. Если позиция закрылась, пока робот выключен, строки в CSV и сообщения в Telegram не будет. Статистика этапов риска при запуске всё равно пересчитывается из истории.
8. Если CSV открыт в Excel с блокировкой, запись не пройдёт; ошибка пишется в лог.
9. Дневные лимиты считаются по дню сервера XM (с полуночи сервера), а не по Бишкеку.
10. Безубыток и подтяжка проверяются на каждом тике (это защита, не вход). Входы — только на закрытых свечах.
11. Глубина истории ограничена константами `BARS_*`. «Счёта свечей нет» в Bias (р.4) на практике означает «в пределах 150 свечей D1 и 300 свечей H4».
12. Стоимость пункта берётся из `SYMBOL_TRADE_TICK_VALUE / SYMBOL_TRADE_TICK_SIZE`; если брокер их не отдаёт, берётся $100 за пункт на лот.
13. Скорость в тестере не измерялась: зоны полностью пересчитываются на каждой новой H1/H4, карта ликвидности — на каждой новой M5.

## 7. Спорные места и принятые решения

| № | Место | Как сделано | Почему |
|---|---|---|---|
| 1 | Архитектура (р.11) | Один файл с разделами-модулями, а не отдельные .mqh | Прямое указание заказчика |
| 2 | Риск прямого входа D | Минимальный лот 0.01 | р.2 говорит «минимальный лот», р.8 — «риск 2%». Выбран более осторожный вариант |
| 3 | HCS, шаг 5: «зона BROKEN» | Ломается FU-зона №1 (HCS нет), а не вся OB-зона | В шагах 1–4 слово «зона» означает FU-зону. OB ломается закрытием H1 (р.6) |
| 4 | Bias, D1 без направления, H4 с направлением | Bias = H4, «слабый» (скор от 8, риск базовый) | В ТЗ этот случай не описан, выбран осторожный вариант |
| 5 | Bias = H4 после Negation H4 против D1 | Обычный: не сильный и не слабый | ТЗ называет «слабым» только конфликт без Negation |
| 6 | Отмена сигнала Bias | Закрытие за экстремумом последней сигнальной свечи (для HCS — последнего FU, не всей серии) | «за экстремумом сигнальной свечи» |
| 7 | Этап 2 риска | Считаются все закрытые сделки робота (по magic) на текущем счёте, демо тоже; PF по всем сделкам | В ТЗ сказано «на реале», но как считать — не сказано |
| 8 | Анти-FOMO для триггеров M15 | Проверяется последняя свеча M5 | ТЗ меряет по ATR M5; свеча M15 почти всегда больше 2×ATR M5 |
| 9 | «Свеча входа не Doji» | Doji по ТЗ р.5: свеча, снявшая ориентир, — не Doji, а AFU | Иначе молот-FU с маленьким телом отсекался бы как Doji |
| 10 | Сильный Negation, «поглощает целиком» | Диапазон [1] накрывает диапазон [2], закрытие за открытием [2] | Толкование слова «целиком» |
| 11 | Касания зоны | Новое касание считается после ухода цены на 2× ширины зоны; USED на 3-м касании | ТЗ не говорит, когда касание закончилось |
| 12 | CONFIRMED | Свеча в зоне с тенью ≥ `InpFUWickPct` (40%), закрытие не за дальней границей | «отбилась свечой с тенью» — порог взят из FU |
| 13 | Doji как major | Только с M15 и выше (`InpLiqDojiTF`) | ТЗ: карта M5–D1. Doji M5 дают слишком много шума; вынесено в input |
| 14 | Разрыв HCS на H1 и старше | 48 свечей своего ТФ | ТЗ даёт число только для M5 (48 = 4 часа); на M15 те же 4 часа = 16 свечей |
| 15 | FU №2 в HCS | Ориентир ликвидности: лой соседней свечи, лой FU №1 или свинг внутри FU-зоны; нужна тень ≥ 40% | Шаг 4 ТЗ |
| 16 | Приоритет триггеров против силы | Выбор по порядку р.8: H (HCS x3 > x2 > x1), Negation x3, N, M, R, D. Сила 7…1 из р.5 хранится, но не решает | В ТЗ FU re-test (сила 5) сильнее Negation (4), но в таблице триггеров R ниже N |
| 17 | Числа, которых нет в ТЗ (вынесены в input) | `InpZoneLookbackH4` 120, `InpZoneLookbackH1` 240, `InpLiqLookback` 300, `InpRetestLookbackD1` 30, `InpRetestLookbackH4` 60, `InpHTFBigCandleATR` 1.5, `InpHTFWickMinPct` 20, `InpTrendlineTol` 1.0, `InpCycleP1MaxBars` 48 | Нужны для работы, в ТЗ значений нет |
| 18 | Расхождение с первым заданием | Риск 2% / этап 2 — 3% / минимальный лот / потолок 4% по ТЗ на 19 страниц | В первом сообщении заказчика были 3% / 4% / 2% и проверка 6% из прежней версии ТЗ |

## 8. Проверка секретов

Проверено 17.12.2026 по рабочему дереву и по всей истории git (`git log -p --all`). Искались: токен бота Telegram (`цифры:строка`), chat_id (`-100…`, `chat_id=…`), `api.telegram.org/bot<цифры>`, слова password/passwd/пароль/api_key/secret, непустые `InpTgToken`/`InpTgChatId`, адреса e-mail, длинные строки base64.

Результат: **ничего не найдено.** Единственное совпадение — 40-значный хэш коммита (ложное срабатывание шаблона base64). `InpTgToken` и `InpTgChatId` по умолчанию пустые (строки 184–185). `TgSend:3155` не пишет в лог ни URL, ни токен, только код ответа. Автор коммитов — служебный адрес `noreply@anthropic.com`.

Токен и chat_id вписываются только в окне настроек советника в MT5 и в репозиторий не попадают.

## 9. Как повторить проверку g++

Нужны `python3` и `g++` с C++17 (Linux или macOS):

```bash
bash audit/gpp-check/run.sh
```

Скрипт переводит `mt5/MrCasino_v4.mq5` в C++, проверяет его через `g++ -fsyntax-only -Wall -Wconversion -Wfloat-conversion -Werror` и запускает два теста. На теге `v4.0-alpha`: **0 ошибок, 0 предупреждений**, все тесты дают ожидаемые значения:

- лот на $300 при риске 2%: стоп 3 → 0.02; 5, 8, 12 → 0.01; 13 → пропуск (4.3% > 4%);
- пример ТЗ р.9: стоп 3611.0 (6 п.), тейк 3629.0, RR 2.0, лот 0.01, риск $6 (2.0%), цель $12;
- SFU №2, SFU №1 (BIW), Doji со снятым ориентиром (не Doji), сильный Negation распознаются верно;
- HCS: есть серия; нет ухода на ширину FU-зоны; закрытие ниже FU №1; слишком большой разрыв — все четыре случая дают ожидаемый результат.

Чего эта проверка **не** заменяет: компиляции MetaEditor (особенности языка MQL5, встроенные функции, `#property`), работы с настоящими котировками, тестера и визуальной сверки разметки.

## 10. Что дальше (ТЗ р.13)

1. Шаг 1: открыть `mt5/MrCasino_v4.mq5` в MetaEditor на Windows-сервере, F7 — нужно 0 errors. Предупреждения записать.
2. Шаги 2–6: визуальный тестер (совпадение разметки ≥ 85%), проверка заглядывания в будущее, настройка на 9 месяцах, проверка на 3 новых месяцах, демо XM от 50 сделок.
3. Реальный счёт — только после шагов 1–6 и по решению заказчика.
