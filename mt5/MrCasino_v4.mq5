//+------------------------------------------------------------------+
//|                                                MrCasino_v4.mq5   |
//|  MrCasino v4.0 для XAUUSD (XM, символ GOLD#), MetaTrader 5        |
//|  Написан с нуля по ТЗ «робот MrCasino v4.0 для XAUUSD             |
//|  (реальный счёт XM)», разделы 1-14.                               |
//|                                                                  |
//|  Пункт ТЗ = $1 движения цены золота (3613 -> 3623 = 10 пунктов).  |
//|  Решения о входе принимаются только по закрытым свечам ([1]).     |
//|  Токен Telegram вписывается только в параметрах, не в коде.       |
//|  Один файл (по заданию); разделы названы по модулям ТЗ р.11:      |
//|  MarketData, HTFStructure, Liquidity, Manipulation, Zones, Risk,  |
//|  Execution, Reporting.                                            |
//+------------------------------------------------------------------+
#property copyright   "MrCasino"
#property version     "4.00"
#property description "MrCasino v4.0 для XAUUSD (XM GOLD#): зоны OB + FU, манипуляции, триггеры H/N/M/R/D, тейк по LAL."

#include <Trade\Trade.mqh>

#define MC_VERSION  "4.0"
#define MC_PREFIX   "MC4_"
#define BARS_W1     60
#define BARS_D1     150
#define BARS_H4     300
#define BARS_H1     600
#define BARS_M15    1000
#define BARS_M5     1000
#define EPS         0.0000001

// Сила манипуляции (ТЗ р.5): HCS x2/x3 -> HCS -> FU re-test -> Negation -> LQ grab -> SFU -> AFU
#define STR_HCSX    7
#define STR_HCS     6
#define STR_RETEST  5
#define STR_NEG     4
#define STR_LQ      3
#define STR_SFU     2
#define STR_AFU     1

// Тип FU одной свечи (ТЗ р.5), по возрастанию силы
#define FU_NONE     0   // ликвидность не снята или нет возврата за ориентир
#define FU_ATTEMPT  1   // AFU №4-7: ликвидность снята, но тень меньше InpFUWickPct
#define FU_PLAIN    2   // FU без подтипа: тоже слабый AFU
#define FU_AFU3     3   // AFU №3: тело перекрыто + длинная тень
#define FU_SFU2     4   // SFU №2: поглощение
#define FU_SFU1     5   // SFU №1: тело внутри тени (BIW)

//==================================================================
// ВХОДНЫЕ ПАРАМЕТРЫ (ТЗ р.11). Все числа ТЗ вынесены сюда.
//==================================================================
input group "Общее"
input string InpSymbol             = "GOLD#";   // Символ (на другом робот не запускается)
input long   InpMagic              = 404000;    // Магический номер
input int    InpTimezoneBishkek    = 6;         // Часовой пояс Бишкека (UTC+)
input double InpPointSize          = 1.0;       // Пункт ТЗ в цене ($1 движения золота)

input group "Риск"
input double InpRiskPct            = 2.0;       // Риск на сделку, целевой (этап 1 и обычные сигналы), %
input int    InpPhase1Trades       = 50;        // Сделок на этапе 1 (до этапа 2)
input double InpRiskStrongPct      = 3.0;       // Этап 2: риск сильных сигналов (HCS x2/x3, Negation в OB H4 по сильному Bias), %
input double InpPhase2MinPF        = 1.2;       // Этап 2 включается при Profit Factor от
input double InpRiskMaxPct         = 4.0;       // Потолок риска после округления лота (выше - пропуск), %
input double InpLotPer100          = 0.02;      // Потолок лота на каждые $100 баланса
input double InpFixedLot           = 0.0;       // Фиксированный лот (0 = авто)
input int    InpLossStreak         = 2;         // Стопов подряд -> минимальный лот до первого тейка
input double InpRiskFVGPenaltyPct  = 1.0;       // Минус к риску, если триггер оставил крупный FVG, %

input group "Лимиты"
input int    InpMaxSLPerDay        = 2;         // Стопов за день, потом торговля до завтра закрыта
input int    InpMaxTradesPerDay    = 5;         // Сделок за день (0 = без лимита)
input double InpDailyLossPct       = 7.0;       // Дневной убыток от баланса на начало дня, %
input double InpWeeklyLossPct      = 15.0;      // Недельная просадка от баланса на понедельник, %
input double InpEquityStopPct      = 70.0;      // Аварийный стоп: equity ниже % от стартового депо
input double InpStartBalance       = 300.0;     // Стартовый депозит, $

input group "Время (сервер)"
input string InpRolloverFrom       = "23:50";   // Ролловер: начало (сервер)
input string InpRolloverTo         = "01:10";   // Ролловер: конец (сервер)
input int    InpMondayDelayMin     = 60;        // Понедельник: не входить первые N минут
input string InpFridayNoEntry      = "22:00";   // Пятница: без новых сделок после (сервер)
input string InpFridayClose        = "23:30";   // Пятница: закрыть позицию в (сервер)
input int    InpNoTicksMin         = 5;         // Нет тиков N минут в торговое время -> Telegram

input group "Фильтры"
input double InpMaxSpread          = 0.50;      // Максимальный спред, пунктов
input bool   InpNewsFilter         = true;      // Фильтр новостей USD высокой важности
input int    InpNewsMinutes        = 15;        // Не входить за N минут до и после новости
input string InpNewsTimes          = "";        // Ручной список новостей (сервер): "2026.12.18 15:30;16:00"
input double InpMaxCandleATR       = 2.0;       // Анти-FOMO: свеча входа не больше N x ATR M5
input int    InpATRPeriod          = 14;        // Период ATR
input bool   InpAllowCounter       = false;     // Разрешить сделки против Bias
input int    InpCounterMinScore    = 9;         // Скор зоны для сделки против Bias, от

input group "Bias"
input int    InpWeakBiasMinScore   = 8;         // Слабый Bias: торговать зоны со скором от
input int    InpFractalBars        = 2;         // Свинг-фрактал: свечей слева и справа

input group "Свечи"
input double InpDojiBodyPct        = 25;        // Doji: тело не больше % от Range
input double InpFUWickPct          = 40;        // FU: тень не меньше % от Range
input double InpLiqMinPierce       = 0.10;      // Снятие ликвидности: прокол от, пунктов
input double InpEqualLevelTol      = 0.30;      // Равные хаи/лои: разница до, пунктов
input double InpFVGMin             = 0.30;      // FVG: разрыв от, пунктов
input double InpFVGBig             = 1.0;       // FVG «крупный»: от, пунктов
input double InpNegStrongWick2Pct  = 15;        // Сильный Negation: тень свечи [2] не больше %
input double InpNegStrongWick1Pct  = 30;        // Сильный Negation: тень свечи [1] не меньше %
input double InpBigWickPct         = 60;        // Big Wick: тень не меньше % от Range
input double InpOddWickPct         = 20;        // Odd candle: каждая тень не больше %

input group "Зоны"
input double InpZoneMaxWidth       = 10;        // Ширина зоны до, пунктов
input int    InpZoneMinScore       = 7;         // Минимальный скор зоны для сделки
input double InpZoneMaxDist        = 60;        // Держать зоны в пределах N пунктов от цены
input int    InpZoneMaxTouches     = 3;         // Касаний до статуса USED
input int    InpZonesPerSide       = 3;         // Активных зон сверху и снизу
input int    InpImpulseBars        = 3;         // Импульс: свечей одного цвета подряд
input double InpImpulseATR         = 3.0;       // Импульс: движение от N x ATR
input double InpZoneActiveMult     = 2.0;       // ACTIVE: цена ушла на N x ширину зоны
input int    InpZoneLookbackH4     = 120;       // Глубина поиска OB на H4, свечей
input int    InpZoneLookbackH1     = 240;       // Глубина поиска OB на H1, свечей

input group "Скоринг зоны"
input int    InpScoreOBH4          = 3;         // OB на H4
input int    InpScoreOBH1          = 2;         // OB на H1
input int    InpScoreFU            = 2;         // FU после OB
input int    InpScoreSFU           = 3;         // SFU после OB
input int    InpScoreHCS           = 2;         // HCS внутри OB
input int    InpScoreHCSx2         = 3;         // HCS x2/x3 внутри OB
input int    InpScoreNegation      = 2;         // Negation в зоне
input int    InpScoreBias          = 1;         // Зона по Bias
input int    InpScoreBiasStrong    = 2;         // Зона по сильному Bias
input int    InpScoreLiqSwept      = 1;         // Снята крупная ликвидность рядом с зоной
input int    InpScoreRetest        = 1;         // Зона совпадает с HTF re-test level
input int    InpScoreFresh         = 1;         // Зона свежая (первое касание)
input int    InpScoreSecondary     = -1;        // Зона вторичная (уже было касание)
input int    InpScoreOnlyAFU       = -2;        // В зоне только AFU, без SFU/HCS

input group "Ликвидность"
input ENUM_TIMEFRAMES InpLiqDojiTF = PERIOD_M15; // Doji как major-ликвидность: от ТФ
input ENUM_TIMEFRAMES InpLiqFVGTF  = PERIOD_M5;  // Незакрытый FVG как major-ликвидность: от ТФ
input double InpBigWickLevelPct    = 50;        // Big Wick: уровень на % тени
input double InpTrendlineTol       = 1.0;       // Трендовая по 3 свингам: допуск, пунктов
input int    InpLiqLookback        = 300;       // Глубина карты ликвидности, свечей на ТФ
input int    InpRetestLookbackD1   = 30;        // HTF re-test levels: глубина поиска на D1, свечей
input int    InpRetestLookbackH4   = 60;        // HTF re-test levels: глубина поиска на H4, свечей
input double InpHTFBigCandleATR    = 1.5;       // HTF re-test levels: большая свеча от N x ATR
input double InpHTFWickMinPct      = 20;        // HTF re-test levels: тень большой свечи от %

input group "Вход"
input bool   InpUseTrigH           = true;      // Триггер H: HCS / HCS x2-x3
input bool   InpUseTrigN           = true;      // Триггер N: Negation
input bool   InpUseTrigM           = true;      // Триггер M: Manipulation Cycle
input bool   InpUseTrigR           = true;      // Триггер R: FU re-test
input bool   InpUseTrigD           = true;      // Триггер D: прямой вход BIW + Doji
input int    InpHCSMaxGapBars      = 48;        // HCS: между соседними FU серии не больше N свечей M5
input double InpPierceMax          = 5;         // Manipulation Cycle: прокол до, пунктов
input int    InpPierceMaxBars      = 6;         // Manipulation Cycle: прокол длится до N свечей M5
input int    InpCycleTimeoutBars   = 12;        // Точка 3 должна появиться за N свечей M5
input int    InpCycleP1MaxBars     = 48;        // Точка 1 ждёт точку 2 не дольше N свечей M5
input double InpMaxSlippage        = 0.30;      // Проскальзывание до, пунктов
input double InpMaxEntryDist       = 10;        // Вход не дальше N пунктов от дальней границы зоны
input double InpMaxDriftPct        = 30;        // Отмена: цена ушла больше % стопа от закрытия триггера

input group "Стоп и тейк"
input double InpStopMin            = 3;         // Стоп от, пунктов (меньше -> расширяем)
input double InpStopMax            = 15;        // Стоп до, пунктов (больше -> пропуск)
input double InpStopBuffer         = 1.0;       // Буфер за True Stop, пунктов
input double InpStopBufferSpread   = 1.5;       // Буфер за True Stop: N x текущий спред
input double InpTrueStopMerge      = 1.5;       // True Stop: манипуляции старшего ТФ в пределах ±N пунктов
input double InpMinRR              = 1.3;       // Минимальный RR
input double InpTPFrontRun         = 0.30;      // Тейк раньше LAL на N пунктов
input double InpLALMaxDist         = 60;        // LAL дальше N пунктов -> запасной тейк
input double InpFallbackRR         = 3.0;       // Запасной тейк по RR 1:N

input group "Сопровождение"
input double InpBEAtR              = 1.0;       // Безубыток при +N R
input double InpBEOffset           = 0.5;       // Безубыток + N пунктов
input double InpTrailAtPct         = 80;        // Подтяжка после % пути до тейка
input double InpTrailToR           = 0.5;       // Подтяжка стопа на +N R
input bool   InpExitOnReverse      = true;      // Закрыть в плюсе при сильном развороте на M15

input group "Telegram"
input string InpTgToken            = "";        // Токен бота (только здесь, не в коде)
input string InpTgChatId           = "";        // Chat ID
input string InpTgDailyReport      = "23:00";   // Ежедневный отчёт (время Бишкека)
input bool   InpTgSignalsNoEntry   = true;      // Слать сигналы без входа (лимиты, новости...)

input group "График и логи"
input bool   InpDrawZones          = true;      // Рисовать зоны
input bool   InpDrawLiquidity      = true;      // Рисовать ликвидность, LAL, HTF re-test levels
input bool   InpDrawSignals        = true;      // Рисовать метки FU/SFU/HCS/NEG и точки 1-2-3
input string InpCsvFile            = "MrCasino_v4_trades.csv"; // CSV сделок (папка MQL5/Files)
input bool   InpLogVerbose         = false;     // Подробный лог

//==================================================================
// ТИПЫ
//==================================================================
enum ENUM_ZSTATUS { ZS_NEW = 0, ZS_ACTIVE = 1, ZS_CONFIRMED = 2, ZS_USED = 3, ZS_BROKEN = 4 };

struct Zone
{
   string          key;
   int             dir;        // +1 BUY, -1 SELL
   ENUM_TIMEFRAMES tf;         // ТФ Order Block
   datetime        obTime;
   datetime        tStart;     // с этого времени зона живёт (после первого FU)
   double          lo;         // границы зоны: тело OB (или тело FU M15 после уточнения)
   double          hi;
   double          obLo;       // OB целиком, с тенями
   double          obHi;
   bool            refined;
   int             fuType;     // лучший FU после OB
   datetime        fuTime;
   ENUM_TIMEFRAMES fuTf;
   double          fuExt;      // экстремум FU (низ тени для BUY)
   double          fuEdge;     // край тела FU (тень FU = fuExt..fuEdge)
   double          fuFar;      // противоположный край свечи FU (цель точки 4)
   int             hcsCount;
   bool            negation;
   bool            liqSwept;
   bool            retest;
   int             baseScore;  // скор без Bias и касаний
   string          scoreText;
   ENUM_ZSTATUS    status;
   int             touches;
   bool            inside;     // цена сейчас в зоне (идёт касание)
   bool            traded;
   datetime        lastNoEntry;
   // Manipulation Cycle (ТЗ р.8)
   int             cyc;        // 0 нет, 1 точка 1, 2 точка 2
   double          cycPrev;    // Prev. LOW / Prev. HIGH
   double          cycP2;      // экстремум точки 2
   datetime        cycP2Time;
   int             cycBars;
   int             cycBelow;
};

struct LiqLevel
{
   double   price;
   int      type;     // +1: над хаями (buy-stops, цель BUY), -1: под лоями (sell-stops, цель SELL)
   bool     major;
   string   src;
   datetime t;
};

struct Retest
{
   bool            valid;
   int             dir;       // -1 медвежий сценарий (продажи), +1 бычий (покупки)
   ENUM_TIMEFRAMES tf;
   datetime        t;
   double          lv[4];     // Level #1..#4
};

struct Signal
{
   bool            ok;
   string          trig;      // H, N, M, R, D
   string          text;
   int             dir;
   int             strength;  // 7..1 по ТЗ р.5
   int             prio;      // порядок триггеров ТЗ р.8: H > N > M > R > D
   int             hcs;
   bool            negH4;     // Negation (для риска 4% в OB H4)
   int             zi;
   ENUM_TIMEFRAMES tf;
   datetime        barTime;
   double          trigClose;
   double          stopBase;
   double          stopExtra;
   bool            candleDoji;
   bool            bigFVG;
};

struct TradeInfo
{
   bool     active;
   long     posId;
   int      dir;
   string   trig;
   int      score;
   double   entry;
   double   sl;
   double   tp;
   double   rDist;
   double   lot;
   double   riskPct;
   double   riskMoney;
   string   trigText;     // описание триггера
   string   scoreText;    // слагаемые скора зоны
   string   biasText;     // Bias и его сила на момент входа
   datetime trigClose;    // время закрытия триггерной свечи
   string   zoneText;
};

//==================================================================
// ГЛОБАЛЬНЫЕ ПЕРЕМЕННЫЕ
//==================================================================
CTrade    g_trade;
string    g_sym = "";
int       g_digits = 2;
double    g_point = 0.01;
double    g_tickSize = 0.01;
bool      g_isTester = false;
bool      g_isVisual = false;
bool      g_draw = true;

MqlRates  g_w1[], g_d1[], g_h4[], g_h1[], g_m15[], g_m5[];
datetime  g_tW1 = 0, g_tD1 = 0, g_tH4 = 0, g_tH1 = 0, g_tM15 = 0, g_tM5 = 0;
double    g_m5MaxH[], g_m5MinL[];
double    g_h1MaxH[], g_h1MinL[], g_h1MaxC[], g_h1MinC[];
double    g_d1MaxH[], g_d1MinL[], g_d1MaxC[], g_d1MinC[];

Zone      g_zones[];
LiqLevel  g_liq[];
Retest    g_rt[2];
string    g_usedKeys[];
string    g_brokenKeys[];
string    g_loggedKeys[];

int       g_biasD1 = 0, g_biasH4 = 0, g_bias = 0;
bool      g_biasStrong = false;          // D1 и H4 совпали
bool      g_biasWeak = false;            // конфликт D1/H4 без Negation H4: риск базовый, зоны от InpWeakBiasMinScore
string    g_biasText = "нет данных";

int       g_closedTrades = 0;            // закрытых сделок робота на счёте (этапы риска, ТЗ р.2)
double    g_grossProfit = 0, g_grossLoss = 0;

double    g_dayStartBal = 0, g_weekStartBal = 0, g_peakBal = 0;
datetime  g_dayStart = 0, g_weekStart = 0;
int       g_slToday = 0, g_tradesToday = 0, g_lossStreak = 0;
bool      g_dayStopped = false, g_weekStopped = false, g_emergency = false;
string    g_dayStopReason = "";
string    g_closeReason = "";

datetime  g_lastTickTime = 0;
bool      g_noQuotesSent = false;
datetime  g_news[];
int       g_newsDaily[];
datetime  g_newsLoaded = 0;
bool      g_calendarWarned = false;

int       g_minRollFrom = -1, g_minRollTo = -1, g_minFriNoEntry = -1, g_minFriClose = -1, g_minReport = -1;
int       g_lastReportDay = -1;
datetime  g_lastModifyFail = 0;
bool      g_dataWarned = false;
TradeInfo g_ti;

//==================================================================
// УТИЛИТЫ
//==================================================================
int    IMax(int a, int b)     { return a > b ? a : b; }
int    IMin(int a, int b)     { return a < b ? a : b; }
double PT(double pts)         { return pts * InpPointSize; }
double ToPts(double px)       { return InpPointSize > 0 ? px / InpPointSize : px; }
string F1(double v)           { return DoubleToString(v, 1); }
string F2(double v)           { return DoubleToString(v, 2); }
string FP(double px)          { return DoubleToString(px, g_digits); }
string I2S(long v)            { return IntegerToString(v); }
string SignedInt(int v)       { return (v >= 0 ? "+" : "") + IntegerToString(v); }
string DirStr(int d)          { return d > 0 ? "BUY" : (d < 0 ? "SELL" : "NONE"); }
void   LogMsg(string s)       { Print("[MC4] ", s); }
void   LogSkip(string what, string why) { Print("[MC4] ПРОПУСК ", what, ": ", why); }

string TfStr(ENUM_TIMEFRAMES tf)
{
   switch(tf)
   {
      case PERIOD_M5:  return "M5";
      case PERIOD_M15: return "M15";
      case PERIOD_H1:  return "H1";
      case PERIOD_H4:  return "H4";
      case PERIOD_D1:  return "D1";
      case PERIOD_W1:  return "W1";
      default:         return EnumToString(tf);
   }
}

string StatusStr(ENUM_ZSTATUS s)
{
   switch(s)
   {
      case ZS_NEW:       return "NEW";
      case ZS_ACTIVE:    return "ACTIVE";
      case ZS_CONFIRMED: return "CONFIRMED";
      case ZS_USED:      return "USED";
      default:           return "BROKEN";
   }
}

string FUName(int t)
{
   switch(t)
   {
      case FU_SFU1:    return "SFU №1 (BIW)";
      case FU_SFU2:    return "SFU №2 (поглощение)";
      case FU_AFU3:    return "AFU №3";
      case FU_PLAIN:   return "AFU (FU без подтипа)";
      case FU_ATTEMPT: return "AFU №4-7";
      default:         return "нет";
   }
}

double NormPrice(double p)
{
   if(g_tickSize > 0) p = MathRound(p / g_tickSize) * g_tickSize;
   return NormalizeDouble(p, g_digits);
}

bool InList(const string &arr[], string key)
{
   int n = ArraySize(arr);
   for(int i = 0; i < n; i++)
      if(arr[i] == key) return true;
   return false;
}

void AddToList(string &arr[], string key, int maxSize)
{
   if(InList(arr, key)) return;
   int n = ArraySize(arr);
   if(n >= maxSize)
   {
      // сдвигаем: старые ключи уходят
      for(int i = 1; i < n; i++) arr[i - 1] = arr[i];
      n--;
      ArrayResize(arr, n);
   }
   ArrayResize(arr, n + 1);
   arr[n] = key;
}

//------------------------------------------------------------------
// Время. Сервер XM = GMT+2 (летом GMT+3), Бишкек = UTC+6.
//------------------------------------------------------------------
int MinOfDay(datetime t)  { MqlDateTime s; TimeToStruct(t, s); return s.hour * 60 + s.min; }
int DowOf(datetime t)     { MqlDateTime s; TimeToStruct(t, s); return s.day_of_week; }

datetime DayStartOf(datetime t)
{
   long x = (long)t;
   return (datetime)(x - x % 86400);
}

datetime WeekStartOf(datetime t)
{
   datetime d = DayStartOf(t);
   int back = (DowOf(d) + 6) % 7;            // понедельник = 0
   return (datetime)((long)d - (long)back * 86400);
}

int ParseHHMM(string s)
{
   string t = s;
   StringTrimLeft(t);
   StringTrimRight(t);
   string p[];
   if(StringSplit(t, ':', p) != 2) return -1;
   int h = (int)StringToInteger(p[0]);
   int m = (int)StringToInteger(p[1]);
   if(h < 0 || h > 23 || m < 0 || m > 59) return -1;
   return h * 60 + m;
}

string HHMM(int minutes)
{
   return StringFormat("%02d:%02d", minutes / 60, minutes % 60);
}

// Летнее время США: со 2-го воскресенья марта до 1-го воскресенья ноября
bool IsUSDST(datetime t)
{
   MqlDateTime s;
   TimeToStruct(t, s);
   if(s.mon < 3 || s.mon > 11) return false;
   if(s.mon > 3 && s.mon < 11) return true;
   MqlDateTime f = s;
   f.day = 1; f.hour = 0; f.min = 0; f.sec = 0;
   MqlDateTime fs;
   TimeToStruct(StructToTime(f), fs);
   int firstSunday = 1 + (7 - fs.day_of_week) % 7;
   if(s.mon == 3) return s.day >= firstSunday + 7;
   return s.day < firstSunday;
}

int ServerGMTOffset()
{
   if(!g_isTester)
   {
      long diff = (long)TimeTradeServer() - (long)TimeGMT();
      return (int)MathRound((double)diff / 3600.0);
   }
   // в тестере TimeGMT() не настоящий: XM = GMT+2, летом (DST США) GMT+3
   return IsUSDST(TimeCurrent()) ? 3 : 2;
}

datetime ServerNow()
{
   return g_isTester ? TimeCurrent() : TimeTradeServer();
}

datetime ToBishkek(datetime server)
{
   return (datetime)((long)server + (long)(InpTimezoneBishkek - ServerGMTOffset()) * 3600);
}

string BishkekStr(datetime server)
{
   return TimeToString(ToBishkek(server), TIME_DATE | TIME_MINUTES);
}

bool InRollover(int m)
{
   if(g_minRollFrom < 0 || g_minRollTo < 0) return false;
   if(g_minRollFrom > g_minRollTo) return m >= g_minRollFrom || m < g_minRollTo;
   return m >= g_minRollFrom && m < g_minRollTo;
}

//==================================================================
// МОДУЛЬ 4. Manipulation: свечи в цифрах, FU, SFU, AFU, HCS, Negation (ТЗ р.5, р.8).
// Массивы - как серии: [1] последняя закрытая.
// dir = +1 бычий вариант, -1 медвежий (зеркально).
//==================================================================
double CRange(const MqlRates &c)  { return c.high - c.low; }
double CBody(const MqlRates &c)   { return MathAbs(c.close - c.open); }
double CBodyHi(const MqlRates &c) { return MathMax(c.open, c.close); }
double CBodyLo(const MqlRates &c) { return MathMin(c.open, c.close); }
double CUpWick(const MqlRates &c) { return c.high - CBodyHi(c); }
double CDnWick(const MqlRates &c) { return CBodyLo(c) - c.low; }
bool   CIsDir(const MqlRates &c, int d) { return d > 0 ? c.close > c.open : c.close < c.open; }
// экстремум со стороны манипуляции: для BUY низ, для SELL верх
double CExt(const MqlRates &c, int d)    { return d > 0 ? c.low : c.high; }
double COpp(const MqlRates &c, int d)    { return d > 0 ? c.high : c.low; }
double CWick(const MqlRates &c, int d)   { return d > 0 ? CDnWick(c) : CUpWick(c); }
double CEdgeIn(const MqlRates &c, int d) { return d > 0 ? CBodyLo(c) : CBodyHi(c); }
double Pct(double part, double whole)    { return whole > 0 ? part / whole * 100.0 : 0.0; }
// a дальше b в сторону манипуляции (для BUY - ниже)
bool   Beyond(double a, double b, int d) { return d > 0 ? a < b : a > b; }

bool IsDoji(const MqlRates &c)
{
   double rg = CRange(c);
   return rg > 0 && CBody(c) <= rg * InpDojiBodyPct / 100.0;
}

bool Swept(double ext, double ref, int d)
{
   return d > 0 ? ext < ref - PT(InpLiqMinPierce) : ext > ref + PT(InpLiqMinPierce);
}

// Doji по ТЗ р.5: маленькое тело и свеча не сняла ни одного ориентира ликвидности
// (Low/High соседней свечи [2]). Сняла - это AFU, а не Doji
bool IsTrueDoji(const MqlRates &r[], int i)
{
   int n = ArraySize(r);
   if(i < 0 || i >= n || !IsDoji(r[i])) return false;
   if(i + 1 >= n) return true;
   return !Swept(r[i].low, r[i + 1].low, 1) && !Swept(r[i].high, r[i + 1].high, -1);
}

// «100% Doji»: вся свеча внутри тела соседней
bool Is100Doji(const MqlRates &r[], int i)
{
   int n = ArraySize(r);
   if(!IsTrueDoji(r, i)) return false;
   if(i + 1 < n && r[i].high <= CBodyHi(r[i + 1]) && r[i].low >= CBodyLo(r[i + 1])) return true;
   if(i - 1 >= 1 && r[i].high <= CBodyHi(r[i - 1]) && r[i].low >= CBodyLo(r[i - 1])) return true;
   return false;
}

bool Reclaimed(double cls, double ref, int d)
{
   return d > 0 ? cls > ref : cls < ref;
}

// FU свечи i относительно ориентира ref (ТЗ р.5)
int FUTypeRef(const MqlRates &r[], int i, int d, double ref)
{
   int n = ArraySize(r);
   if(i < 1 || i + 1 >= n) return FU_NONE;
   MqlRates c = r[i];
   double rg = CRange(c);
   if(rg <= 0) return FU_NONE;
   if(!Swept(CExt(c, d), ref, d)) return FU_NONE;          // ликвидность не снята
   if(!Reclaimed(c.close, ref, d)) return FU_NONE;         // не закрылась обратно за ориентир
   if(Pct(CWick(c, d), rg) < InpFUWickPct) return FU_ATTEMPT;
   MqlRates p = r[i + 1];
   double bLo = CBodyLo(c), bHi = CBodyHi(c);
   // SFU №1 (BIW): тело [1] целиком внутри тени [2]
   if(d > 0 && CDnWick(p) > 0 && bLo >= p.low && bHi <= CBodyLo(p)) return FU_SFU1;
   if(d < 0 && CUpWick(p) > 0 && bHi <= p.high && bLo >= CBodyHi(p)) return FU_SFU1;
   // SFU №2: тело [1] поглощает тело [2], Close[1] за Open[2]
   if(CIsDir(c, d) && bLo <= CBodyLo(p) && bHi >= CBodyHi(p) && CBody(c) > CBody(p) && Reclaimed(c.close, p.open, d))
      return FU_SFU2;
   // AFU №3: тело перекрыто + длинная тень
   if(bLo <= CBodyHi(p) && bHi >= CBodyLo(p)) return FU_AFU3;
   return FU_PLAIN;
}

// FU с ориентиром = экстремум предыдущей свечи [2]
int FUType(const MqlRates &r[], int i, int d)
{
   int n = ArraySize(r);
   if(i < 1 || i + 1 >= n) return FU_NONE;
   return FUTypeRef(r, i, d, CExt(r[i + 1], d));
}

bool IsSFU(int t) { return t == FU_SFU1 || t == FU_SFU2; }

// 3 Candle FU: ликвидность сняла свеча [2], свеча [1] закрылась за ориентиром и за телом [2]
bool ThreeCandleFU(const MqlRates &r[], int i, int d)
{
   int n = ArraySize(r);
   if(i < 1 || i + 2 >= n) return false;
   double ref = CExt(r[i + 2], d);
   if(!Swept(CExt(r[i + 1], d), ref, d)) return false;
   if(!Reclaimed(r[i].close, ref, d)) return false;
   return d > 0 ? r[i].close > CBodyHi(r[i + 1]) : r[i].close < CBodyLo(r[i + 1]);
}

// Negation (ТЗ р.5): 0 нет, 1 обычный, 2 сильный. d - направление отрицающей свечи [1]
int NegationType(const MqlRates &r[], int i, int d)
{
   int n = ArraySize(r);
   if(i < 1 || i + 2 >= n) return 0;
   MqlRates a = r[i + 1];   // [2]: манипуляция против нас
   MqlRates b = r[i];       // [1]: отрицающая
   double ref = CExt(r[i + 2], d);
   if(!CIsDir(a, -d)) return 0;
   if(!Swept(CExt(a, d), ref, d)) return 0;
   if(Reclaimed(a.close, ref, d)) return 0;                 // [2] закрылась за ориентиром
   double ra = CRange(a), rb = CRange(b);
   if(ra <= 0 || rb <= 0) return 0;
   bool engulf = d > 0 ? (b.low <= a.low && b.high >= a.high && b.close > a.open)
                       : (b.high >= a.high && b.low <= a.low && b.close < a.open);
   if(CIsDir(b, d) && engulf && Pct(CWick(a, d), ra) <= InpNegStrongWick2Pct && Pct(CWick(b, d), rb) >= InpNegStrongWick1Pct)
      return 2;
   double mid = (a.open + a.close) / 2.0;
   if(Swept(CExt(b, d), CExt(a, d), d) && Reclaimed(b.close, mid, d) && !engulf) return 1;
   return 0;
}

// Negation x3: Negation отрицается следующей свечой. Сигнал по третьей свече
bool NegationX3(const MqlRates &r[], int i, int d)
{
   return NegationType(r, i, d) > 0 && NegationType(r, i + 1, -d) > 0;
}

// Сколько свечей ТФ допускается между соседними FU серии HCS (ТЗ р.8, шаг 6):
// 48 свечей M5 = 4 часа; на M15 - те же 4 часа. На H1 и старше ТЗ числа не даёт - берём 48 свечей ТФ
int HCSGap(ENUM_TIMEFRAMES tf)
{
   int sec = PeriodSeconds(tf);
   if(sec <= PeriodSeconds(PERIOD_M15))
      return IMax(3, InpHCSMaxGapBars * PeriodSeconds(PERIOD_M5) / IMax(1, sec));
   return IMax(3, InpHCSMaxGapBars);
}

// Шаг 4 HCS: свеча возврата i сама FU - снимает ликвидность (Low соседней свечи,
// Low FU №1 или свинг внутри FU-зоны №1) и закрывается обратно
bool HCSReturnFU(const MqlRates &r[], int i, int d, int m, double zExt, double zEdge)
{
   if(FUType(r, i, d) >= FU_PLAIN) return true;
   if(FUTypeRef(r, i, d, zExt) >= FU_PLAIN) return true;
   for(int k = i + 1; k < m; k++)
   {
      double lv = CExt(r[k], d);
      bool inFU = d > 0 ? (lv <= zEdge && lv >= zExt) : (lv >= zEdge && lv <= zExt);
      if(!inFU || !IsSwing(r, k, InpFractalBars, -d)) continue;
      if(FUTypeRef(r, i, d, lv) >= FU_PLAIN) return true;
   }
   return false;
}

// HCS пошагово (ТЗ р.8): FU на свече i перетестировал FU-зону прошлого FU m
// (FU-зона = тень от экстремума до края тела). Возвращает m или -1
int HCSPrev(const MqlRates &r[], int i, int d, int maxGap)
{
   int n = ArraySize(r);
   if(i < 1 || i + 2 >= n) return -1;
   // свеча i без тени FU (>= InpFUWickPct) не может быть FU №2 - быстрый выход
   if(Pct(CWick(r[i], d), CRange(r[i])) < InpFUWickPct) return -1;
   double ext = CExt(r[i], d);
   int maxM = IMin(n - 2, i + maxGap + 1);
   for(int m = i + 2; m <= maxM; m++)
   {
      if(FUType(r, m, d) < FU_PLAIN) continue;
      double zExt = CExt(r[m], d);
      double zEdge = CEdgeIn(r[m], d);
      double w = MathAbs(zEdge - zExt);
      if(w <= 0) continue;
      // 3. свеча возврата зашла в FU-зону №1 (тенью или телом)
      if(d > 0 ? ext > zEdge : ext < zEdge) continue;
      // 5. FU №2 закрылась за экстремумом FU №1 -> HCS нет
      if(Beyond(r[i].close, zExt, d)) continue;
      bool left = false, broken = false;
      for(int k = i + 1; k < m; k++)
      {
         // 2. между FU цена ушла от FU-зоны минимум на её ширину
         if(d > 0 ? r[k].high >= zEdge + w : r[k].low <= zEdge - w) left = true;
         // закрытие за экстремумом FU №1 - FU-зона сломана (шаг 5)
         if(Beyond(r[k].close, zExt, d)) broken = true;
      }
      if(broken || !left) continue;
      // 4. свеча возврата сама FU
      if(HCSReturnFU(r, i, d, m, zExt, zEdge)) return m;
   }
   return -1;
}

// Серия HCS: 1 = HCS, 2 = HCS x2, 3 = HCS x3 (шаг 6). FU №1 серии должен быть SFU или AFU №3 (шаг 1).
// first - индекс FU №1, ext - самый дальний экстремум всей серии (стоп, шаг 7)
int HCSSeries(const MqlRates &r[], int i, int d, int maxGap, int &first, double &ext)
{
   first = -1;
   ext = 0;
   int idx[4];
   idx[0] = i;
   int len = 0, cur = i;
   while(len < 3)
   {
      int m = HCSPrev(r, cur, d, maxGap);
      if(m < 0) break;
      len++;
      idx[len] = m;
      cur = m;
   }
   for(int k = len; k >= 1; k--)
   {
      if(FUType(r, idx[k], d) < FU_AFU3) continue;
      first = idx[k];
      ext = CExt(r[i], d);
      for(int j = 0; j <= k; j++)
         if(Beyond(CExt(r[idx[j]], d), ext, d)) ext = CExt(r[idx[j]], d);
      return k;
   }
   return 0;
}

int HCSCount(const MqlRates &r[], int i, int d, int maxGap)
{
   int f;
   double e;
   return HCSSeries(r, i, d, maxGap, f, e);
}

// Свинг-фрактал: side +1 хай, -1 лой. Справа только закрытые свечи
bool IsSwing(const MqlRates &r[], int i, int w, int side)
{
   int n = ArraySize(r);
   if(i - w < 1 || i + w >= n) return false;
   for(int k = 1; k <= w; k++)
   {
      if(side > 0)
      {
         if(r[i - k].high >= r[i].high || r[i + k].high > r[i].high) return false;
      }
      else
      {
         if(r[i - k].low <= r[i].low || r[i + k].low < r[i].low) return false;
      }
   }
   return true;
}

double ATRAt(const MqlRates &r[], int i, int period)
{
   int n = ArraySize(r);
   if(period < 1 || i < 0 || i + period >= n) return 0;
   double s = 0;
   for(int k = i; k < i + period; k++)
      s += MathMax(r[k].high, r[k + 1].close) - MathMin(r[k].low, r[k + 1].close);
   return s / period;
}

//==================================================================
// МОДУЛЬ 1. MarketData: свечи всех ТФ, решения только по закрытым
//==================================================================
bool LoadRates(ENUM_TIMEFRAMES tf, MqlRates &r[], int count)
{
   ArraySetAsSeries(r, true);
   int got = CopyRates(g_sym, tf, 0, count, r);
   if(got <= 0)
   {
      ArrayResize(r, 0);
      return false;
   }
   return true;
}

// Накопленные экстремумы закрытых свечей: mx[k] = max high свечей k..1
void BuildSuffixHL(const MqlRates &r[], double &mx[], double &mn[])
{
   int n = ArraySize(r);
   ArrayResize(mx, n);
   ArrayResize(mn, n);
   if(n == 0) return;
   mx[0] = -DBL_MAX;
   mn[0] = DBL_MAX;
   for(int k = 1; k < n; k++)
   {
      mx[k] = MathMax(mx[k - 1], r[k].high);
      mn[k] = MathMin(mn[k - 1], r[k].low);
   }
}

void BuildSuffixC(const MqlRates &r[], double &mx[], double &mn[])
{
   int n = ArraySize(r);
   ArrayResize(mx, n);
   ArrayResize(mn, n);
   if(n == 0) return;
   mx[0] = -DBL_MAX;
   mn[0] = DBL_MAX;
   for(int k = 1; k < n; k++)
   {
      mx[k] = MathMax(mx[k - 1], r[k].close);
      mn[k] = MathMin(mn[k - 1], r[k].close);
   }
}

// Самая старая закрытая свеча (индекс >= 1), открывшаяся не раньше t. -1 если нет
int OldestIdxSince(const MqlRates &r[], datetime t)
{
   int n = ArraySize(r);
   if(n < 2 || r[1].time < t) return -1;
   int lo = 1, hi = n - 1;
   while(lo < hi)
   {
      int mid = (lo + hi + 1) / 2;
      if(r[mid].time >= t) lo = mid;
      else hi = mid - 1;
   }
   return lo;
}

// Максимум (type +1) или минимум (type -1) цены по закрытым свечам после времени t
double ExtremeSince(datetime t, int type)
{
   double ext = type > 0 ? -DBL_MAX : DBL_MAX;
   int n5 = ArraySize(g_m5);
   if(n5 < 2) return ext;
   int k = OldestIdxSince(g_m5, t);
   if(k >= 1) ext = type > 0 ? MathMax(ext, g_m5MaxH[k]) : MathMin(ext, g_m5MinL[k]);
   if(t >= g_m5[n5 - 1].time) return ext;
   // старше покрытия M5: H1, затем D1 (только свечи, открывшиеся после t)
   int nh = ArraySize(g_h1);
   if(nh >= 2)
   {
      k = OldestIdxSince(g_h1, t);
      if(k >= 1) ext = type > 0 ? MathMax(ext, g_h1MaxH[k]) : MathMin(ext, g_h1MinL[k]);
      if(t >= g_h1[nh - 1].time) return ext;
   }
   int nd = ArraySize(g_d1);
   if(nd >= 2)
   {
      k = OldestIdxSince(g_d1, t);
      if(k >= 1) ext = type > 0 ? MathMax(ext, g_d1MaxH[k]) : MathMin(ext, g_d1MinL[k]);
   }
   return ext;
}

// Цена прошла за уровень после t (уровень снят)
bool LevelTaken(datetime t, double lv, int type)
{
   double ext = ExtremeSince(t, type);
   return type > 0 ? ext > lv : ext < lv;
}

// Было ли закрытие H1 за уровнем после t: d > 0 - ниже уровня, d < 0 - выше
bool H1CloseBeyondSince(datetime t, double level, int d)
{
   int nh = ArraySize(g_h1);
   if(nh >= 2)
   {
      int k = OldestIdxSince(g_h1, t);
      if(k >= 1 && (d > 0 ? g_h1MinC[k] < level : g_h1MaxC[k] > level)) return true;
      if(t >= g_h1[nh - 1].time) return false;
   }
   int nd = ArraySize(g_d1);
   if(nd >= 2)
   {
      // закрытие D1 = закрытие последней H1 этого дня
      int k = OldestIdxSince(g_d1, t);
      if(k >= 1 && (d > 0 ? g_d1MinC[k] < level : g_d1MaxC[k] > level)) return true;
   }
   return false;
}

bool NewBar(ENUM_TIMEFRAMES tf, datetime &last)
{
   datetime t = iTime(g_sym, tf, 0);
   if(t == 0 || t == last) return false;
   last = t;
   return true;
}

bool DataReady()
{
   return ArraySize(g_m5) > 100 && ArraySize(g_m15) > 100 && ArraySize(g_h1) > 100 &&
          ArraySize(g_h4) > 60 && ArraySize(g_d1) > 40 && ArraySize(g_w1) > 2;
}

//==================================================================
// МОДУЛЬ 2. HTFStructure: Bias (ТЗ р.4)
//==================================================================
// Последний сильный сигнал ТФ: SFU, Negation или HCS (ТЗ р.4, п.1). Счёта свечей нет:
// сигнал действует, пока его не отменит рынок - закрытие за экстремумом сигнальной свечи
// (за тенью FU) или новый сильный сигнал в обратную сторону (он тогда и есть последний).
// Возвращает направление (0 - сигнала нет), cancelled = сигнал отменён закрытием
int LastStrongSignal(const MqlRates &r[], ENUM_TIMEFRAMES tf, string &what, bool &cancelled)
{
   int n = ArraySize(r);
   int gap = HCSGap(tf);
   what = "";
   cancelled = false;
   for(int i = 1; i + 3 < n; i++)
   {
      int found = 0;
      string w = "";
      bool conflict = false;
      for(int d = -1; d <= 1; d += 2)
      {
         string ww = "";
         if(HCSCount(r, i, d, gap) > 0) ww = "HCS";
         else if(NegationType(r, i, d) > 0) ww = "Negation";
         else if(IsSFU(FUType(r, i, d))) ww = "SFU";
         if(ww == "") continue;
         if(found != 0) conflict = true;
         found = d;
         w = ww;
      }
      if(found == 0 || conflict) continue;
      what = w + " " + TimeToString(r[i].time, TIME_DATE | (tf == PERIOD_D1 ? 0 : TIME_MINUTES));
      double ext = CExt(r[i], found);
      for(int k = i - 1; k >= 1; k--)
         if(Beyond(r[k].close, ext, found)) { cancelled = true; break; }
      return found;
   }
   return 0;
}

// Структура: два последних свинг-хая и лоя (фрактал 2+2). Растут -> BUY, падают -> SELL
int StructureBias(const MqlRates &r[])
{
   double h[2], l[2];
   int hc = 0, lc = 0;
   int n = ArraySize(r), w = InpFractalBars;
   for(int i = 1 + w; i < n - w && (hc < 2 || lc < 2); i++)
   {
      if(hc < 2 && IsSwing(r, i, w, 1))  { h[hc] = r[i].high; hc++; }
      if(lc < 2 && IsSwing(r, i, w, -1)) { l[lc] = r[i].low;  lc++; }
   }
   if(hc < 2 || lc < 2) return 0;
   if(h[0] > h[1] && l[0] > l[1]) return 1;
   if(h[0] < h[1] && l[0] < l[1]) return -1;
   return 0;
}

bool InOB(const Zone &z, double ext);

// Negation на H4 против D1 внутри OB H4 в пределах текущей свечи D1
bool H4NegationInOB(int d)
{
   int n = ArraySize(g_h4);
   if(n < 5 || ArraySize(g_d1) < 1) return false;
   datetime d0 = g_d1[0].time;
   int nz = ArraySize(g_zones);
   for(int i = 1; i + 2 < n && g_h4[i].time >= d0; i++)
   {
      if(NegationType(g_h4, i, d) == 0) continue;
      double ext = d > 0 ? MathMin(g_h4[i].low, g_h4[i + 1].low) : MathMax(g_h4[i].high, g_h4[i + 1].high);
      for(int q = 0; q < nz; q++)
         if(g_zones[q].tf == PERIOD_H4 && g_zones[q].dir == d && InOB(g_zones[q], ext)) return true;
   }
   return false;
}

// Голос одного ТФ: сигнал (если не отменён), иначе структура по свингам
int TFVoice(const MqlRates &r[], ENUM_TIMEFRAMES tf, string &txt)
{
   string w = "";
   bool cancelled = false;
   int s = LastStrongSignal(r, tf, w, cancelled);
   if(s != 0 && !cancelled)
   {
      txt = w;
      return s;
   }
   int st = StructureBias(r);
   txt = (s != 0 ? w + " отменён, " : "") + "структура";
   return st;
}

// Bias (ТЗ р.4). Старшие ТФ берутся только по закрытым свечам ([1] и старше)
void ComputeBias()
{
   if(ArraySize(g_d1) < 20 || ArraySize(g_h4) < 20) return;
   string wD1 = "", wH4 = "";
   g_biasD1 = TFVoice(g_d1, PERIOD_D1, wD1);
   g_biasH4 = TFVoice(g_h4, PERIOD_H4, wH4);
   int prev = g_bias;
   bool prevStrong = g_biasStrong, prevWeak = g_biasWeak;
   string extra = "";
   g_biasStrong = false;
   g_biasWeak = false;
   if(g_biasD1 == 0 && g_biasH4 == 0)
      g_bias = 0;                                         // 6. ни сигналов, ни структуры -> входов нет
   else if(g_biasD1 == 0)
   {
      g_bias = g_biasH4;                                  // D1 молчит: только второй голос -> слабый
      g_biasWeak = true;
      extra = ", D1 без направления";
   }
   else if(g_biasH4 == g_biasD1)
   {
      g_bias = g_biasD1;                                  // 3. совпали -> сильный
      g_biasStrong = true;
   }
   else if(g_biasH4 == -g_biasD1 && H4NegationInOB(-g_biasD1))
   {
      g_bias = -g_biasD1;                                 // 4. Negation H4 в OB H4 против D1: Bias = H4 до закрытия D1
      extra = ", Negation H4 в OB H4 против D1";
   }
   else if(g_biasH4 == -g_biasD1)
   {
      g_bias = g_biasD1;                                  // 5. конфликт без Negation -> D1 «слабый»
      g_biasWeak = true;
   }
   else
      g_bias = g_biasD1;                                  // H4 без направления: голос D1
   g_biasText = DirStr(g_bias) + (g_bias == 0 ? "" : (g_biasStrong ? " сильный" : (g_biasWeak ? " слабый" : ""))) +
                " (D1 " + DirStr(g_biasD1) + " " + wD1 + ", H4 " + DirStr(g_biasH4) + " " + wH4 + extra + ")";
   if(prev != g_bias || prevStrong != g_biasStrong || prevWeak != g_biasWeak) LogMsg("Bias: " + g_biasText);
}

//==================================================================
// МОДУЛЬ 3. Liquidity: HTF re-test levels (ТЗ р.7): пара H4/D1 «Doji + большая свеча с тенью»
//==================================================================
void ResetRetest(int slot)
{
   g_rt[slot].valid = false;
   g_rt[slot].dir = 0;
   g_rt[slot].tf = PERIOD_D1;
   g_rt[slot].t = 0;
   for(int k = 0; k < 4; k++) g_rt[slot].lv[k] = 0;
}

void FindRetest(int slot, const MqlRates &r[], ENUM_TIMEFRAMES tf, int lookback)
{
   ResetRetest(slot);
   int n = ArraySize(r);
   int per = PeriodSeconds(tf);
   for(int i = 1; i <= lookback && i + 2 + InpATRPeriod < n; i++)
   {
      MqlRates big = r[i];
      MqlRates dj = r[i + 1];
      if(!IsTrueDoji(r, i + 1)) continue;
      double rg = CRange(big);
      double atr = ATRAt(r, i + 1, InpATRPeriod);
      if(atr <= 0 || rg < InpHTFBigCandleATR * atr) continue;
      int sd = 0;
      if(big.close < big.open && Pct(CUpWick(big), rg) >= InpHTFWickMinPct) sd = -1;
      else if(big.close > big.open && Pct(CDnWick(big), rg) >= InpHTFWickMinPct) sd = 1;
      if(sd == 0) continue;
      double l1, l3, l4;
      double l2 = (dj.open + dj.close) / 2.0;              // 50% тела Doji
      if(sd < 0)
      {
         // медвежий: цена идёт снизу вверх
         l1 = dj.low; l3 = dj.high; l4 = big.high - CUpWick(big) * 0.5;
         if(!(l4 > l3)) continue;
      }
      else
      {
         // бычий: зеркально (ТЗ р.7 и р.14), цена идёт сверху вниз
         l1 = dj.high; l3 = dj.low; l4 = big.low + CDnWick(big) * 0.5;
         if(!(l4 < l3)) continue;
      }
      datetime after = (datetime)((long)big.time + per);
      if(H1CloseBeyondSince(after, l4, sd)) continue;      // Level #4 уже пробит: сценарий отменён
      g_rt[slot].valid = true;
      g_rt[slot].dir = sd;
      g_rt[slot].tf = tf;
      g_rt[slot].t = dj.time;
      g_rt[slot].lv[0] = l1;
      g_rt[slot].lv[1] = l2;
      g_rt[slot].lv[2] = l3;
      g_rt[slot].lv[3] = l4;
      return;
   }
}

void BreakZonesInRetest(int slot)
{
   double a = MathMin(g_rt[slot].lv[0], g_rt[slot].lv[3]) - PT(InpEqualLevelTol);
   double b = MathMax(g_rt[slot].lv[0], g_rt[slot].lv[3]) + PT(InpEqualLevelTol);
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
   {
      if(g_zones[i].dir != g_rt[slot].dir || g_zones[i].status == ZS_BROKEN) continue;
      double mid = (g_zones[i].lo + g_zones[i].hi) / 2.0;
      if(mid < a || mid > b) continue;
      g_zones[i].status = ZS_BROKEN;
      AddToList(g_brokenKeys, g_zones[i].key, 1000);
      LogMsg("Зона BROKEN (пробит Level #4): " + DirStr(g_zones[i].dir) + " " + TfStr(g_zones[i].tf) +
             " " + FP(g_zones[i].lo) + "-" + FP(g_zones[i].hi));
   }
}

void RebuildRetest()
{
   int nh = ArraySize(g_h1);
   for(int k = 0; k < 2; k++)
   {
      if(!g_rt[k].valid || nh < 2) continue;
      double l4 = g_rt[k].lv[3];
      bool cancel = g_rt[k].dir < 0 ? g_h1[1].close > l4 : g_h1[1].close < l4;
      if(!cancel) continue;
      LogMsg("HTF re-test " + TfStr(g_rt[k].tf) + ": закрытие H1 за Level #4 " + FP(l4) + " - " +
             (g_rt[k].dir < 0 ? "медвежий" : "бычий") + " сценарий отменён");
      BreakZonesInRetest(k);
      g_rt[k].valid = false;
   }
   FindRetest(0, g_d1, PERIOD_D1, InpRetestLookbackD1);
   FindRetest(1, g_h4, PERIOD_H4, InpRetestLookbackH4);
}

// Level #4 для зоны, если она внутри сценария того же направления; 0 если нет
double RetestL4ForZone(const Zone &z)
{
   double mid = (z.lo + z.hi) / 2.0;
   for(int k = 0; k < 2; k++)
   {
      if(!g_rt[k].valid || g_rt[k].dir != z.dir) continue;
      double a = MathMin(g_rt[k].lv[0], g_rt[k].lv[3]) - PT(InpEqualLevelTol);
      double b = MathMax(g_rt[k].lv[0], g_rt[k].lv[3]) + PT(InpEqualLevelTol);
      if(mid >= a && mid <= b) return g_rt[k].lv[3];
   }
   return 0;
}

//==================================================================
// МОДУЛЬ 3. Liquidity: карта major/minor, LAL (ТЗ р.7, р.10): major - цель тейка, minor - не цель
//==================================================================
void AddLiq(double price, int type, bool major, string src, datetime t)
{
   if(price <= 0) return;
   int n = ArraySize(g_liq);
   if(n >= 3000) return;
   ArrayResize(g_liq, n + 1, 512);
   g_liq[n].price = price;
   g_liq[n].type = type;
   g_liq[n].major = major;
   g_liq[n].src = src;
   g_liq[n].t = t;
}

// Свинг-хаи/лои: H1 и старше - major, M5/M15 - minor
void LiqSwings(const MqlRates &r[], ENUM_TIMEFRAMES tf, bool major)
{
   int n = ArraySize(r), w = InpFractalBars, per = PeriodSeconds(tf);
   int maxI = IMin(n - w - 1, InpLiqLookback);
   for(int i = 1 + w; i <= maxI; i++)
   {
      for(int side = -1; side <= 1; side += 2)
      {
         if(!IsSwing(r, i, w, side)) continue;
         double lv = side > 0 ? r[i].high : r[i].low;
         if(LevelTaken((datetime)((long)r[i].time + per), lv, side)) continue;
         AddLiq(lv, side, major, "свинг " + TfStr(tf), r[i].time);
      }
   }
}

// Двойная вершина/дно: равные хаи/лои (разница <= InpEqualLevelTol) - major
void LiqEqual(const MqlRates &r[], ENUM_TIMEFRAMES tf)
{
   int n = ArraySize(r), w = InpFractalBars, per = PeriodSeconds(tf);
   int maxI = IMin(n - w - 1, InpLiqLookback);
   for(int side = -1; side <= 1; side += 2)
   {
      int sw[];
      ArrayResize(sw, 0, 64);
      for(int i = 1 + w; i <= maxI; i++)
      {
         if(!IsSwing(r, i, w, side)) continue;
         int k = ArraySize(sw);
         ArrayResize(sw, k + 1, 64);
         sw[k] = i;
      }
      int ns = ArraySize(sw);
      for(int a = 0; a < ns; a++)
      {
         for(int b = a + 1; b < ns; b++)
         {
            double pa = side > 0 ? r[sw[a]].high : r[sw[a]].low;
            double pb = side > 0 ? r[sw[b]].high : r[sw[b]].low;
            if(MathAbs(pa - pb) > PT(InpEqualLevelTol) + EPS) continue;
            double lv = side > 0 ? MathMax(pa, pb) : MathMin(pa, pb);
            if(LevelTaken((datetime)((long)r[sw[b]].time + per), lv, side)) continue;
            AddLiq(lv, side, true, (side > 0 ? "равные хаи " : "равные лои ") + TfStr(tf), r[sw[a]].time);
         }
      }
   }
}

// Doji: обычный Doji - major (его High и Low), Doji-AFU (уже снял ликвидность) - minor
void LiqDoji(const MqlRates &r[], ENUM_TIMEFRAMES tf)
{
   int n = ArraySize(r), per = PeriodSeconds(tf);
   int maxI = IMin(n - 2, InpLiqLookback);
   for(int i = 1; i <= maxI; i++)
   {
      if(!IsDoji(r[i])) continue;
      bool afu = !IsTrueDoji(r, i);                     // сняла ориентир -> AFU, ликвидность уже забрана
      datetime after = (datetime)((long)r[i].time + per);
      string src = (afu ? "Doji-AFU " : "Doji ") + TfStr(tf);
      if(!LevelTaken(after, r[i].high, 1))  AddLiq(r[i].high, 1, !afu, src, r[i].time);
      if(!LevelTaken(after, r[i].low, -1))  AddLiq(r[i].low, -1, !afu, src, r[i].time);
   }
}

// Незакрытый FVG M5 и старше - major. Уровень = ближняя граница незакрытого остатка
void LiqFVG(const MqlRates &r[], ENUM_TIMEFRAMES tf)
{
   int n = ArraySize(r), per = PeriodSeconds(tf);
   int maxI = IMin(n - 3, InpLiqLookback);
   for(int i = 1; i <= maxI; i++)
   {
      datetime after = (datetime)((long)r[i].time + per);
      // бычий FVG: Low(свечи 3) - High(свечи 1). Ниже цены -> цель SELL
      if(r[i].low - r[i + 2].high >= PT(InpFVGMin) - EPS)
      {
         double mn = ExtremeSince(after, -1);
         if(mn > r[i + 2].high) AddLiq(MathMin(r[i].low, mn), -1, true, "FVG " + TfStr(tf), r[i].time);
      }
      // медвежий FVG: Low(свечи 1) - High(свечи 3). Выше цены -> цель BUY
      if(r[i + 2].low - r[i].high >= PT(InpFVGMin) - EPS)
      {
         double mx = ExtremeSince(after, 1);
         if(mx < r[i + 2].low) AddLiq(MathMax(r[i].high, mx), 1, true, "FVG " + TfStr(tf), r[i].time);
      }
   }
}

// Big Wick: 50% тени свечи H1 и старше - major
void LiqBigWick(const MqlRates &r[], ENUM_TIMEFRAMES tf)
{
   int n = ArraySize(r), per = PeriodSeconds(tf);
   int maxI = IMin(n - 2, InpLiqLookback);
   for(int i = 1; i <= maxI; i++)
   {
      double rg = CRange(r[i]);
      if(rg <= 0) continue;
      datetime after = (datetime)((long)r[i].time + per);
      double up = CUpWick(r[i]), dn = CDnWick(r[i]);
      if(Pct(up, rg) >= InpBigWickPct)
      {
         double lv = r[i].high - up * InpBigWickLevelPct / 100.0;
         if(!LevelTaken(after, lv, 1)) AddLiq(lv, 1, true, "Big Wick " + TfStr(tf), r[i].time);
      }
      if(Pct(dn, rg) >= InpBigWickPct)
      {
         double lv = r[i].low + dn * InpBigWickLevelPct / 100.0;
         if(!LevelTaken(after, lv, -1)) AddLiq(lv, -1, true, "Big Wick " + TfStr(tf), r[i].time);
      }
   }
}

// Хай/лой прошлого дня и прошлой недели - major
void LiqDayWeek()
{
   if(ArraySize(g_d1) >= 2)
   {
      if(!LevelTaken(g_d1[0].time, g_d1[1].high, 1))  AddLiq(g_d1[1].high, 1, true, "хай дня", g_d1[1].time);
      if(!LevelTaken(g_d1[0].time, g_d1[1].low, -1))  AddLiq(g_d1[1].low, -1, true, "лой дня", g_d1[1].time);
   }
   if(ArraySize(g_w1) >= 2)
   {
      if(!LevelTaken(g_w1[0].time, g_w1[1].high, 1))  AddLiq(g_w1[1].high, 1, true, "хай недели", g_w1[1].time);
      if(!LevelTaken(g_w1[0].time, g_w1[1].low, -1))  AddLiq(g_w1[1].low, -1, true, "лой недели", g_w1[1].time);
   }
}

// Трендовая линия 3+ касания: в v4.0 только через свинги (ТЗ р.14)
void LiqTrendline(const MqlRates &r[], ENUM_TIMEFRAMES tf)
{
   int n = ArraySize(r), w = InpFractalBars;
   int maxI = IMin(n - w - 1, InpLiqLookback);
   if(n < 2) return;
   for(int side = -1; side <= 1; side += 2)
   {
      int sw[3];
      int c = 0;
      for(int i = 1 + w; i <= maxI && c < 3; i++)
      {
         if(!IsSwing(r, i, w, side)) continue;
         sw[c] = i;
         c++;
      }
      if(c < 3) continue;
      double p0 = side > 0 ? r[sw[0]].high : r[sw[0]].low;
      double p1 = side > 0 ? r[sw[1]].high : r[sw[1]].low;
      double p2 = side > 0 ? r[sw[2]].high : r[sw[2]].low;
      double t0 = (double)r[sw[0]].time, t1 = (double)r[sw[1]].time, t2 = (double)r[sw[2]].time;
      if(side < 0 && !(p2 < p1 && p1 < p0)) continue;      // лои растут: линия поддержки
      if(side > 0 && !(p2 > p1 && p1 > p0)) continue;      // хаи падают: линия сопротивления
      if(t0 - t2 <= 0) continue;
      double slope = (p0 - p2) / (t0 - t2);
      if(MathAbs(p1 - (p2 + slope * (t1 - t2))) > PT(InpTrendlineTol)) continue;
      bool broken = false;
      for(int k = sw[0] - 1; k >= 1; k--)
      {
         double lineK = p2 + slope * ((double)r[k].time - t2);
         if(side < 0 ? r[k].close < lineK : r[k].close > lineK) { broken = true; break; }
      }
      if(broken) continue;
      double now = p2 + slope * ((double)r[0].time - t2);
      AddLiq(now, side, true, "трендовая 3 касания " + TfStr(tf), r[sw[0]].time);
   }
}

void BuildLiquidity()
{
   ArrayResize(g_liq, 0, 512);
   if(!DataReady()) return;
   LiqSwings(g_m5, PERIOD_M5, false);
   LiqSwings(g_m15, PERIOD_M15, false);
   LiqSwings(g_h1, PERIOD_H1, true);
   LiqSwings(g_h4, PERIOD_H4, true);
   LiqSwings(g_d1, PERIOD_D1, true);
   LiqEqual(g_m5, PERIOD_M5);
   LiqEqual(g_m15, PERIOD_M15);
   LiqEqual(g_h1, PERIOD_H1);
   LiqEqual(g_h4, PERIOD_H4);
   int sDoji = PeriodSeconds(InpLiqDojiTF), sFvg = PeriodSeconds(InpLiqFVGTF);
   if(PeriodSeconds(PERIOD_M5)  >= sDoji) LiqDoji(g_m5, PERIOD_M5);
   if(PeriodSeconds(PERIOD_M15) >= sDoji) LiqDoji(g_m15, PERIOD_M15);
   if(PeriodSeconds(PERIOD_H1)  >= sDoji) LiqDoji(g_h1, PERIOD_H1);
   if(PeriodSeconds(PERIOD_H4)  >= sDoji) LiqDoji(g_h4, PERIOD_H4);
   if(PeriodSeconds(PERIOD_D1)  >= sDoji) LiqDoji(g_d1, PERIOD_D1);
   if(PeriodSeconds(PERIOD_M5)  >= sFvg)  LiqFVG(g_m5, PERIOD_M5);
   if(PeriodSeconds(PERIOD_M15) >= sFvg)  LiqFVG(g_m15, PERIOD_M15);
   if(PeriodSeconds(PERIOD_H1)  >= sFvg)  LiqFVG(g_h1, PERIOD_H1);
   if(PeriodSeconds(PERIOD_H4)  >= sFvg)  LiqFVG(g_h4, PERIOD_H4);
   LiqBigWick(g_h1, PERIOD_H1);
   LiqBigWick(g_h4, PERIOD_H4);
   LiqBigWick(g_d1, PERIOD_D1);
   LiqDayWeek();
   LiqTrendline(g_h1, PERIOD_H1);
}

// LAL: ближайшая major-ликвидность по направлению сделки дальше цены входа
bool FindLAL(int d, double entry, double &lvl, string &src)
{
   bool ok = false;
   double bestDist = 0;
   int n = ArraySize(g_liq);
   for(int i = 0; i < n; i++)
   {
      if(!g_liq[i].major || g_liq[i].type != d) continue;
      double dist = d * (g_liq[i].price - entry);
      if(dist <= 0) continue;
      if(!ok || dist < bestDist)
      {
         ok = true;
         bestDist = dist;
         lvl = g_liq[i].price;
         src = g_liq[i].src;
      }
   }
   return ok;
}

//==================================================================
// МОДУЛЬ 5. Zones: Order Block, скоринг, статусы (ТЗ р.6)
//==================================================================
void ZoneReset(Zone &z)
{
   z.key = "";        z.dir = 0;          z.tf = PERIOD_H1;   z.obTime = 0;    z.tStart = 0;
   z.lo = 0;          z.hi = 0;           z.obLo = 0;         z.obHi = 0;      z.refined = false;
   z.fuType = FU_NONE; z.fuTime = 0;      z.fuTf = PERIOD_H1; z.fuExt = 0;     z.fuEdge = 0;   z.fuFar = 0;
   z.hcsCount = 0;    z.negation = false; z.liqSwept = false; z.retest = false;
   z.baseScore = 0;   z.scoreText = "";
   z.status = ZS_NEW; z.touches = 0;      z.inside = false;   z.traded = false; z.lastNoEntry = 0;
   z.cyc = 0;         z.cycPrev = 0;      z.cycP2 = 0;        z.cycP2Time = 0; z.cycBars = 0;  z.cycBelow = 0;
}

void CopyZoneState(const Zone &src, Zone &dst)
{
   dst.status = src.status;
   dst.touches = src.touches;
   dst.inside = src.inside;
   dst.traded = src.traded;
   dst.lastNoEntry = src.lastNoEntry;
   dst.cyc = src.cyc;
   dst.cycPrev = src.cycPrev;
   dst.cycP2 = src.cycP2;
   dst.cycP2Time = src.cycP2Time;
   dst.cycBars = src.cycBars;
   dst.cycBelow = src.cycBelow;
}

string ZoneShort(const Zone &z)
{
   return DirStr(z.dir) + " " + TfStr(z.tf) + " " + FP(z.lo) + "-" + FP(z.hi);
}

// Экстремум манипуляции внутри OB целиком (с тенями), с допуском прокола
bool InOB(const Zone &z, double ext)
{
   return z.dir > 0 ? (ext >= z.obLo - PT(InpPierceMax) && ext <= z.obHi)
                    : (ext <= z.obHi + PT(InpPierceMax) && ext >= z.obLo);
}

// Экстремум свечи в зоне: зашёл в зону, но не дальше прокола InpPierceMax за дальнюю границу
bool InZone(const Zone &z, double ext)
{
   return z.dir > 0 ? (ext <= z.hi && ext >= z.lo - PT(InpPierceMax))
                    : (ext >= z.lo && ext <= z.hi + PT(InpPierceMax));
}

// Импульс: 3+ свечи одного цвета или движение >= N x ATR этого ТФ. s - первая свеча импульса
bool IsImpulse(const MqlRates &r[], int s, int d)
{
   if(s < 1 || !CIsDir(r[s], d)) return false;
   int cnt = 0;
   for(int k = s; k >= 1 && CIsDir(r[k], d); k--) cnt++;
   if(cnt >= InpImpulseBars) return true;
   double atr = ATRAt(r, s + 1, InpATRPeriod);
   if(atr <= 0) return false;
   int last = IMax(1, s - 2 * InpImpulseBars + 1);
   for(int e = s; e >= last; e--)
      if(d * (r[e].close - r[s].open) >= InpImpulseATR * atr) return true;
   return false;
}

// Зона целиком внутри FVG соседних свечей: разворот из имбаланса
bool InsideFVG(const MqlRates &r[], int i, double lo, double hi)
{
   int n = ArraySize(r);
   if(i < 2 || i + 1 >= n) return false;
   if(r[i - 1].low - r[i + 1].high >= PT(InpFVGMin) && lo >= r[i + 1].high && hi <= r[i - 1].low) return true;
   if(r[i + 1].low - r[i - 1].high >= PT(InpFVGMin) && lo >= r[i - 1].high && hi <= r[i + 1].low) return true;
   return false;
}

// Поиск FU после OB на одном ТФ
void ScanFU(Zone &z, const MqlRates &r[], ENUM_TIMEFRAMES tf, datetime tAfter, datetime &first, bool &found)
{
   int n = ArraySize(r);
   int per = PeriodSeconds(tf);
   int d = z.dir;
   for(int k = 1; k + 2 < n; k++)
   {
      if(r[k].time < tAfter) break;
      int t = FU_NONE;
      double ext = CExt(r[k], d);
      int w = k;                                       // свеча, чья тень - манипуляция
      if(InObRangeFU(z, ext)) t = FUType(r, k, d);
      if(t == FU_NONE && r[k + 1].time >= tAfter && ThreeCandleFU(r, k, d) && InObRangeFU(z, CExt(r[k + 1], d)))
      {
         t = FU_AFU3;                                  // 3 Candle FU: сила как AFU №3
         w = k + 1;
      }
      if(t == FU_NONE) continue;
      datetime endT = (datetime)((long)r[k].time + per);
      if(!found || endT < first) first = endT;
      if(!found || t > z.fuType || (t == z.fuType && r[k].time > z.fuTime))
      {
         z.fuType = t;
         z.fuTime = r[k].time;
         z.fuTf = tf;
         z.fuExt = CExt(r[w], d);
         z.fuEdge = CEdgeIn(r[w], d);
         z.fuFar = COpp(r[k], d);
      }
      found = true;
   }
}

// FU после OB: экстремум зашёл в тело OB и не ушёл дальше прокола за OB
bool InObRangeFU(const Zone &z, double ext)
{
   return z.dir > 0 ? (ext <= z.hi && ext >= z.obLo - PT(InpPierceMax))
                    : (ext >= z.lo && ext <= z.obHi + PT(InpPierceMax));
}

// За OB должен быть FU: на ТФ зоны или младшем до M15
bool FindZoneFU(Zone &z, datetime tAfter)
{
   datetime first = 0;
   bool found = false;
   if(z.tf == PERIOD_H4) ScanFU(z, g_h4, PERIOD_H4, tAfter, first, found);
   ScanFU(z, g_h1, PERIOD_H1, tAfter, first, found);
   ScanFU(z, g_m15, PERIOD_M15, tAfter, first, found);
   if(!found) return false;
   z.tStart = first;
   return true;
}

// Зона шире InpZoneMaxWidth: уточняем на M15 до тела свечи FU или HCS
bool RefineZone(Zone &z)
{
   int n = ArraySize(g_m15);
   int d = z.dir;
   int bestRank = -1, bestK = -1, bestType = FU_NONE;
   datetime tAfter = (datetime)((long)z.obTime + PeriodSeconds(z.tf));
   for(int k = 1; k + 2 < n; k++)
   {
      if(g_m15[k].time < tAfter) break;
      double ext = CExt(g_m15[k], d);
      if(d > 0 ? (ext > z.hi || ext < z.lo - PT(InpPierceMax)) : (ext < z.lo || ext > z.hi + PT(InpPierceMax))) continue;
      int t = FUType(g_m15, k, d);
      if(t == FU_NONE) continue;
      int rank = t + (HCSCount(g_m15, k, d, HCSGap(PERIOD_M15)) > 0 ? 10 : 0);   // HCS важнее одиночного FU
      if(rank > bestRank) { bestRank = rank; bestK = k; bestType = t; }
   }
   if(bestK < 0) return false;
   double nlo = CBodyLo(g_m15[bestK]), nhi = CBodyHi(g_m15[bestK]);
   if(nhi - nlo > PT(InpZoneMaxWidth)) return false;
   z.lo = nlo;
   z.hi = nhi;
   z.refined = true;
   z.fuType = bestType;
   z.fuTime = g_m15[bestK].time;
   z.fuTf = PERIOD_M15;
   z.fuExt = CExt(g_m15[bestK], d);
   z.fuEdge = CEdgeIn(g_m15[bestK], d);
   z.fuFar = COpp(g_m15[bestK], d);
   z.tStart = (datetime)((long)g_m15[bestK].time + PeriodSeconds(PERIOD_M15));
   return true;
}

int ZoneHCSOn(const Zone &z, const MqlRates &r[], ENUM_TIMEFRAMES tf, datetime tAfter)
{
   int best = 0, n = ArraySize(r);
   int gap = HCSGap(tf);
   for(int k = 1; k + 2 < n; k++)
   {
      if(r[k].time < tAfter) break;
      if(!InOB(z, CExt(r[k], z.dir))) continue;
      int first;
      double sx;
      int c = HCSSeries(r, k, z.dir, gap, first, sx);
      if(c > 0 && !InOB(z, CExt(r[first], z.dir))) c = 0;   // FU №1 серии тоже внутри OB
      if(c > best) best = c;
   }
   return best;
}

// HCS внутри теней OB (ТФ зоны и M15)
int ZoneHCS(const Zone &z)
{
   datetime tA = (datetime)((long)z.obTime + PeriodSeconds(z.tf));
   int b = 0;
   if(z.tf == PERIOD_H4) b = ZoneHCSOn(z, g_h4, PERIOD_H4, tA);
   else b = ZoneHCSOn(z, g_h1, PERIOD_H1, tA);
   return IMax(b, ZoneHCSOn(z, g_m15, PERIOD_M15, tA));
}

bool ZoneNegOn(const Zone &z, const MqlRates &r[], datetime tAfter)
{
   int n = ArraySize(r);
   for(int k = 1; k + 3 < n; k++)
   {
      if(r[k + 1].time < tAfter) break;
      double ext = z.dir > 0 ? MathMin(r[k].low, r[k + 1].low) : MathMax(r[k].high, r[k + 1].high);
      if(!InOB(z, ext)) continue;
      if(NegationType(r, k, z.dir) > 0) return true;
   }
   return false;
}

bool ZoneNegation(const Zone &z)
{
   datetime tA = (datetime)((long)z.obTime + PeriodSeconds(z.tf));
   bool b = false;
   if(z.tf == PERIOD_H4) b = ZoneNegOn(z, g_h4, tA);
   else b = ZoneNegOn(z, g_h1, tA);
   return b || ZoneNegOn(z, g_m15, tA);
}

// FU зоны снял свинг H1/H4, сформированный до него рядом с зоной
bool SweptSwingOn(const Zone &z, const MqlRates &r[])
{
   int n = ArraySize(r), w = InpFractalBars;
   double width = z.hi - z.lo;
   int maxI = IMin(n - w - 1, InpLiqLookback);
   for(int i = 1 + w; i <= maxI; i++)
   {
      if(r[i].time >= z.fuTime) continue;
      if(!IsSwing(r, i, w, -z.dir)) continue;
      double lv = CExt(r[i], z.dir);
      bool nearZ = z.dir > 0 ? (lv <= z.hi + width && lv >= z.fuExt) : (lv >= z.lo - width && lv <= z.fuExt);
      if(nearZ && Swept(z.fuExt, lv, z.dir)) return true;
   }
   return false;
}

bool ZoneOnRetest(const Zone &z)
{
   double tol = PT(InpEqualLevelTol);
   for(int k = 0; k < 2; k++)
   {
      if(!g_rt[k].valid || g_rt[k].dir != z.dir) continue;
      for(int j = 0; j < 4; j++)
         if(g_rt[k].lv[j] >= z.lo - tol && g_rt[k].lv[j] <= z.hi + tol) return true;
   }
   return false;
}

// Постоянная часть скора (ТЗ р.6). Bias и касания добавляются в ZoneScoreTxt
void ScoreZone(Zone &z)
{
   int ob = z.tf == PERIOD_H4 ? InpScoreOBH4 : InpScoreOBH1;
   int s = ob;
   string txt = "OB " + TfStr(z.tf) + " " + SignedInt(ob);
   bool sfu = IsSFU(z.fuType);
   int fu = sfu ? InpScoreSFU : InpScoreFU;
   s += fu;
   txt += ", " + (sfu ? "SFU" : FUName(z.fuType)) + " " + TfStr(z.fuTf) + " " + SignedInt(fu);
   z.hcsCount = ZoneHCS(z);
   if(z.hcsCount >= 2)      { s += InpScoreHCSx2; txt += ", HCS x" + I2S(z.hcsCount) + " " + SignedInt(InpScoreHCSx2); }
   else if(z.hcsCount == 1) { s += InpScoreHCS;   txt += ", HCS " + SignedInt(InpScoreHCS); }
   z.negation = ZoneNegation(z);
   if(z.negation) { s += InpScoreNegation; txt += ", Negation " + SignedInt(InpScoreNegation); }
   z.liqSwept = SweptSwingOn(z, g_h1) || SweptSwingOn(z, g_h4);
   if(z.liqSwept) { s += InpScoreLiqSwept; txt += ", снята крупная ликвидность " + SignedInt(InpScoreLiqSwept); }
   z.retest = ZoneOnRetest(z);
   if(z.retest) { s += InpScoreRetest; txt += ", HTF re-test level " + SignedInt(InpScoreRetest); }
   if(!sfu && z.hcsCount == 0) { s += InpScoreOnlyAFU; txt += ", только AFU " + SignedInt(InpScoreOnlyAFU); }
   if(z.refined) txt += ", уточнена по M15";
   z.baseScore = s;
   z.scoreText = txt;
}

// Полный скор зоны сейчас: постоянная часть + Bias + свежесть
int ZoneScoreTxt(const Zone &z, string &txt)
{
   int s = z.baseScore;
   txt = z.scoreText;
   if(g_bias != 0 && z.dir == g_bias)
   {
      int b = g_biasStrong ? InpScoreBiasStrong : InpScoreBias;
      s += b;
      txt += ", по Bias " + SignedInt(b);
   }
   if(z.touches <= 1) { s += InpScoreFresh;     txt += ", свежая " + SignedInt(InpScoreFresh); }
   else               { s += InpScoreSecondary; txt += ", вторичная " + SignedInt(InpScoreSecondary); }
   return s;
}

int ZoneScore(const Zone &z)
{
   string t;
   return ZoneScoreTxt(z, t);
}

// Статусы зоны по одной свече (ТЗ р.6). BROKEN - отдельно, по закрытию H1
void ZoneBar(Zone &z, const MqlRates &c)
{
   if(z.status == ZS_BROKEN || z.status == ZS_USED) return;
   double w = MathMax(z.hi - z.lo, PT(InpLiqMinPierce));
   double away = z.dir > 0 ? c.high - z.hi : z.lo - c.low;
   bool touch = z.dir > 0 ? c.low <= z.hi : c.high >= z.lo;
   if(z.status == ZS_NEW)
   {
      if(away >= InpZoneActiveMult * w) z.status = ZS_ACTIVE;
      return;
   }
   if(touch)
   {
      if(!z.inside)
      {
         z.inside = true;
         z.touches++;
         if(z.touches >= InpZoneMaxTouches)
         {
            z.status = ZS_USED;
            return;
         }
      }
      double rg = CRange(c);
      if(z.status == ZS_ACTIVE && rg > 0 && Pct(CWick(c, z.dir), rg) >= InpFUWickPct &&
         !Beyond(c.close, z.dir > 0 ? z.lo : z.hi, z.dir))
         z.status = ZS_CONFIRMED;                       // вернулась и отбилась свечой с тенью
   }
   else if(z.inside && away >= InpZoneActiveMult * w)
      z.inside = false;                                 // касание закончилось, цена снова ушла
}

// История зоны с момента tStart: H1 до покрытия M15, затем M15, затем закрытые M5
void ReplayZone(Zone &z)
{
   int n15 = ArraySize(g_m15), nh = ArraySize(g_h1), n5 = ArraySize(g_m5);
   if(n15 < 2) return;
   datetime m15Start = g_m15[n15 - 1].time;
   for(int k = nh - 1; k >= 1; k--)
   {
      if(g_h1[k].time < z.tStart) continue;
      if(g_h1[k].time >= m15Start) break;
      ZoneBar(z, g_h1[k]);
   }
   for(int k = n15 - 1; k >= 1; k--)
   {
      if(g_m15[k].time < z.tStart) continue;
      ZoneBar(z, g_m15[k]);
   }
   for(int k = n5 - 1; k >= 1; k--)
      if(g_m5[k].time >= g_m15[0].time && g_m5[k].time >= z.tStart) ZoneBar(z, g_m5[k]);
}

void FindZonesOnTF(ENUM_TIMEFRAMES tf, const MqlRates &r[], int lookback, Zone &res[])
{
   int n = ArraySize(r);
   int per = PeriodSeconds(tf);
   int maxI = IMin(lookback, n - InpATRPeriod - 3);
   for(int i = 2; i <= maxI; i++)
   {
      MqlRates ob = r[i];
      double rg = CRange(ob);
      if(rg <= 0) continue;
      // odd candle: каждая тень <= InpOddWickPct
      if(Pct(CUpWick(ob), rg) > InpOddWickPct || Pct(CDnWick(ob), rg) > InpOddWickPct) continue;
      for(int d = -1; d <= 1; d += 2)
      {
         if(!CIsDir(ob, -d)) continue;                  // Sell to Buy для BUY, Buy to Sell для SELL
         if(!IsImpulse(r, i - 1, d)) continue;
         Zone z;
         ZoneReset(z);
         z.dir = d;
         z.tf = tf;
         z.obTime = ob.time;
         z.lo = CBodyLo(ob);                            // границы зоны - только тела
         z.hi = CBodyHi(ob);
         z.obLo = ob.low;
         z.obHi = ob.high;
         z.key = TfStr(tf) + "_" + I2S((long)ob.time) + (d > 0 ? "_B" : "_S");
         if(InList(g_brokenKeys, z.key)) continue;
         if(InsideFVG(r, i, z.lo, z.hi)) continue;     // разворот не из имбаланса
         if(!FindZoneFU(z, (datetime)((long)ob.time + per))) continue;   // нет FU -> зоны нет
         if(z.hi - z.lo > PT(InpZoneMaxWidth) && !RefineZone(z)) continue;
         if(H1CloseBeyondSince(z.tStart, d > 0 ? z.lo : z.hi, d)) continue;   // уже сломана
         ScoreZone(z);
         int k = ArraySize(res);
         ArrayResize(res, k + 1, 64);
         res[k] = z;
      }
   }
}

int FindZoneByKey(string key)
{
   int n = ArraySize(g_zones);
   for(int i = 0; i < n; i++)
      if(g_zones[i].key == key) return i;
   return -1;
}

// Расстояние от цены до зоны (0 если цена внутри) и сторона: +1 зона выше цены, -1 ниже
double ZoneDist(const Zone &z, double px, int &side)
{
   double mid = (z.lo + z.hi) / 2.0;
   side = mid >= px ? 1 : -1;
   if(px >= z.lo && px <= z.hi) return 0;
   return side > 0 ? z.lo - px : px - z.hi;
}

void RebuildZones()
{
   if(!DataReady()) return;
   Zone cand[];
   ArrayResize(cand, 0, 64);
   FindZonesOnTF(PERIOD_H4, g_h4, InpZoneLookbackH4, cand);
   FindZonesOnTF(PERIOD_H1, g_h1, InpZoneLookbackH1, cand);
   int nc = ArraySize(cand);
   bool drop[];
   ArrayResize(drop, nc);
   for(int i = 0; i < nc; i++)
   {
      drop[i] = false;
      int old = FindZoneByKey(cand[i].key);
      if(old >= 0) CopyZoneState(g_zones[old], cand[i]);
      else
      {
         ReplayZone(cand[i]);
         if(InList(g_usedKeys, cand[i].key)) { cand[i].traded = true; cand[i].status = ZS_USED; }
      }
      if(cand[i].status == ZS_USED || cand[i].status == ZS_BROKEN) drop[i] = true;
   }
   // перекрытие зон одного направления: остаётся сильнейшая (при равенстве - старший ТФ, затем новее)
   for(int i = 0; i < nc; i++)
   {
      if(drop[i]) continue;
      for(int j = i + 1; j < nc; j++)
      {
         if(drop[j] || cand[i].dir != cand[j].dir) continue;
         if(cand[i].lo > cand[j].hi || cand[j].lo > cand[i].hi) continue;
         bool keepI = cand[i].baseScore > cand[j].baseScore ||
                      (cand[i].baseScore == cand[j].baseScore &&
                       (PeriodSeconds(cand[i].tf) > PeriodSeconds(cand[j].tf) ||
                        (cand[i].tf == cand[j].tf && cand[i].obTime >= cand[j].obTime)));
         if(keepI) drop[j] = true;
         else { drop[i] = true; break; }
      }
   }
   // по InpZonesPerSide ближайших зон сверху и снизу в пределах InpZoneMaxDist
   double px = g_m5[1].close;
   int pick[];
   ArrayResize(pick, 0, 16);
   for(int side = -1; side <= 1; side += 2)
   {
      for(int take = 0; take < InpZonesPerSide; take++)
      {
         int best = -1;
         double bestD = 0;
         for(int i = 0; i < nc; i++)
         {
            if(drop[i]) continue;
            int sd;
            double dist = ZoneDist(cand[i], px, sd);
            if(sd != side || dist > PT(InpZoneMaxDist)) continue;
            if(best < 0 || dist < bestD) { best = i; bestD = dist; }
         }
         if(best < 0) break;
         drop[best] = true;
         int k = ArraySize(pick);
         ArrayResize(pick, k + 1, 16);
         pick[k] = best;
      }
   }
   int np = ArraySize(pick);
   ArrayResize(g_zones, np);
   for(int k = 0; k < np; k++)
   {
      g_zones[k] = cand[pick[k]];
      if(!InList(g_loggedKeys, g_zones[k].key))
      {
         AddToList(g_loggedKeys, g_zones[k].key, 2000);
         string st;
         int sc = ZoneScoreTxt(g_zones[k], st);
         LogMsg("Новая зона " + ZoneShort(g_zones[k]) + " " + StatusStr(g_zones[k].status) + ", касаний " +
                I2S(g_zones[k].touches) + ", скор " + I2S(sc) + " = " + st);
      }
   }
}

// BROKEN: закрытие H1 за дальней границей зоны
void CheckZoneBreaks()
{
   if(ArraySize(g_h1) < 2) return;
   double c = g_h1[1].close;
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
   {
      if(g_zones[i].status == ZS_BROKEN) continue;
      bool br = g_zones[i].dir > 0 ? c < g_zones[i].lo : c > g_zones[i].hi;
      if(!br) continue;
      g_zones[i].status = ZS_BROKEN;
      AddToList(g_brokenKeys, g_zones[i].key, 1000);
      LogMsg("Зона BROKEN (закрытие H1 " + FP(c) + " за границей): " + ZoneShort(g_zones[i]));
   }
}

// Обновление статусов зон по последней закрытой M5
void UpdateZonesLive()
{
   if(ArraySize(g_m5) < 2) return;
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
   {
      ENUM_ZSTATUS before = g_zones[i].status;
      ZoneBar(g_zones[i], g_m5[1]);
      if(before != g_zones[i].status)
         LogMsg("Зона " + ZoneShort(g_zones[i]) + ": " + StatusStr(before) + " -> " + StatusStr(g_zones[i].status) +
                ", касаний " + I2S(g_zones[i].touches));
   }
}

//==================================================================
// МОДУЛЬ 4. Manipulation: триггеры входа H/N/M/R/D (ТЗ р.8)
//==================================================================
void SignalReset(Signal &s)
{
   s.ok = false;       s.trig = "";       s.text = "";      s.dir = 0;
   s.strength = 0;     s.prio = 0;        s.hcs = 0;        s.negH4 = false;
   s.zi = -1;          s.tf = PERIOD_M5;  s.barTime = 0;    s.trigClose = 0;
   s.stopBase = 0;     s.stopExtra = 0;   s.candleDoji = false; s.bigFVG = false;
}

// Крупный FVG, оставленный движением до свечи-триггера: свечи [3],[2],[1]
bool TriggerBigFVG(const MqlRates &r[], int d)
{
   if(ArraySize(r) < 4) return false;
   double gap = d > 0 ? r[1].low - r[3].high : r[3].low - r[1].high;
   return gap >= PT(InpFVGBig) - EPS;
}

void SetSignal(Signal &s, int zi, string trig, string text, int strength, int prio, const MqlRates &r[],
               ENUM_TIMEFRAMES tf, double stopBase, double stopExtra)
{
   s.ok = true;
   s.trig = trig;
   s.text = text + " " + TfStr(tf);
   s.dir = g_zones[zi].dir;
   s.strength = strength;
   s.prio = prio;
   s.zi = zi;
   s.tf = tf;
   s.barTime = r[1].time;
   s.trigClose = r[1].close;
   s.stopBase = stopBase;
   s.stopExtra = stopExtra;
   s.candleDoji = IsTrueDoji(r, 1);
   s.bigFVG = TriggerBigFVG(r, s.dir);
}

// Триггеры H, N (M15 и M5), R, D (M5) для зоны zi
bool CheckTriggersTF(int zi, const MqlRates &r[], ENUM_TIMEFRAMES tf, Signal &s)
{
   if(ArraySize(r) < 60) return false;
   int d = g_zones[zi].dir;
   double ext1 = CExt(r[1], d);
   // H: внутри OB H1/H4 цена вернулась в FU-зону прошлого FU и сделала новый FU (ТЗ р.8, HCS пошагово)
   if(InpUseTrigH && InZone(g_zones[zi], ext1))
   {
      int first;
      double sExt;
      int cnt = HCSSeries(r, 1, d, HCSGap(tf), first, sExt);
      if(cnt > 0 && InOB(g_zones[zi], CExt(r[first], d)))
      {
         int prio = 50 + cnt;
         if(!s.ok || prio > s.prio)
         {
            // вход на закрытии последнего FU серии, стоп за самым дальним экстремумом всей серии
            SetSignal(s, zi, "H", cnt >= 2 ? "HCS x" + I2S(cnt) : "HCS", cnt >= 2 ? STR_HCSX : STR_HCS, prio, r, tf, sExt, CExt(r[first], d));
            s.hcs = cnt;
         }
      }
   }
   // N: Negation в зоне (x3 - сила как HCS x2)
   if(InpUseTrigN)
   {
      int nt = NegationType(r, 1, d);
      double ext12 = d > 0 ? MathMin(r[1].low, r[2].low) : MathMax(r[1].high, r[2].high);
      if(nt > 0 && InZone(g_zones[zi], ext12))
      {
         bool x3 = NegationX3(r, 1, d);
         int prio = x3 ? 52 : 40;
         if(!s.ok || prio > s.prio)
         {
            double base = x3 ? (d > 0 ? MathMin(ext12, r[3].low) : MathMax(ext12, r[3].high)) : ext12;
            SetSignal(s, zi, "N", x3 ? "Negation x3" : (nt == 2 ? "Negation сильный" : "Negation"),
                      x3 ? STR_HCSX : STR_NEG, prio, r, tf, base, 0);
            s.negH4 = true;
         }
      }
   }
   if(tf != PERIOD_M5) return s.ok;
   // R: цена вернулась в тень FU старшего ТФ и отбилась SFU или AFU №3 на M5
   if(InpUseTrigR && (!s.ok || 20 > s.prio))
   {
      int t = FUType(r, 1, d);
      bool three = ThreeCandleFU(r, 1, d);
      bool good = IsSFU(t) || t == FU_AFU3 || three;
      double ext = three && t == FU_NONE ? (d > 0 ? MathMin(r[1].low, r[2].low) : MathMax(r[1].high, r[2].high)) : ext1;
      double fe = g_zones[zi].fuExt, fd = g_zones[zi].fuEdge;
      bool inWick = d > 0 ? (ext <= fd && ext >= fe - PT(InpPierceMax)) : (ext >= fd && ext <= fe + PT(InpPierceMax));
      if(good && inWick && g_zones[zi].fuTf != PERIOD_M5)
         SetSignal(s, zi, "R", "FU re-test (" + (t != FU_NONE ? FUName(t) : "3 Candle FU") + " в тени FU " + TfStr(g_zones[zi].fuTf) + ")",
                   STR_RETEST, 20, r, tf, ext, fe);
   }
   // D: BIW (тело [2] внутри тени [3]), сразу за ним Doji [1], всё внутри зоны
   if(InpUseTrigD && (!s.ok || 10 > s.prio) && IsTrueDoji(r, 1))
   {
      MqlRates b = r[2], p = r[3];
      bool biw = d > 0 ? (CDnWick(p) > 0 && CBodyLo(b) >= p.low && CBodyHi(b) <= CBodyLo(p))
                       : (CUpWick(p) > 0 && CBodyHi(b) <= p.high && CBodyLo(b) >= CBodyHi(p));
      double zlo = g_zones[zi].lo, zhi = g_zones[zi].hi;
      bool inside = CBodyLo(b) >= zlo && CBodyHi(b) <= zhi && CBodyLo(r[1]) >= zlo && CBodyHi(r[1]) <= zhi;
      if(biw && inside)
      {
         double base = d > 0 ? MathMin(r[1].low, b.low) : MathMax(r[1].high, b.high);
         SetSignal(s, zi, "D", "прямой вход BIW + Doji", STR_SFU, 10, r, tf, base, 0);
      }
   }
   return s.ok;
}

// Manipulation Cycle (ТЗ р.8): точка 1 -> 2 -> 3, вход на закрытии точки 3. Только M5
bool UpdateCycle(int zi, Signal &s)
{
   if(ArraySize(g_m5) < 2 * InpFractalBars + 5) return false;
   int d = g_zones[zi].dir;
   MqlRates c = g_m5[1];
   double w = MathMax(g_zones[zi].hi - g_zones[zi].lo, PT(InpLiqMinPierce));
   if(g_zones[zi].cyc == 0)
   {
      // точка 1: первая реакция в зоне - свинг M5, подтверждённый закрытыми свечами справа
      int i = 1 + InpFractalBars;
      if(IsSwing(g_m5, i, InpFractalBars, -d) && InZone(g_zones[zi], CExt(g_m5[i], d)))
      {
         g_zones[zi].cyc = 1;
         g_zones[zi].cycPrev = CExt(g_m5[i], d);
         g_zones[zi].cycBars = 0;
         MarkText(g_m5[i].time, g_zones[zi].cycPrev, "1", d, clrYellow);
         if(InpLogVerbose) LogMsg("Цикл " + ZoneShort(g_zones[zi]) + ": точка 1, Prev " + FP(g_zones[zi].cycPrev));
      }
      return false;
   }
   if(g_zones[zi].cyc == 1)
   {
      g_zones[zi].cycBars++;
      double away = d > 0 ? c.high - g_zones[zi].hi : g_zones[zi].lo - c.low;
      if(g_zones[zi].cycBars > InpCycleP1MaxBars || away >= InpZoneActiveMult * w)
      {
         g_zones[zi].cyc = 0;
         return false;
      }
      if(!Swept(CExt(c, d), g_zones[zi].cycPrev, d)) return false;
      // точка 2: ушла за Prev. LOW / HIGH (стоп-хант)
      g_zones[zi].cyc = 2;
      g_zones[zi].cycP2 = CExt(c, d);
      g_zones[zi].cycP2Time = c.time;
      g_zones[zi].cycBars = 0;
      g_zones[zi].cycBelow = 0;
      MarkText(c.time, CExt(c, d), "2", d, clrOrange);
   }
   // точка 2 активна
   if(c.time != g_zones[zi].cycP2Time) g_zones[zi].cycBars++;
   if(Beyond(CExt(c, d), g_zones[zi].cycP2, d)) g_zones[zi].cycP2 = CExt(c, d);
   double pierce = MathAbs(g_zones[zi].cycP2 - g_zones[zi].cycPrev);
   double l4 = RetestL4ForZone(g_zones[zi]);
   if(pierce > PT(InpPierceMax) + EPS || (l4 > 0 && Beyond(g_zones[zi].cycP2, l4, d)))
   {
      LogMsg("Цикл " + ZoneShort(g_zones[zi]) + " сброшен: прокол " + F2(ToPts(pierce)) + " п." +
             (l4 > 0 && Beyond(g_zones[zi].cycP2, l4, d) ? ", за Level #4" : "") + " (допуск " + F1(InpPierceMax) + ")");
      g_zones[zi].cyc = 0;
      return false;
   }
   if(Reclaimed(c.close, g_zones[zi].cycPrev, d) && CIsDir(c, d))
   {
      // точка 3: свеча M5 закрылась обратно за Prev. LOW/HIGH телом в сторону сделки
      SetSignal(s, zi, "M", "Manipulation Cycle (Prev " + FP(g_zones[zi].cycPrev) + ", точка 2 " + FP(g_zones[zi].cycP2) + ")",
                STR_LQ, 30, g_m5, PERIOD_M5, g_zones[zi].cycP2, 0);
      MarkText(c.time, c.close, "3", d, clrLime);
      g_zones[zi].cyc = 0;
      return true;
   }
   if(!Reclaimed(c.close, g_zones[zi].cycPrev, d)) g_zones[zi].cycBelow++;
   if(g_zones[zi].cycBelow > InpPierceMaxBars)
   {
      LogMsg("Цикл " + ZoneShort(g_zones[zi]) + " сброшен: прокол дольше " + I2S(InpPierceMaxBars) + " свечей M5");
      g_zones[zi].cyc = 0;
   }
   else if(g_zones[zi].cycBars >= InpCycleTimeoutBars)
   {
      LogMsg("Цикл " + ZoneShort(g_zones[zi]) + " сброшен: нет точки 3 за " + I2S(InpCycleTimeoutBars) + " свечей M5");
      g_zones[zi].cyc = 0;
   }
   return false;
}

// Метки FU/SFU/HCS/NEG на последней закрытой M5 внутри зоны
void MarkPatterns(int zi)
{
   if(!g_draw || !InpDrawSignals || ArraySize(g_m5) < 30) return;
   int d = g_zones[zi].dir;
   double ext = CExt(g_m5[1], d);
   if(!InZone(g_zones[zi], ext)) return;
   string lbl = "";
   int t = FUType(g_m5, 1, d);
   if(HCSCount(g_m5, 1, d, HCSGap(PERIOD_M5)) > 0) lbl = "HCS";
   else if(NegationType(g_m5, 1, d) > 0) lbl = "NEG";
   else if(IsSFU(t)) lbl = "SFU";
   else if(t >= FU_PLAIN) lbl = "FU";
   else if(t == FU_ATTEMPT) lbl = "AFU";
   if(lbl != "") MarkText(g_m5[1].time, ext, lbl, d, d > 0 ? clrDeepSkyBlue : clrHotPink);
}

void EvaluateSignals(bool newM15)
{
   if(!DataReady()) return;
   Signal best;
   SignalReset(best);
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
   {
      if(g_zones[i].status != ZS_ACTIVE && g_zones[i].status != ZS_CONFIRMED)
      {
         g_zones[i].cyc = 0;
         continue;
      }
      Signal s;
      SignalReset(s);
      if(InpUseTrigM) UpdateCycle(i, s);
      Signal t;
      SignalReset(t);
      if(CheckTriggersTF(i, g_m5, PERIOD_M5, t) && t.prio > s.prio) s = t;
      if(newM15)
      {
         SignalReset(t);
         if(CheckTriggersTF(i, g_m15, PERIOD_M15, t) && t.prio > s.prio) s = t;
      }
      MarkPatterns(i);
      if(!s.ok) continue;
      if(!best.ok || s.prio > best.prio || (s.prio == best.prio && ZoneScore(g_zones[i]) > ZoneScore(g_zones[best.zi])))
         best = s;
   }
   if(!best.ok) return;
   if(HasMyPosition())
   {
      if(InpLogVerbose) LogMsg("Сигнал " + best.trig + " в зоне " + ZoneShort(g_zones[best.zi]) + " - уже есть позиция");
      return;
   }
   ProcessSignal(best);
}

//==================================================================
// МОДУЛЬ 6. Risk: стоп, тейк, лот (ТЗ р.2, р.9)
//==================================================================
void MergeStop(double &farB, double base, double merge, int d, double cand)
{
   if(cand <= 0 || cand >= DBL_MAX || cand <= -DBL_MAX) return;
   if(MathAbs(cand - base) <= merge + EPS && Beyond(cand, farB, d)) farB = cand;
}

void MergeFUExt(const MqlRates &r[], int lookback, double &farB, double base, double merge, int d)
{
   int n = ArraySize(r);
   for(int i = 1; i <= lookback && i + 1 < n; i++)
      if(FUType(r, i, d) >= FU_PLAIN) MergeStop(farB, base, merge, d, CExt(r[i], d));
}

// True Stop: база = экстремум манипуляции; сдвиг к дальней манипуляции старшего ТФ в ±1.5 п.
bool CalcStop(const Signal &s, const Zone &z, double entry, double spread, double &sl, string &why)
{
   int d = s.dir;
   double base = s.stopBase;
   if(d > 0 ? entry <= base : entry >= base)
   {
      why = "цена уже за экстремумом манипуляции " + FP(base);
      return false;
   }
   double farB = base;
   double merge = PT(InpTrueStopMerge);
   MergeStop(farB, base, merge, d, z.fuExt);
   if(s.stopExtra > 0) MergeStop(farB, base, merge, d, s.stopExtra);
   if(ArraySize(g_d1) >= 2)
   {
      MergeStop(farB, base, merge, d, ExtremeSince(g_d1[0].time, -d));   // лой/хай текущего дня
      MergeStop(farB, base, merge, d, CExt(g_d1[1], d));                  // лой/хай прошлого дня
   }
   MergeFUExt(g_h1, 48, farB, base, merge, d);
   MergeFUExt(g_h4, 30, farB, base, merge, d);
   double buf = MathMax(PT(InpStopBuffer), InpStopBufferSpread * spread);
   sl = d > 0 ? farB - buf : farB + buf;
   double dist = d * (entry - sl);
   if(dist < PT(InpStopMin))
   {
      sl = entry - d * PT(InpStopMin);
      dist = PT(InpStopMin);
   }
   if(dist > PT(InpStopMax) + EPS)
   {
      why = "стоп " + F2(ToPts(dist)) + " > " + F1(InpStopMax);
      return false;
   }
   sl = NormPrice(sl);
   return true;
}

bool CalcTP(const Signal &s, const Zone &z, double entry, double sl, double &tp, double &rr, string &src, string &why)
{
   int d = s.dir;
   double risk = MathAbs(entry - sl);
   if(risk <= 0) { why = "нулевой стоп"; return false; }
   double lal = 0;
   string lsrc = "";
   bool have = FindLAL(d, entry, lal, lsrc);
   double tpLAL;
   if(!have || MathAbs(lal - entry) > PT(InpLALMaxDist))
   {
      tpLAL = entry + d * InpFallbackRR * risk;        // запасной тейк по книге, LAL остаётся целью в отчёте
      src = "RR 1:" + F1(InpFallbackRR) + (have ? " (LAL " + FP(lal) + " " + lsrc + " дальше " + F1(InpLALMaxDist) + " п.)" : " (LAL нет в карте)");
   }
   else
   {
      tpLAL = lal - d * PT(InpTPFrontRun);
      src = "LAL " + FP(lal) + " " + lsrc;
   }
   tp = tpLAL;
   // Manipulation Cycle, точка 4: верх свечи FU старшего ТФ или LAL - что ближе и даёт RR >= 1.3
   if(s.trig == "M" && z.fuFar > 0)
   {
      double tpFU = z.fuFar - d * PT(InpTPFrontRun);
      double rrFU = d * (tpFU - entry) / risk;
      double rrL = d * (tpLAL - entry) / risk;
      bool fuOk = rrFU >= InpMinRR - EPS, lOk = rrL >= InpMinRR - EPS;
      bool fuNearer = d * (tpFU - tpLAL) < 0;
      if(fuOk && (fuNearer || !lOk))
      {
         tp = tpFU;
         src = "верх свечи FU " + TfStr(z.fuTf) + " " + FP(z.fuFar);
      }
   }
   // встречная зона со скором 7+ между входом и тейком: тейк переносится перед ней
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
   {
      if(g_zones[i].dir != -d || g_zones[i].status == ZS_BROKEN) continue;
      if(ZoneScore(g_zones[i]) < InpZoneMinScore) continue;
      double nb = d > 0 ? g_zones[i].lo : g_zones[i].hi;
      if(d * (nb - entry) <= 0 || d * (tp - nb) <= 0) continue;
      double ntp = nb - d * PT(InpTPFrontRun);
      if(d * (tp - ntp) > 0)
      {
         tp = ntp;
         src = "перед встречной зоной " + ZoneShort(g_zones[i]);
      }
   }
   tp = NormPrice(tp);
   rr = d * (tp - entry) / risk;
   if(rr < InpMinRR - EPS)
   {
      why = "RR " + F2(rr) + " < " + F2(InpMinRR) + " (тейк: " + src + ")";
      return false;
   }
   return true;
}

// $ за 1 пункт ТЗ на 1 лот (на золоте 1 лот = $100 за пункт)
double ValuePerPointPerLot()
{
   double tv = SymbolInfoDouble(g_sym, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(g_sym, SYMBOL_TRADE_TICK_SIZE);
   if(tv > 0 && ts > 0) return tv / ts * PT(1.0);
   return 100.0;
}

int LotDigits(double step)
{
   int dg = 0;
   double x = step;
   while(dg < 8 && MathAbs(x - MathRound(x)) > 1e-9) { x *= 10.0; dg++; }
   return dg;
}

// Лот от стопа (ТЗ р.2): Lot = Balance x Risk% / (Stop_points x 100), округление к ближайшему шагу 0.01,
// потолок 0.02 на $100, реальный риск не выше InpRiskMaxPct (иначе шаг вниз, а если и 0.01 дороже - пропуск).
// minLot = сразу минимальный лот (прямой вход D, серия стопов)
bool CalcLot(double riskPct, bool minLot, double stopDist, double &lot, double &riskMoney, double &realPct, string &why)
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double step = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MAX);
   if(step <= 0) step = 0.01;
   if(vmin <= 0) vmin = step;
   int dg = LotDigits(step);
   double moneyPerLot = ToPts(stopDist) * ValuePerPointPerLot();
   if(bal <= 0 || moneyPerLot <= 0) { why = "нет баланса или стопа"; return false; }
   if(InpFixedLot > 0)
      lot = NormalizeDouble(MathMax(vmin, MathRound(InpFixedLot / step + 1e-9) * step), dg);
   else if(minLot)
      lot = NormalizeDouble(vmin, dg);
   else
   {
      double raw = bal * riskPct / 100.0 / moneyPerLot;
      lot = NormalizeDouble(MathRound(raw / step + 1e-9) * step, dg);
      // 3. лот выше потолка InpLotPer100 x (Balance / 100) -> режется до потолка
      double cap = NormalizeDouble(MathFloor(InpLotPer100 * bal / 100.0 / step + 1e-9) * step, dg);
      if(lot > cap) lot = cap;
      // 1. реальный риск выше InpRiskMaxPct -> лот ниже на шаг
      while(lot >= vmin - EPS && lot * moneyPerLot > bal * InpRiskMaxPct / 100.0 + 1e-9)
         lot = NormalizeDouble(lot - step, dg);
      // 4. ниже минимального лота -> минимальный (проверка 4% ниже)
      if(lot < vmin - EPS) lot = NormalizeDouble(vmin, dg);
   }
   if(vmax > 0 && lot > vmax) lot = vmax;
   riskMoney = lot * moneyPerLot;
   realPct = riskMoney / bal * 100.0;
   // 2. даже минимальный лот дороже InpRiskMaxPct -> пропуск (стоп слишком большой для счёта)
   if(realPct > InpRiskMaxPct + 1e-9)
   {
      why = "лот " + DoubleToString(lot, dg) + " = риск $" + F2(riskMoney) + " (" + F1(realPct) + "%) > " + F1(InpRiskMaxPct) +
            "% (стоп " + F1(ToPts(stopDist)) + " п. слишком большой для счёта)";
      return false;
   }
   return true;
}

// Этап риска (ТЗ р.2): этап 2 - после InpPhase1Trades сделок и при Profit Factor >= InpPhase2MinPF
double ProfitFactor()
{
   if(g_grossLoss > 0) return g_grossProfit / g_grossLoss;
   return g_grossProfit > 0 ? 99.0 : 0.0;
}

bool Phase2()
{
   return g_closedTrades >= InpPhase1Trades && ProfitFactor() >= InpPhase2MinPF - 1e-9;
}

string PhaseText()
{
   return (Phase2() ? "этап 2" : "этап 1") + " (сделок " + I2S(g_closedTrades) + "/" + I2S(InpPhase1Trades) +
          ", PF " + F2(ProfitFactor()) + ")";
}

// Риск по силе сигнала (ТЗ р.2, р.4, р.7). minLot = открыть минимальным лотом 0.01
double SignalRiskPct(const Signal &s, const Zone &z, bool counter, bool &minLot, string &txt)
{
   double r = InpRiskPct;
   minLot = false;
   txt = PhaseText() + ": " + F1(InpRiskPct) + "%";
   bool strongSig = z.tf == PERIOD_H4 && ((s.trig == "H" && s.hcs >= 2) || s.trig == "N");
   if(s.trig == "D")
   {
      minLot = true;
      txt = "прямой вход BIW + Doji: минимальный лот";
   }
   else if(Phase2() && strongSig && g_biasStrong && !counter)
   {
      r = InpRiskStrongPct;
      txt = PhaseText() + ": сильный сигнал в OB H4 по сильному Bias " + F1(r) + "%";
   }
   else if(g_biasWeak) txt += " (слабый Bias - только базовый)";
   else if(counter)    txt += " (против Bias - только базовый)";
   if(InpLossStreak > 0 && g_lossStreak >= InpLossStreak && !minLot)
   {
      minLot = true;
      txt += ", " + I2S(g_lossStreak) + " стопа подряд -> минимальный лот до тейка";
   }
   if(s.bigFVG && !minLot)
   {
      r -= InpRiskFVGPenaltyPct;
      txt += ", триггер оставил FVG >= " + F1(InpFVGBig) + " п.: -" + F1(InpRiskFVGPenaltyPct) + "% -> " + F1(r) + "%";
   }
   return r;
}

//==================================================================
// МОДУЛЬ 6. Risk: фильтры, дневные и недельные лимиты (ТЗ р.2, р.3)
//==================================================================
datetime FirstBarOfDay(datetime now)
{
   int k = OldestIdxSince(g_m5, DayStartOf(now));
   if(k >= 1) return g_m5[k].time;
   return ArraySize(g_m5) > 0 ? g_m5[0].time : now;
}

string TimeBlockReason(datetime now)
{
   int m = MinOfDay(now), dow = DowOf(now);
   if(dow == 0 || dow == 6) return "выходные";
   if(InRollover(m)) return "ролловер " + InpRolloverFrom + "-" + InpRolloverTo;
   if(dow == 1 && (long)now < (long)FirstBarOfDay(now) + (long)InpMondayDelayMin * 60)
      return "понедельник, первые " + I2S(InpMondayDelayMin) + " мин";
   if(dow == 5 && g_minFriNoEntry >= 0 && m >= g_minFriNoEntry) return "пятница после " + InpFridayNoEntry;
   return "";
}

string NewsBlockReason(datetime now)
{
   if(!InpNewsFilter) return "";
   long win = (long)InpNewsMinutes * 60;
   int n = ArraySize(g_news);
   for(int i = 0; i < n; i++)
   {
      long diff = (long)g_news[i] - (long)now;
      if(diff >= 0 && diff <= win) return "новости USD через " + I2S(diff / 60) + " мин";
      if(diff < 0 && -diff <= win) return "новости USD " + I2S(-diff / 60) + " мин назад";
   }
   int m = MinOfDay(now);
   int nd = ArraySize(g_newsDaily);
   for(int i = 0; i < nd; i++)
   {
      int diff = g_newsDaily[i] - m;
      if(diff < -720) diff += 1440;
      if(diff > 720) diff -= 1440;
      if(diff >= 0 && diff <= InpNewsMinutes) return "новости (ручной список) через " + I2S(diff) + " мин";
      if(diff < 0 && -diff <= InpNewsMinutes) return "новости (ручной список) " + I2S(-diff) + " мин назад";
   }
   return "";
}

string EntryBlockReason(double spread)
{
   if(g_emergency) return "аварийный стоп: equity ниже " + F1(InpEquityStopPct) + "% стартового депо, нужен ручной перезапуск";
   if(g_weekStopped) return "недельная просадка " + F1(InpWeeklyLossPct) + "%, ждём следующую неделю";
   if(g_dayStopped) return g_dayStopReason;
   if(InpMaxTradesPerDay > 0 && g_tradesToday >= InpMaxTradesPerDay)
      return "лимит сделок за день " + I2S(g_tradesToday) + "/" + I2S(InpMaxTradesPerDay);
   if(HasMyPosition()) return "уже есть открытая позиция";
   datetime now = TimeCurrent();
   string t = TimeBlockReason(now);
   if(t != "") return t;
   string nw = NewsBlockReason(now);
   if(nw != "") return nw;
   if(spread > PT(InpMaxSpread) + EPS) return "спред " + F2(ToPts(spread)) + " > " + F2(InpMaxSpread);
   return "";
}

void LoadNews()
{
   ArrayResize(g_news, 0);
   ArrayResize(g_newsDaily, 0);
   g_newsLoaded = ServerNow();
   if(!InpNewsFilter) return;
   bool calOk = false;
   if(!g_isTester)
   {
      MqlCalendarValue vals[];
      datetime from = (datetime)((long)g_newsLoaded - 3600);
      datetime to = (datetime)((long)g_newsLoaded + 2 * 86400);
      ResetLastError();
      bool ok = CalendarValueHistory(vals, from, to, NULL, "USD");
      int err = GetLastError();
      if(ok)
      {
         calOk = true;
         int n = ArraySize(vals);
         for(int i = 0; i < n; i++)
         {
            MqlCalendarEvent ev;
            if(!CalendarEventById(vals[i].event_id, ev)) continue;
            if(ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
            int k = ArraySize(g_news);
            ArrayResize(g_news, k + 1);
            g_news[k] = vals[i].time;
         }
         g_calendarWarned = false;
      }
      else if(!g_calendarWarned)
      {
         g_calendarWarned = true;
         LogMsg("Календарь MT5 недоступен (код " + I2S(err) + "), работаю по ручному списку InpNewsTimes");
      }
   }
   if(calOk) return;
   // ручной список: "ГГГГ.ММ.ДД ЧЧ:ММ" (разово) или "ЧЧ:ММ" (каждый день), время сервера
   string list = InpNewsTimes;
   StringReplace(list, ",", ";");
   string parts[];
   int np = StringSplit(list, ';', parts);
   for(int i = 0; i < np; i++)
   {
      string p = parts[i];
      StringTrimLeft(p);
      StringTrimRight(p);
      if(p == "") continue;
      if(StringLen(p) <= 5)
      {
         int mm = ParseHHMM(p);
         if(mm < 0) continue;
         int k = ArraySize(g_newsDaily);
         ArrayResize(g_newsDaily, k + 1);
         g_newsDaily[k] = mm;
      }
      else
      {
         datetime t = StringToTime(p);
         if(t <= 0) continue;
         int k = ArraySize(g_news);
         ArrayResize(g_news, k + 1);
         g_news[k] = t;
      }
   }
}

// Новый день и неделя (сервер): сброс дневных и недельных счётчиков
void CheckDayWeek()
{
   datetime now = TimeCurrent();
   datetime ds = DayStartOf(now);
   if(ds != g_dayStart)
   {
      g_dayStart = ds;
      g_dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
      g_slToday = 0;
      g_tradesToday = 0;
      if(g_dayStopped)
      {
         g_dayStopped = false;
         string m = "Новый день: дневные лимиты сброшены, торговля снова разрешена";
         LogMsg(m);
         TgSend(m);
      }
   }
   datetime ws = WeekStartOf(now);
   if(ws != g_weekStart)
   {
      g_weekStart = ws;
      g_weekStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
      if(g_weekStopped)
      {
         g_weekStopped = false;
         string m = "Новая неделя: недельный лимит сброшен, торговля снова разрешена";
         LogMsg(m);
         TgSend(m);
      }
   }
}

string NextDayStartText()
{
   datetime next = (datetime)((long)g_dayStart + 86400);
   return "с начала следующего дня (сервер " + TimeToString(next, TIME_DATE | TIME_MINUTES) + ", Бишкек " + BishkekStr(next) + ")";
}

void StopDay(string reason)
{
   if(g_dayStopped) return;
   g_dayStopped = true;
   g_dayStopReason = reason + ", торговля закрыта до завтра";
   string m = "ЛИМИТ ДНЯ: " + reason + ". Анализ и сигналы продолжаются без входа. Снова торгую " + NextDayStartText();
   LogMsg(m);
   TgSend(m);
}

void CheckProtections()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(!g_emergency && eq < InpStartBalance * InpEquityStopPct / 100.0)
   {
      g_emergency = true;
      g_closeReason = "EMERGENCY";
      CloseMyPosition("аварийный стоп");
      string m = "АВАРИЙНЫЙ СТОП: equity " + F2(eq) + " ниже " + F1(InpEquityStopPct) + "% от стартового депо $" +
                 F2(InpStartBalance) + ". Позиция закрыта, торговля выключена до ручного перезапуска робота";
      LogMsg(m);
      TgSend(m);
   }
   if(!g_dayStopped && g_dayStartBal > 0 && g_dayStartBal - eq >= g_dayStartBal * InpDailyLossPct / 100.0)
      StopDay("дневной убыток " + F1(InpDailyLossPct) + "% от баланса на начало дня ($" + F2(g_dayStartBal) + ")");
   if(!g_weekStopped && g_weekStartBal > 0 && g_weekStartBal - eq >= g_weekStartBal * InpWeeklyLossPct / 100.0)
   {
      g_weekStopped = true;
      datetime next = (datetime)((long)g_weekStart + 7 * 86400);
      string m = "ЛИМИТ НЕДЕЛИ: просадка " + F1(InpWeeklyLossPct) + "% от баланса на понедельник ($" + F2(g_weekStartBal) +
                 "). Робот встаёт до следующей недели (сервер " + TimeToString(next, TIME_DATE | TIME_MINUTES) + ")";
      LogMsg(m);
      TgSend(m);
   }
   if(bal > g_peakBal)
   {
      g_peakBal = bal;
      if(!g_isTester) GlobalVariableSet(MC_PREFIX + "PEAK_" + I2S(AccountInfoInteger(ACCOUNT_LOGIN)), g_peakBal);
   }
}

void CheckFridayClose()
{
   datetime now = TimeCurrent();
   if(DowOf(now) != 5 || g_minFriClose < 0 || MinOfDay(now) < g_minFriClose) return;
   if(!HasMyPosition()) return;
   g_closeReason = "FRIDAY";
   CloseMyPosition("пятница " + InpFridayClose + ", не держим золото через выходные");
}

//==================================================================
// МОДУЛЬ 7. Execution: ордера и сопровождение (ТЗ р.8, р.9)
//==================================================================
bool SelectMyPosition(ulong &ticket)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_sym) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      ticket = t;
      return true;
   }
   return false;
}

bool HasMyPosition()
{
   ulong t;
   return SelectMyPosition(t);
}

void CloseMyPosition(string why)
{
   ulong ticket;
   if(!SelectMyPosition(ticket)) return;
   if(g_trade.PositionClose(ticket))
      LogMsg("Позиция закрыта роботом: " + why);
   else
   {
      string m = "Ошибка закрытия позиции (" + why + "): код " + I2S(g_trade.ResultRetcode()) + " " + g_trade.ResultRetcodeDescription();
      LogMsg(m);
      TgSend(m);
   }
}

string SignalInfo(const Signal &s, int score, double entry, double sl, double tp, double rr, string tpSrc,
                  double lot, double riskMoney, double realPct, string riskTxt)
{
   return DirStr(s.dir) + " " + g_sym + " | триггер " + s.trig + ": " + s.text +
          "\nЗона " + ZoneShort(g_zones[s.zi]) + " " + StatusStr(g_zones[s.zi].status) + ", скор " + I2S(score) +
          "\nВход " + FP(entry) + " | SL " + FP(sl) + " (" + F2(ToPts(MathAbs(entry - sl))) + " п.) | TP " + FP(tp) +
          "\nТейк: " + tpSrc + " | RR " + F2(rr) +
          "\nЛот " + DoubleToString(lot, 2) + " | риск $" + F2(riskMoney) + " (" + F1(realPct) + "%), " + riskTxt +
          "\nBias " + g_biasText + "\nБишкек " + BishkekStr(TimeCurrent());
}

void ProcessSignal(Signal &s)
{
   int zi = s.zi;
   int d = s.dir;
   string st;
   int score = ZoneScoreTxt(g_zones[zi], st);
   string head = DirStr(d) + " " + s.trig + " (" + s.text + "), зона " + ZoneShort(g_zones[zi]) + " скор " + I2S(score);
   MarkText(s.barTime, s.trigClose, s.trig, d, clrWhite);
   // направление
   bool counter = false;
   if(g_bias == 0) { LogSkip(head, "Bias NONE: рынок без структуры и сигналов"); return; }
   if(d != g_bias)
   {
      if(!InpAllowCounter) { LogSkip(head, "против Bias " + DirStr(g_bias)); return; }
      if(score < InpCounterMinScore) { LogSkip(head, "против Bias, скор " + I2S(score) + " < " + I2S(InpCounterMinScore)); return; }
      counter = true;
   }
   int minScore = InpZoneMinScore;
   string minWhy = "";
   if(g_biasWeak && !counter && InpWeakBiasMinScore > minScore) { minScore = InpWeakBiasMinScore; minWhy = ", слабый Bias"; }
   if(score < minScore) { LogSkip(head, "скор " + I2S(score) + " < " + I2S(minScore) + minWhy + " (" + st + ")"); return; }
   // свеча входа
   if(s.trig != "D" && s.candleDoji) { LogSkip(head, "свеча триггера - Doji"); return; }
   double atr = ATRAt(g_m5, 1, InpATRPeriod);
   double lastRg = CRange(g_m5[1]);
   if(atr > 0 && lastRg > InpMaxCandleATR * atr)
   {
      LogSkip(head, "анти-FOMO: свеча " + F2(ToPts(lastRg)) + " п. > " + F1(InpMaxCandleATR) + " x ATR " + F2(ToPts(atr)));
      return;
   }
   // цена входа: рынок на открытии следующей свечи
   MqlTick tk;
   if(!SymbolInfoTick(g_sym, tk) || tk.ask <= 0 || tk.bid <= 0) { LogSkip(head, "нет котировки"); return; }
   double entry = d > 0 ? tk.ask : tk.bid;
   double spread = tk.ask - tk.bid;
   double farBound = d > 0 ? g_zones[zi].lo : g_zones[zi].hi;
   double farDist = d * (entry - farBound);
   if(farDist > PT(InpMaxEntryDist) + EPS)
   {
      LogSkip(head, "до дальней границы зоны " + F2(ToPts(farDist)) + " > " + F1(InpMaxEntryDist) + " п., не догоняем цену");
      return;
   }
   string why = "";
   double sl = 0;
   if(!CalcStop(s, g_zones[zi], entry, spread, sl, why)) { LogSkip(head, why); return; }
   double stopDist = MathAbs(entry - sl);
   double tp = 0, rr = 0;
   string tpSrc = "";
   if(!CalcTP(s, g_zones[zi], entry, sl, tp, rr, tpSrc, why)) { LogSkip(head, why); return; }
   double drift = MathAbs(entry - s.trigClose);
   if(drift > InpMaxDriftPct / 100.0 * stopDist + EPS)
   {
      LogSkip(head, "цена ушла от закрытия триггера на " + F2(ToPts(drift)) + " п. > " + F1(InpMaxDriftPct) + "% стопа");
      return;
   }
   string riskTxt;
   bool minLot = false;
   double riskPct = SignalRiskPct(s, g_zones[zi], counter, minLot, riskTxt);
   if(riskPct <= 0 && !minLot) { LogSkip(head, "риск " + F1(riskPct) + "% (" + riskTxt + ")"); return; }
   double lot = 0, riskMoney = 0, realPct = 0;
   if(!CalcLot(riskPct, minLot, stopDist, lot, riskMoney, realPct, why)) { LogSkip(head, why); return; }
   string info = SignalInfo(s, score, entry, sl, tp, rr, tpSrc, lot, riskMoney, realPct, riskTxt);
   string block = EntryBlockReason(spread);
   if(block != "")
   {
      LogSkip(head, block + " - сигнал без входа (вход " + FP(entry) + ", SL " + FP(sl) + ", TP " + FP(tp) + ", RR " + F2(rr) + ")");
      if(InpTgSignalsNoEntry && (long)TimeCurrent() - (long)g_zones[zi].lastNoEntry >= 900)
      {
         g_zones[zi].lastNoEntry = TimeCurrent();
         TgSend("MrCasino " + MC_VERSION + " | СИГНАЛ БЕЗ ВХОДА\n" + info + "\nПричина: " + block);
      }
      return;
   }
   OpenTrade(s, score, st, entry, sl, tp, rr, lot, riskPct, riskMoney, realPct, info);
}

bool OpenTrade(const Signal &s, int score, string scoreTxt, double entry, double sl, double tp, double rr, double lot,
               double riskPct, double riskMoney, double realPct, string info)
{
   int d = s.dir;
   double stopDist = MathAbs(entry - sl);
   string cmt = "MC4|" + s.trig + "|" + I2S(score) + "|" + F2(ToPts(stopDist)) + "|" + F1(riskPct);
   g_trade.SetDeviationInPoints((ulong)MathMax(1.0, MathRound(PT(InpMaxSlippage) / g_point)));
   ResetLastError();
   bool ok = d > 0 ? g_trade.Buy(lot, g_sym, 0.0, sl, tp, cmt) : g_trade.Sell(lot, g_sym, 0.0, sl, tp, cmt);
   uint rc = g_trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
   {
      string m = "Ошибка ордера " + DirStr(d) + " " + DoubleToString(lot, 2) + ": код MT5 " + I2S(rc) + " " +
                 g_trade.ResultRetcodeDescription() + ", ошибка " + I2S(GetLastError());
      LogMsg(m);
      TgSend("MrCasino " + MC_VERSION + " | " + m);
      return false;
   }
   ulong ticket;
   double op = entry;
   long posId = 0;
   if(SelectMyPosition(ticket))
   {
      op = PositionGetDouble(POSITION_PRICE_OPEN);
      posId = PositionGetInteger(POSITION_IDENTIFIER);
   }
   g_ti.active = true;
   g_ti.posId = posId;
   g_ti.dir = d;
   g_ti.trig = s.trig;
   g_ti.score = score;
   g_ti.entry = op;
   g_ti.sl = sl;
   g_ti.tp = tp;
   g_ti.rDist = MathAbs(op - sl);
   g_ti.lot = lot;
   g_ti.riskPct = realPct;
   g_ti.riskMoney = ToPts(g_ti.rDist) * ValuePerPointPerLot() * lot;
   g_ti.trigText = s.text;
   g_ti.scoreText = scoreTxt;
   g_ti.biasText = g_biasText;
   g_ti.trigClose = (datetime)((long)s.barTime + PeriodSeconds(s.tf));
   g_ti.zoneText = ZoneShort(g_zones[s.zi]);
   if(!g_isTester && posId > 0) GlobalVariableSet(MC_PREFIX + "R_" + I2S(posId), g_ti.rDist);
   SaveOpenInfo();
   g_tradesToday++;
   // из одной зоны - одна сделка
   g_zones[s.zi].traded = true;
   g_zones[s.zi].status = ZS_USED;
   AddToList(g_usedKeys, g_zones[s.zi].key, 2000);
   SaveUsedKey(g_zones[s.zi].key);
   string m = "MrCasino " + MC_VERSION + " | СДЕЛКА ОТКРЫТА\n" + info + "\nЦена исполнения " + FP(op);
   LogMsg(StringFormat("СДЕЛКА %s %s: вход %s, SL %s, TP %s, RR %.2f, лот %.2f, риск %.1f%%",
                       DirStr(d), s.trig, FP(op), FP(sl), FP(tp), rr, lot, realPct));
   TgSend(m);
   return true;
}

void ParseComment(string cmt, string &trig, int &score, double &rPts, double &riskPct)
{
   string p[];
   if(StringSplit(cmt, '|', p) < 5 || p[0] != "MC4") return;
   trig = p[1];
   score = (int)StringToInteger(p[2]);
   rPts = StringToDouble(p[3]);
   riskPct = StringToDouble(p[4]);
}

// Восстановление данных сделки после перезапуска
void RecoverTradeInfo(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return;
   g_ti.active = true;
   g_ti.posId = PositionGetInteger(POSITION_IDENTIFIER);
   g_ti.dir = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
   g_ti.entry = PositionGetDouble(POSITION_PRICE_OPEN);
   g_ti.sl = PositionGetDouble(POSITION_SL);
   g_ti.tp = PositionGetDouble(POSITION_TP);
   g_ti.lot = PositionGetDouble(POSITION_VOLUME);
   g_ti.trig = "?";
   g_ti.score = 0;
   g_ti.riskPct = 0;
   g_ti.trigText = "";
   g_ti.scoreText = "";
   g_ti.biasText = "";
   g_ti.trigClose = 0;
   g_ti.zoneText = "";
   double rPts = 0;
   ParseComment(PositionGetString(POSITION_COMMENT), g_ti.trig, g_ti.score, rPts, g_ti.riskPct);
   LoadOpenInfo(g_ti.posId);
   string gv = MC_PREFIX + "R_" + I2S(g_ti.posId);
   if(GlobalVariableCheck(gv)) g_ti.rDist = GlobalVariableGet(gv);
   else if(rPts > 0) g_ti.rDist = PT(rPts);
   else if(g_ti.sl > 0 && g_ti.dir * (g_ti.entry - g_ti.sl) > 0) g_ti.rDist = MathAbs(g_ti.entry - g_ti.sl);
   else g_ti.rDist = PT(InpStopMin);
   g_ti.riskMoney = ToPts(g_ti.rDist) * ValuePerPointPerLot() * g_ti.lot;
}

// Сопровождение (ТЗ р.9): +1R -> безубыток + 0.5; 80% пути -> +0.5R. Стоп только ближе к цене
void ManagePosition()
{
   ulong ticket;
   if(!SelectMyPosition(ticket)) return;
   long posId = PositionGetInteger(POSITION_IDENTIFIER);
   if(!g_ti.active || g_ti.posId != posId) RecoverTradeInfo(ticket);
   if(!PositionSelectByTicket(ticket)) return;
   int d = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
   double op = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl = PositionGetDouble(POSITION_SL);
   double tp = PositionGetDouble(POSITION_TP);
   double r = g_ti.rDist;
   if(r <= 0) return;
   MqlTick tk;
   if(!SymbolInfoTick(g_sym, tk)) return;
   double px = d > 0 ? tk.bid : tk.ask;
   double prof = d * (px - op);
   double newSL = sl;
   string what = "";
   if(prof >= InpBEAtR * r - EPS)
   {
      double be = NormPrice(op + d * PT(InpBEOffset));
      if(sl <= 0 || d * (be - newSL) > EPS) { newSL = be; what = "безубыток +" + F1(InpBEOffset) + " п."; }
   }
   if(tp > 0 && prof >= InpTrailAtPct / 100.0 * MathAbs(tp - op) - EPS)
   {
      double tr = NormPrice(op + d * InpTrailToR * r);
      if(d * (tr - newSL) > EPS) { newSL = tr; what = "подтяжка +" + F1(InpTrailToR) + "R"; }
   }
   if(what == "" || (sl > 0 && d * (newSL - sl) <= EPS)) return;
   double minDist = (double)SymbolInfoInteger(g_sym, SYMBOL_TRADE_STOPS_LEVEL) * g_point;
   if(d * (px - newSL) <= minDist) return;
   if((long)TimeCurrent() - (long)g_lastModifyFail < 10) return;
   if(g_trade.PositionModify(ticket, newSL, tp))
   {
      g_ti.sl = newSL;
      string m = "MrCasino " + MC_VERSION + " | " + what + ": новый стоп " + FP(newSL) + " (" + DirStr(d) + ", вход " + FP(op) + ")";
      LogMsg(m);
      TgSend(m);
   }
   else
   {
      g_lastModifyFail = TimeCurrent();
      LogMsg("Ошибка переноса стопа: код " + I2S(g_trade.ResultRetcode()) + " " + g_trade.ResultRetcodeDescription());
   }
}

// Против позиции на M15 сильный Negation или HCS: в плюсе - закрыть, в минусе - ждать стоп
void CheckReverseExit()
{
   if(!InpExitOnReverse || ArraySize(g_m15) < 60) return;
   ulong ticket;
   if(!SelectMyPosition(ticket)) return;
   int d = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
   string what = "";
   if(NegationType(g_m15, 1, -d) == 2) what = "сильный Negation";
   else if(HCSCount(g_m15, 1, -d, HCSGap(PERIOD_M15)) > 0) what = "HCS";
   if(what == "") return;
   double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   if(profit > 0)
   {
      g_closeReason = "REVERSE";
      CloseMyPosition("разворот на M15: " + what);
   }
   else LogMsg("Против позиции на M15 " + what + ", позиция в минусе - ждём стоп");
}

//==================================================================
// МОДУЛЬ 8. Reporting: история сделок, CSV, Telegram (ТЗ р.12)
//==================================================================
bool IsMyDeal(ulong deal)
{
   return HistoryDealGetString(deal, DEAL_SYMBOL) == g_sym && HistoryDealGetInteger(deal, DEAL_MAGIC) == InpMagic;
}

double DealPL(ulong deal)
{
   return HistoryDealGetDouble(deal, DEAL_PROFIT) + HistoryDealGetDouble(deal, DEAL_SWAP) + HistoryDealGetDouble(deal, DEAL_COMMISSION);
}

bool IsOutEntry(long entry)
{
   return entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY;
}

// Баланс на начало дня/недели и счётчики дня из истории (после перезапуска)
void InitFromHistory()
{
   datetime now = TimeCurrent();
   g_dayStart = DayStartOf(now);
   g_weekStart = WeekStartOf(now);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double dayPL = 0, weekPL = 0;
   g_slToday = 0;
   g_tradesToday = 0;
   if(HistorySelect(g_weekStart, (datetime)((long)now + 86400)))
   {
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
      {
         ulong dl = HistoryDealGetTicket(i);
         if(dl == 0) continue;
         long type = HistoryDealGetInteger(dl, DEAL_TYPE);
         if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL) continue;
         datetime t = (datetime)HistoryDealGetInteger(dl, DEAL_TIME);
         double pl = DealPL(dl);
         weekPL += pl;
         if(t >= g_dayStart) dayPL += pl;
         if(t < g_dayStart || !IsMyDeal(dl)) continue;
         long entry = HistoryDealGetInteger(dl, DEAL_ENTRY);
         if(entry == DEAL_ENTRY_IN) g_tradesToday++;
         else if(IsOutEntry(entry) && HistoryDealGetInteger(dl, DEAL_REASON) == DEAL_REASON_SL && pl < 0) g_slToday++;
      }
   }
   g_dayStartBal = bal - dayPL;
   g_weekStartBal = bal - weekPL;
   g_dayStopped = false;
   g_dayStopReason = "";
   if(InpMaxSLPerDay > 0 && g_slToday >= InpMaxSLPerDay)
   {
      g_dayStopped = true;
      g_dayStopReason = I2S(g_slToday) + " стопа за день, торговля закрыта до завтра";
   }
}

// Стопов подряд (даже через день) до последнего тейка
int LossStreakFromHistory()
{
   int streak = 0;
   datetime now = TimeCurrent();
   if(!HistorySelect((datetime)((long)now - 90 * 86400), (datetime)((long)now + 86400))) return 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong dl = HistoryDealGetTicket(i);
      if(dl == 0 || !IsMyDeal(dl)) continue;
      if(!IsOutEntry(HistoryDealGetInteger(dl, DEAL_ENTRY))) continue;
      long reason = HistoryDealGetInteger(dl, DEAL_REASON);
      if(reason == DEAL_REASON_TP) break;
      if(reason == DEAL_REASON_SL && DealPL(dl) < 0) streak++;
   }
   return streak;
}

// Статистика закрытых сделок робота на счёте: этап риска и Profit Factor (ТЗ р.2)
void AddTradeStat(double pl)
{
   g_closedTrades++;
   if(pl > 0) g_grossProfit += pl;
   else       g_grossLoss += -pl;
}

void LoadTradeStats()
{
   g_closedTrades = 0;
   g_grossProfit = 0;
   g_grossLoss = 0;
   if(!HistorySelect(0, (datetime)((long)TimeCurrent() + 86400))) return;
   double inComm = 0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong dl = HistoryDealGetTicket(i);
      if(dl == 0 || !IsMyDeal(dl)) continue;
      long entry = HistoryDealGetInteger(dl, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_IN) { inComm = HistoryDealGetDouble(dl, DEAL_COMMISSION); continue; }
      if(!IsOutEntry(entry)) continue;
      AddTradeStat(DealPL(dl) + inComm);
      inComm = 0;
   }
}

// Строка в текстовый файл MQL5/Files в UTF-8 (с BOM), чтобы русский текст читался в Excel на любом сервере
void AppendUtf8Line(string fn, string header, string line)
{
   int h = FileOpen(fn, FILE_READ | FILE_WRITE | FILE_BIN | FILE_SHARE_READ);
   if(h == INVALID_HANDLE)
   {
      LogMsg("Файл: не открыть " + fn + ", ошибка " + I2S(GetLastError()));
      return;
   }
   uchar b[];
   int n;
   if(FileSize(h) == 0)
   {
      uchar bom[3] = {0xEF, 0xBB, 0xBF};
      FileWriteArray(h, bom);
      n = StringToCharArray(header + "\r\n", b, 0, WHOLE_ARRAY, CP_UTF8);
      if(n > 1) FileWriteArray(h, b, 0, n - 1);
   }
   FileSeek(h, 0, SEEK_END);
   n = StringToCharArray(line + "\r\n", b, 0, WHOLE_ARRAY, CP_UTF8);
   if(n > 1) FileWriteArray(h, b, 0, n - 1);
   FileClose(h);
}

string CsvField(string v)
{
   string s = v;
   StringReplace(s, ";", ",");
   StringReplace(s, "\r", " ");
   StringReplace(s, "\n", " ");
   return s;
}

string TS(datetime t) { return t > 0 ? TimeToString(t, TIME_DATE | TIME_SECONDS) : ""; }

// CSV сделок (ТЗ р.11, р.12): скор зоны и слагаемые, триггер, сила Bias, закрытие триггерной свечи, время входа, результат
void WriteCsv(datetime t0, datetime t1, int d, double entry, double sl, double tp, double rr, double lot,
              double riskPct, double riskMoney, double profit, double rRes, string reason, double bal,
              string trig, string trigText, string zone, int score, string scoreText, string bias, datetime trigClose)
{
   string header = "open_time;close_time;trigger_close_time;dir;trigger;trigger_text;zone;score;score_parts;bias;" +
                   "entry;sl;tp;rr;lot;risk_pct;risk_usd;profit;r;reason;balance";
   string line = TS(t0) + ";" + TS(t1) + ";" + TS(trigClose) + ";" + DirStr(d) + ";" + CsvField(trig) + ";" +
                 CsvField(trigText) + ";" + CsvField(zone) + ";" + I2S(score) + ";" + CsvField(scoreText) + ";" +
                 CsvField(bias) + ";" + FP(entry) + ";" + FP(sl) + ";" + FP(tp) + ";" + F2(rr) + ";" +
                 DoubleToString(lot, 2) + ";" + F1(riskPct) + ";" + F2(riskMoney) + ";" + F2(profit) + ";" +
                 F2(rRes) + ";" + reason + ";" + F2(bal);
   AppendUtf8Line(InpCsvFile, header, line);
}

// Данные открытой сделки для CSV переживают перезапуск робота (одна позиция за раз)
string OpenInfoFile() { return "MrCasino_v4_open_" + I2S(InpMagic) + ".txt"; }

void SaveOpenInfo()
{
   int h = FileOpen(OpenInfoFile(), FILE_WRITE | FILE_BIN);
   if(h == INVALID_HANDLE) return;
   string line = I2S(g_ti.posId) + "\t" + g_ti.trig + "\t" + I2S(g_ti.score) + "\t" + g_ti.trigText + "\t" +
                 g_ti.scoreText + "\t" + g_ti.biasText + "\t" + I2S((long)g_ti.trigClose) + "\t" + g_ti.zoneText + "\t" +
                 DoubleToString(g_ti.riskPct, 2);
   uchar b[];
   int n = StringToCharArray(line, b, 0, WHOLE_ARRAY, CP_UTF8);
   if(n > 1) FileWriteArray(h, b, 0, n - 1);
   FileClose(h);
}

void LoadOpenInfo(long posId)
{
   int h = FileOpen(OpenInfoFile(), FILE_READ | FILE_BIN | FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return;
   uchar b[];
   uint sz = (uint)FileSize(h);
   uint got = sz > 0 ? FileReadArray(h, b, 0, (int)sz) : 0;
   FileClose(h);
   if(got == 0) return;
   string s = CharArrayToString(b, 0, (int)got, CP_UTF8);
   string p[];
   if(StringSplit(s, '\t', p) < 9 || StringToInteger(p[0]) != posId) return;
   g_ti.trig = p[1];
   g_ti.score = (int)StringToInteger(p[2]);
   g_ti.trigText = p[3];
   g_ti.scoreText = p[4];
   g_ti.biasText = p[5];
   g_ti.trigClose = (datetime)StringToInteger(p[6]);
   g_ti.zoneText = p[7];
   g_ti.riskPct = StringToDouble(p[8]);
}

// Закрытие позиции: CSV, Telegram, счётчики стопов
void OnPositionClosed(ulong deal)
{
   long posId = HistoryDealGetInteger(deal, DEAL_POSITION_ID);
   long reason = HistoryDealGetInteger(deal, DEAL_REASON);
   datetime t1 = (datetime)HistoryDealGetInteger(deal, DEAL_TIME);
   double profit = DealPL(deal);
   double exitPx = HistoryDealGetDouble(deal, DEAL_PRICE);
   // данные входа из истории позиции
   datetime t0 = 0;
   double entry = 0, sl0 = 0, tp0 = 0, vol = 0;
   string cmt = "";
   int d = 0;
   if(HistorySelectByPosition(posId))
   {
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
      {
         ulong dl = HistoryDealGetTicket(i);
         if(dl == 0) continue;
         if(HistoryDealGetInteger(dl, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
         t0 = (datetime)HistoryDealGetInteger(dl, DEAL_TIME);
         entry = HistoryDealGetDouble(dl, DEAL_PRICE);
         sl0 = HistoryDealGetDouble(dl, DEAL_SL);
         tp0 = HistoryDealGetDouble(dl, DEAL_TP);
         vol = HistoryDealGetDouble(dl, DEAL_VOLUME);
         cmt = HistoryDealGetString(dl, DEAL_COMMENT);
         d = HistoryDealGetInteger(dl, DEAL_TYPE) == DEAL_TYPE_BUY ? 1 : -1;
         if(dl != deal) profit += HistoryDealGetDouble(dl, DEAL_COMMISSION);
      }
   }
   string trig = "?", trigText = "", zoneTxt = "", scoreTxt = "", biasTxt = "";
   datetime trigClose = 0;
   int score = 0;
   double rPts = 0, riskPct = 0;
   ParseComment(cmt, trig, score, rPts, riskPct);
   if(g_ti.active && g_ti.posId == posId)
   {
      trig = g_ti.trig;
      score = g_ti.score;
      if(sl0 <= 0) sl0 = g_ti.sl;
      if(tp0 <= 0) tp0 = g_ti.tp;
      riskPct = g_ti.riskPct;
      trigText = g_ti.trigText;
      zoneTxt = g_ti.zoneText;
      scoreTxt = g_ti.scoreText;
      biasTxt = g_ti.biasText;
      trigClose = g_ti.trigClose;
   }
   double rDist = rPts > 0 ? PT(rPts) : (sl0 > 0 ? MathAbs(entry - sl0) : 0);
   if(g_ti.active && g_ti.posId == posId && g_ti.rDist > 0) rDist = g_ti.rDist;
   double riskMoney = ToPts(rDist) * ValuePerPointPerLot() * vol;
   double rRes = riskMoney > 0 ? profit / riskMoney : 0;
   double rr = rDist > 0 && tp0 > 0 ? MathAbs(tp0 - entry) / rDist : 0;
   string why;
   switch((int)reason)
   {
      case DEAL_REASON_TP: why = "TP"; break;
      case DEAL_REASON_SL: why = profit < 0 ? "SL" : "BE/TRAIL"; break;
      case DEAL_REASON_SO: why = "STOPOUT"; break;
      case DEAL_REASON_EXPERT: why = g_closeReason != "" ? g_closeReason : "EXPERT"; break;
      default: why = "MANUAL"; break;
   }
   g_closeReason = "";
   if(reason == DEAL_REASON_SL && profit < 0)
   {
      g_slToday++;
      g_lossStreak++;
   }
   if(reason == DEAL_REASON_TP) g_lossStreak = 0;
   AddTradeStat(profit);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   WriteCsv(t0, t1, d, entry, sl0, tp0, rr, vol, riskPct, riskMoney, profit, rRes, why, bal,
            trig, trigText, zoneTxt, score, scoreTxt, biasTxt, trigClose);
   string whyRu = why == "TP" ? "тейк" : (why == "SL" ? "стоп" : (why == "BE/TRAIL" ? "безубыток/подтяжка" :
                  (why == "REVERSE" ? "разворот" : (why == "FRIDAY" ? "пятница" : (why == "EMERGENCY" ? "аварийный стоп" :
                  (why == "MANUAL" ? "ручное" : why))))));
   string m = "MrCasino " + MC_VERSION + " | СДЕЛКА ЗАКРЫТА: " + whyRu + "\n" + DirStr(d) + " " + trig + " | вход " + FP(entry) +
              " -> выход " + FP(exitPx) + "\nРезультат $" + F2(profit) + " (" + F2(rRes) + "R) | баланс $" + F2(bal) +
              "\nСтопов сегодня " + I2S(g_slToday) + "/" + I2S(InpMaxSLPerDay) + ", подряд " + I2S(g_lossStreak) +
              "\nРиск: " + PhaseText();
   LogMsg(m);
   TgSend(m);
   if(!g_isTester) GlobalVariableDel(MC_PREFIX + "R_" + I2S(posId));
   if(g_ti.posId == posId) g_ti.active = false;
   if(InpMaxSLPerDay > 0 && g_slToday >= InpMaxSLPerDay) StopDay(I2S(g_slToday) + " стопа за день");
}

string UrlEncode(string s)
{
   uchar b[];
   int n = StringToCharArray(s, b, 0, WHOLE_ARRAY, CP_UTF8);
   string res = "";
   for(int i = 0; i < n; i++)
   {
      uchar c = b[i];
      if(c == 0) break;
      if((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~')
         res += CharToString(c);
      else
         res += StringFormat("%%%02X", c);
   }
   return res;
}

// Отправка в Telegram. Ошибка отправки не останавливает торговлю
bool TgSend(string text)
{
   if(g_isTester || InpTgToken == "" || InpTgChatId == "") return false;
   string url = "https://api.telegram.org/bot" + InpTgToken + "/sendMessage";
   string body = "chat_id=" + UrlEncode(InpTgChatId) + "&disable_web_page_preview=true&text=" + UrlEncode(text);
   char post[], result[];
   ArrayResize(post, StringToCharArray(body, post, 0, WHOLE_ARRAY, CP_UTF8) - 1);
   string headers = "Content-Type: application/x-www-form-urlencoded\r\n";
   string resHeaders;
   ResetLastError();
   int code = WebRequest("POST", url, headers, 5000, post, result, resHeaders);
   if(code != 200)
   {
      int err = GetLastError();
      LogMsg("Telegram: не отправлено, HTTP " + I2S(code) + ", ошибка " + I2S(err) +
             (err == 4014 ? " - разрешите https://api.telegram.org в Сервис -> Настройки -> Советники" : ""));
      return false;
   }
   return true;
}

void SendDailyReport(datetime bk)
{
   datetime bkDay = DayStartOf(bk);
   datetime fromSrv = (datetime)((long)bkDay - (long)(InpTimezoneBishkek - ServerGMTOffset()) * 3600);
   int cnt = 0, wins = 0;
   double sum = 0;
   if(HistorySelect(fromSrv, (datetime)((long)TimeCurrent() + 60)))
   {
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
      {
         ulong dl = HistoryDealGetTicket(i);
         if(dl == 0 || !IsMyDeal(dl) || !IsOutEntry(HistoryDealGetInteger(dl, DEAL_ENTRY))) continue;
         double pl = DealPL(dl);
         cnt++;
         if(pl > 0) wins++;
         sum += pl;
      }
   }
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double dd = g_peakBal > 0 ? (g_peakBal - bal) / g_peakBal * 100.0 : 0;
   string m = "MrCasino " + MC_VERSION + " | ОТЧЁТ ЗА " + TimeToString(bkDay, TIME_DATE) + " (Бишкек)" +
              "\nСделок " + I2S(cnt) + ", прибыльных " + I2S(wins) + ", винрейт " + (cnt > 0 ? F1(100.0 * wins / cnt) : "0") + "%" +
              "\nРезультат $" + F2(sum) + " | баланс $" + F2(bal) + " | просадка от пика " + F1(dd) + "% (пик $" + F2(g_peakBal) + ")" +
              "\nСтопов сегодня " + I2S(g_slToday) + "/" + I2S(InpMaxSLPerDay) + ", подряд " + I2S(g_lossStreak) +
              "\nРиск: " + PhaseText() +
              "\nBias на завтра: " + g_biasText;
   LogMsg(m);
   TgSend(m);
}

int BishkekDayKey(datetime bk)
{
   MqlDateTime s;
   TimeToStruct(bk, s);
   return s.year * 1000 + s.day_of_year;
}

void CheckDailyReport()
{
   if(g_minReport < 0) return;
   datetime bk = ToBishkek(ServerNow());
   int key = BishkekDayKey(bk);
   if(MinOfDay(bk) < g_minReport || key == g_lastReportDay) return;
   g_lastReportDay = key;
   SendDailyReport(bk);
}

bool InTradingSession(datetime now)
{
   int dow = DowOf(now);
   if(dow == 0 || dow == 6) return false;
   if(InRollover(MinOfDay(now))) return false;
   long secs = (long)now - (long)DayStartOf(now);
   datetime from, to;
   bool any = false;
   for(uint s = 0; s < 10; s++)
   {
      if(!SymbolInfoSessionTrade(g_sym, (ENUM_DAY_OF_WEEK)dow, s, from, to)) break;
      any = true;
      long f = (long)from, t = (long)to;
      if(t <= f) t = 86400;
      if(secs >= f && secs < t) return true;
   }
   return !any;
}

void CheckNoQuotes()
{
   datetime now = TimeTradeServer();
   if(g_lastTickTime == 0 || !InTradingSession(now)) return;
   if((long)now - (long)g_lastTickTime <= (long)InpNoTicksMin * 60 || g_noQuotesSent) return;
   g_noQuotesSent = true;
   string m = "MrCasino " + MC_VERSION + " | Нет котировок " + g_sym + " больше " + I2S(InpNoTicksMin) +
              " мин (последний тик " + TimeToString(g_lastTickTime, TIME_DATE | TIME_SECONDS) + " сервер)";
   LogMsg(m);
   TgSend(m);
}

// Зоны, давшие сделку, хранятся в файле: после перезапуска они остаются USED
void LoadUsedKeys()
{
   ArrayResize(g_usedKeys, 0);
   string fn = "MrCasino_v4_used_" + I2S(InpMagic) + ".txt";
   int h = FileOpen(fn, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return;
   while(!FileIsEnding(h))
   {
      string k = FileReadString(h);
      if(k != "") AddToList(g_usedKeys, k, 2000);
   }
   FileClose(h);
}

void SaveUsedKey(string key)
{
   string fn = "MrCasino_v4_used_" + I2S(InpMagic) + ".txt";
   int h = FileOpen(fn, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return;
   FileSeek(h, 0, SEEK_END);
   FileWriteString(h, key + "\r\n");
   FileClose(h);
}

//==================================================================
// МОДУЛЬ 8. Reporting: панель и график (ТЗ р.12)
//==================================================================
#define PANEL_LINES 12

void PanelLine(int idx, string text, color clr)
{
   string name = MC_PREFIX + "P_" + I2S(idx);
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 14);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 26 + idx * 16);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
}

void CreatePanel()
{
   string name = MC_PREFIX + "P_BG";
   if(ObjectFind(0, name) >= 0) return;
   ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 6);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 20);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, 560);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, PANEL_LINES * 16 + 12);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

string NearestZoneText(int side)
{
   if(ArraySize(g_m5) < 2) return "-";
   double px = g_m5[1].close;
   int best = -1;
   double bestD = 0;
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
   {
      int sd;
      double dist = ZoneDist(g_zones[i], px, sd);
      if(sd != side || g_zones[i].status == ZS_BROKEN) continue;
      if(best < 0 || dist < bestD) { best = i; bestD = dist; }
   }
   if(best < 0) return "нет";
   return ZoneShort(g_zones[best]) + " скор " + I2S(ZoneScore(g_zones[best])) + " " + StatusStr(g_zones[best].status) +
          " (" + F1(ToPts(bestD)) + " п.)";
}

string StateText()
{
   if(g_emergency) return "Аварийный стоп";
   if(HasMyPosition()) return "В сделке";
   if(g_weekStopped) return "Стоп на неделю";
   if(g_dayStopped) return "Стоп на сегодня";
   if(g_bias == 0) return "Bias NONE, входов нет";
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
      if(g_zones[i].cyc == 2) return "Точка 2, жду точку 3 (" + ZoneShort(g_zones[i]) + ")";
   for(int i = 0; i < nz; i++)
      if(g_zones[i].inside && (g_zones[i].status == ZS_ACTIVE || g_zones[i].status == ZS_CONFIRMED))
         return "Цена в зоне, жду триггер (" + ZoneShort(g_zones[i]) + ")";
   return "Жду цену в зоне";
}

void UpdatePanel()
{
   if(!g_draw) return;
   CreatePanel();
   MqlTick tk;
   double spread = 0;
   if(SymbolInfoTick(g_sym, tk)) spread = tk.ask - tk.bid;
   datetime now = ServerNow();
   string nw = NewsBlockReason(now);
   bool roll = InRollover(MinOfDay(now));
   string tb = TimeBlockReason(now);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double dayRes = eq - g_dayStartBal;
   double dayPct = g_dayStartBal > 0 ? dayRes / g_dayStartBal * 100.0 : 0;
   double lalB = 0, lalS = 0;
   string srcB = "", srcS = "";
   double px = ArraySize(g_m5) > 1 ? g_m5[1].close : tk.bid;
   bool hb = FindLAL(1, px, lalB, srcB), hs = FindLAL(-1, px, lalS, srcS);
   PanelLine(0, "MrCasino v" + MC_VERSION + " | " + g_sym + " | 1 пункт = $1 цены", clrGold);
   PanelLine(1, "Bias: " + g_biasText, g_bias > 0 ? clrLime : (g_bias < 0 ? clrTomato : clrSilver));
   PanelLine(2, "Спред " + F2(ToPts(spread)) + (spread > PT(InpMaxSpread) ? " (выше " + F2(InpMaxSpread) + ")" : "") +
                " | новости: " + (nw == "" ? "нет" : nw) + " | ролловер: " + (roll ? "да" : "нет"),
             (spread > PT(InpMaxSpread) || nw != "" || roll) ? clrOrange : clrSilver);
   PanelLine(3, "Время: " + (tb == "" ? "вход разрешён" : tb) + " | сервер " + TimeToString(now, TIME_MINUTES) +
                " (GMT+" + I2S(ServerGMTOffset()) + "), Бишкек " + TimeToString(ToBishkek(now), TIME_MINUTES), clrSilver);
   PanelLine(4, "Баланс $" + F2(bal) + " | equity $" + F2(eq) + " | день " + (dayRes >= 0 ? "+" : "") + F2(dayRes) + "$ (" +
                (dayPct >= 0 ? "+" : "") + F1(dayPct) + "%)", dayRes >= 0 ? clrLime : clrTomato);
   PanelLine(5, "Стопов сегодня " + I2S(g_slToday) + "/" + I2S(InpMaxSLPerDay) + " | сделок " + I2S(g_tradesToday) + "/" +
                (InpMaxTradesPerDay > 0 ? I2S(InpMaxTradesPerDay) : "без лимита") + " | стопов подряд " + I2S(g_lossStreak), clrSilver);
   PanelLine(6, "Зона сверху: " + NearestZoneText(1), clrTomato);
   PanelLine(7, "Зона снизу:  " + NearestZoneText(-1), clrLime);
   PanelLine(8, "LAL BUY: " + (hb ? FP(lalB) + " " + srcB : "нет") + " | LAL SELL: " + (hs ? FP(lalS) + " " + srcS : "нет"), clrSilver);
   PanelLine(9, "Состояние: " + StateText(), clrWhite);
   PanelLine(10, "Риск: " + PhaseText() + " | цель " + F1(InpRiskPct) + "%, потолок " + F1(InpRiskMaxPct) + "%" +
                 (InpLossStreak > 0 && g_lossStreak >= InpLossStreak ? " | мин. лот до тейка" : "") +
                 (InpFixedLot > 0 ? " | фикс. лот " + DoubleToString(InpFixedLot, 2) : ""), clrSilver);
   PanelLine(11, "Зон " + I2S(ArraySize(g_zones)) + " | уровней ликвидности " + I2S(ArraySize(g_liq)) +
                 (DataReady() ? "" : " | жду историю"), clrDimGray);
   ChartRedraw(0);
}

void MarkText(datetime t, double price, string text, int d, color clr)
{
   if(!g_draw || !InpDrawSignals) return;
   string name = MC_PREFIX + "S_" + I2S((long)t) + "_" + text + "_" + I2S(d);
   if(ObjectFind(0, name) >= 0) return;
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, t, price)) return;
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, d > 0 ? ANCHOR_UPPER : ANCHOR_LOWER);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void DrawLevel(string name, datetime t1, datetime t2, double price, color clr, ENUM_LINE_STYLE style, int width, string label)
{
   if(!ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price)) return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, label);
   if(label == "") return;
   string tn = name + "_T";
   if(!ObjectCreate(0, tn, OBJ_TEXT, 0, t2, price)) return;
   ObjectSetString(0, tn, OBJPROP_TEXT, label);
   ObjectSetInteger(0, tn, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, tn, OBJPROP_HIDDEN, true);
}

void DrawZones()
{
   ObjectsDeleteAll(0, MC_PREFIX + "Z_");
   if(!g_draw || !InpDrawZones) return;
   datetime tEnd = (datetime)((long)TimeCurrent() + 3 * PeriodSeconds(PERIOD_H4));
   int nz = ArraySize(g_zones);
   for(int i = 0; i < nz; i++)
   {
      string name = MC_PREFIX + "Z_" + g_zones[i].key;
      color c = g_zones[i].dir > 0 ? clrSeaGreen : clrFireBrick;
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, g_zones[i].obTime, g_zones[i].hi, tEnd, g_zones[i].lo)) continue;
      ObjectSetInteger(0, name, OBJPROP_COLOR, c);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      string st;
      int sc = ZoneScoreTxt(g_zones[i], st);
      ObjectSetString(0, name, OBJPROP_TOOLTIP, ZoneShort(g_zones[i]) + " скор " + I2S(sc) + ": " + st);
      string tn = name + "_T";
      if(ObjectCreate(0, tn, OBJ_TEXT, 0, tEnd, g_zones[i].dir > 0 ? g_zones[i].lo : g_zones[i].hi))
      {
         ObjectSetString(0, tn, OBJPROP_TEXT, DirStr(g_zones[i].dir) + " " + TfStr(g_zones[i].tf) + " скор " + I2S(sc) + " " +
                         StatusStr(g_zones[i].status));
         ObjectSetInteger(0, tn, OBJPROP_COLOR, c);
         ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, tn, OBJPROP_ANCHOR, g_zones[i].dir > 0 ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER);
         ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, tn, OBJPROP_HIDDEN, true);
      }
      // метка FU, подтвердившего зону
      string fn = name + "_F";
      if(ObjectCreate(0, fn, OBJ_TEXT, 0, g_zones[i].fuTime, g_zones[i].fuExt))
      {
         ObjectSetString(0, fn, OBJPROP_TEXT, (IsSFU(g_zones[i].fuType) ? "SFU " : "FU ") + TfStr(g_zones[i].fuTf));
         ObjectSetInteger(0, fn, OBJPROP_COLOR, c);
         ObjectSetInteger(0, fn, OBJPROP_FONTSIZE, 7);
         ObjectSetInteger(0, fn, OBJPROP_ANCHOR, g_zones[i].dir > 0 ? ANCHOR_UPPER : ANCHOR_LOWER);
         ObjectSetInteger(0, fn, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, fn, OBJPROP_HIDDEN, true);
      }
   }
}

void DrawLiquidity()
{
   ObjectsDeleteAll(0, MC_PREFIX + "L_");
   ObjectsDeleteAll(0, MC_PREFIX + "R_");
   if(!g_draw || !InpDrawLiquidity || ArraySize(g_m5) < 2) return;
   double px = g_m5[1].close;
   datetime tEnd = (datetime)((long)TimeCurrent() + 2 * PeriodSeconds(PERIOD_H1));
   int n = ArraySize(g_liq);
   int drawn = 0;
   for(int i = 0; i < n && drawn < 40; i++)
   {
      if(!g_liq[i].major || MathAbs(g_liq[i].price - px) > PT(InpZoneMaxDist)) continue;
      DrawLevel(MC_PREFIX + "L_" + I2S(i), g_liq[i].t, tEnd, g_liq[i].price,
                g_liq[i].type > 0 ? clrGoldenrod : clrDodgerBlue, STYLE_DOT, 1, "");
      ObjectSetString(0, MC_PREFIX + "L_" + I2S(i), OBJPROP_TOOLTIP, g_liq[i].src + " " + FP(g_liq[i].price));
      drawn++;
   }
   double lv;
   string src;
   if(FindLAL(1, px, lv, src))  DrawLevel(MC_PREFIX + "L_LALB", (datetime)((long)TimeCurrent() - 6 * 3600), tEnd, lv, clrGold, STYLE_SOLID, 2, "LAL BUY " + src);
   if(FindLAL(-1, px, lv, src)) DrawLevel(MC_PREFIX + "L_LALS", (datetime)((long)TimeCurrent() - 6 * 3600), tEnd, lv, clrDeepSkyBlue, STYLE_SOLID, 2, "LAL SELL " + src);
   for(int k = 0; k < 2; k++)
   {
      if(!g_rt[k].valid) continue;
      for(int j = 0; j < 4; j++)
         DrawLevel(MC_PREFIX + "R_" + I2S(k) + "_" + I2S(j), g_rt[k].t, tEnd, g_rt[k].lv[j], clrViolet, STYLE_DASHDOT, 1,
                   "Level #" + I2S(j + 1) + " " + TfStr(g_rt[k].tf) + (g_rt[k].dir < 0 ? " медв." : " быч."));
   }
}

void RedrawAll()
{
   if(!g_draw) return;
   DrawZones();
   DrawLiquidity();
   UpdatePanel();
}

//==================================================================
// ГЛАВНЫЙ ЦИКЛ
//==================================================================
void RefreshData(bool force)
{
   bool nW1 = NewBar(PERIOD_W1, g_tW1) || force;
   bool nD1 = NewBar(PERIOD_D1, g_tD1) || force;
   bool nH4 = NewBar(PERIOD_H4, g_tH4) || force;
   bool nH1 = NewBar(PERIOD_H1, g_tH1) || force;
   bool nM15 = NewBar(PERIOD_M15, g_tM15) || force;
   if(nW1 || ArraySize(g_w1) < 3) LoadRates(PERIOD_W1, g_w1, BARS_W1);
   if(nD1 || ArraySize(g_d1) < 50) { LoadRates(PERIOD_D1, g_d1, BARS_D1); BuildSuffixHL(g_d1, g_d1MaxH, g_d1MinL); BuildSuffixC(g_d1, g_d1MaxC, g_d1MinC); }
   if(nH4 || ArraySize(g_h4) < 70) LoadRates(PERIOD_H4, g_h4, BARS_H4);
   if(nH1 || ArraySize(g_h1) < 110) { LoadRates(PERIOD_H1, g_h1, BARS_H1); BuildSuffixHL(g_h1, g_h1MaxH, g_h1MinL); BuildSuffixC(g_h1, g_h1MaxC, g_h1MinC); }
   if(nM15 || ArraySize(g_m15) < 110) LoadRates(PERIOD_M15, g_m15, BARS_M15);
   LoadRates(PERIOD_M5, g_m5, BARS_M5);
   BuildSuffixHL(g_m5, g_m5MaxH, g_m5MinL);
   if(!DataReady())
   {
      if(!g_dataWarned) LogMsg("Мало истории для анализа, жду загрузки баров (M5 " + I2S(ArraySize(g_m5)) + ", D1 " + I2S(ArraySize(g_d1)) + ")");
      g_dataWarned = true;
      return;
   }
   if(g_dataWarned) { g_dataWarned = false; force = true; nD1 = true; nH4 = true; nH1 = true; nM15 = true; }
   if(nH1) CheckZoneBreaks();
   if(nD1 || nH4 || nH1) RebuildRetest();
   if(nH4 || nH1) RebuildZones();
   if(nD1 || nH4 || nH1) ComputeBias();
   BuildLiquidity();
   UpdateZonesLive();
   if(nM15 && !force) CheckReverseExit();
   if(!force) EvaluateSignals(nM15);
}

void OnNewM5()
{
   CheckDayWeek();
   RefreshData(false);
   if(g_isTester) CheckDailyReport();
   RedrawAll();
}

int OnInit()
{
   g_isTester = MQLInfoInteger(MQL_TESTER) != 0;
   g_isVisual = MQLInfoInteger(MQL_VISUAL_MODE) != 0;
   g_draw = !g_isTester || g_isVisual;
   if(_Symbol != InpSymbol)
   {
      Print("[MC4] Робот работает только на ", InpSymbol, ", а график ", _Symbol, ". Запуск отменён.");
      return INIT_FAILED;
   }
   g_minRollFrom = ParseHHMM(InpRolloverFrom);
   g_minRollTo = ParseHHMM(InpRolloverTo);
   g_minFriNoEntry = ParseHHMM(InpFridayNoEntry);
   g_minFriClose = ParseHHMM(InpFridayClose);
   g_minReport = ParseHHMM(InpTgDailyReport);
   if(g_minRollFrom < 0 || g_minRollTo < 0 || g_minFriNoEntry < 0 || g_minFriClose < 0 || g_minReport < 0 ||
      InpStopMin <= 0 || InpStopMax < InpStopMin || InpMinRR <= 0 || InpRiskPct <= 0 || InpRiskMaxPct <= 0 ||
      InpPointSize <= 0 || InpZoneMaxWidth <= 0 || InpFractalBars < 1 || InpATRPeriod < 1 || InpStartBalance <= 0 ||
      InpHCSMaxGapBars < 1 || InpPhase1Trades < 0)
   {
      Print("[MC4] Ошибка во входных параметрах (время ЧЧ:ММ, стоп, RR, риск, размер пункта)");
      return INIT_PARAMETERS_INCORRECT;
   }
   g_sym = _Symbol;
   g_digits = (int)SymbolInfoInteger(g_sym, SYMBOL_DIGITS);
   g_point = SymbolInfoDouble(g_sym, SYMBOL_POINT);
   g_tickSize = SymbolInfoDouble(g_sym, SYMBOL_TRADE_TICK_SIZE);
   if(g_tickSize <= 0) g_tickSize = g_point;
   g_trade.SetExpertMagicNumber((ulong)InpMagic);
   g_trade.SetTypeFillingBySymbol(g_sym);
   g_trade.SetDeviationInPoints((ulong)MathMax(1.0, MathRound(PT(InpMaxSlippage) / g_point)));
   g_trade.LogLevel(LOG_LEVEL_ERRORS);
   g_ti.active = false;
   g_ti.posId = 0;
   ResetRetest(0);
   ResetRetest(1);
   ArrayResize(g_zones, 0);
   ArrayResize(g_brokenKeys, 0);
   ArrayResize(g_loggedKeys, 0);
   LoadUsedKeys();
   InitFromHistory();
   g_lossStreak = LossStreakFromHistory();
   LoadTradeStats();
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   g_peakBal = MathMax(bal, InpStartBalance);
   string gvPeak = MC_PREFIX + "PEAK_" + I2S(AccountInfoInteger(ACCOUNT_LOGIN));
   if(!g_isTester && GlobalVariableCheck(gvPeak)) g_peakBal = MathMax(g_peakBal, GlobalVariableGet(gvPeak));
   g_emergency = AccountInfoDouble(ACCOUNT_EQUITY) < InpStartBalance * InpEquityStopPct / 100.0;
   if(g_emergency) LogMsg("Equity ниже " + F1(InpEquityStopPct) + "% стартового депо: торговля выключена (аварийный стоп)");
   ulong ticket;
   if(SelectMyPosition(ticket)) RecoverTradeInfo(ticket);
   g_lastTickTime = TimeCurrent();
   g_tM5 = iTime(g_sym, PERIOD_M5, 0);
   RefreshData(true);
   LoadNews();
   datetime bk = ToBishkek(ServerNow());
   if(MinOfDay(bk) >= g_minReport) g_lastReportDay = BishkekDayKey(bk);
   if(!g_isTester) EventSetTimer(1);
   RedrawAll();
   string m = "MrCasino " + MC_VERSION + " запущен на " + g_sym + " | баланс $" + F2(bal) + " | Bias " + g_biasText +
              " | стопов сегодня " + I2S(g_slToday) + "/" + I2S(InpMaxSLPerDay) + ", подряд " + I2S(g_lossStreak) +
              " | риск " + PhaseText() + (g_isTester ? " | тестер" : "");
   LogMsg(m);
   TgSend(m);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, MC_PREFIX);
   ChartRedraw(0);
   LogMsg("Остановлен, причина " + I2S(reason));
}

void OnTick()
{
   g_lastTickTime = TimeCurrent();
   if(g_noQuotesSent)
   {
      g_noQuotesSent = false;
      string m = "MrCasino " + MC_VERSION + " | Котировки " + g_sym + " восстановлены";
      LogMsg(m);
      TgSend(m);
   }
   CheckDayWeek();
   CheckProtections();
   CheckFridayClose();
   ManagePosition();
   datetime t5 = iTime(g_sym, PERIOD_M5, 0);
   if(t5 != 0 && t5 != g_tM5)
   {
      g_tM5 = t5;
      OnNewM5();
   }
}

void OnTimer()
{
   CheckNoQuotes();
   CheckDailyReport();
   if((long)ServerNow() - (long)g_newsLoaded >= 3600) LoadNews();
   UpdatePanel();
}

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   ulong deal = trans.deal;
   if(deal == 0 || !HistoryDealSelect(deal)) return;
   if(!IsMyDeal(deal)) return;
   if(!IsOutEntry(HistoryDealGetInteger(deal, DEAL_ENTRY))) return;
   OnPositionClosed(deal);
}
//+------------------------------------------------------------------+
