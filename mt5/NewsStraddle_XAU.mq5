//+------------------------------------------------------------------+
//| NewsStraddle_XAU.mq5                                             |
//| Советник по ТЗ «NewsStraddle XAUUSD (депо 100, лот 0.1)»,        |
//| 19 дек. 2026, Consigliere.                                       |
//|                                                                  |
//| Схема: Buy Stop на Ask+отступ и Sell Stop на Bid-отступ.         |
//| Сработал один - второй удаляется (OCO). Тейк-профита нет,        |
//| сделку закрывает ползущий стоп. Если сделка закрылась по стопу   |
//| (в минус или в плюс) - сразу обратная сделка по рынку, до N      |
//| разворотов подряд.                                               |
//|                                                                  |
//| ПУНКТ ТЗ = InpPtsSize в цене (по золоту $0.01), а НЕ _Point      |
//| брокера: у Exness XAUUSD котируется с 3 знаками (_Point = 0.001),|
//| у других брокеров с 2. Так дистанции одинаковы на любом счёте.   |
//+------------------------------------------------------------------+
#property copyright "Consigliere"
#property version   "1.00"
#property description "NewsStraddle XAUUSD M1: Buy Stop + Sell Stop, OCO, трейлинг 150 п., разворот по стопу до 5 раз."
#property description "1 пункт ТЗ = $0.01 по золоту (InpPtsSize). Не гарантия прибыли: депозит можно потерять."

#include <Trade\Trade.mqh>

//==================================================================
// ПАРАМЕТРЫ (раздел 4 ТЗ)
//==================================================================
input group "Объём и дистанции (1 пункт = InpPtsSize в цене)"
input double InpLot             = 0.10;   // Объём сделки
input double InpPtsSize         = 0.01;   // Размер пункта ТЗ в цене ($0.01 по золоту)
input int    InpOffsetPts       = 60;     // Отступ отложенных ордеров от цены
input int    InpSLPts           = 150;    // Начальный стоп-лосс
input int    InpTPPts           = 0;      // Тейк-профит (0 = нет)

input group "Ползущий стоп, безубыток, время"
input bool   InpTrailOn         = true;   // Стоп едет за ценой с момента входа
input int    InpTrailDistPts    = 150;    // Дистанция стопа от цены
input int    InpTrailStepPts    = 10;     // Шаг движения стопа
input int    InpBEStartPts      = 0;      // Безубыток после N пунктов (0 = выкл.)
input int    InpMaxPosSec       = 0;      // Закрытие по времени, сек (0 = выкл.)

input group "Режим работы (время = серверное время брокера)"
input bool   InpAlwaysOn        = true;   // true = весь день по будням; false = только окно новости
input int    InpStartHour       = 15;     // Начало окна: час (время новости - 1 мин)
input int    InpStartMin        = 29;     // Начало окна: минута
input int    InpWindowMin       = 6;      // Длина окна, минуты
input int    InpPendingLifeSec  = 20;     // Жизнь отложенных ордеров, сек
input int    InpCooldownSec     = 5;      // Пауза между постановками, сек
input int    InpMaxCycles       = 0;      // Постановок за день/окно (0 = без лимита)

input group "Разворот по стопу"
input bool   InpReverseOn       = true;   // Обратная сделка после закрытия по стопу
input int    InpMaxReversals    = 5;      // Разворотов подряд, максимум

input group "Защита"
input int    InpMaxSpreadPts    = 40;     // Максимальный спред для постановки, пунктов
input double InpMaxDailyLossPct = 30.0;   // Дневной лимит убытка, % баланса на начало дня
input int    InpSlippagePts     = 30;     // Допустимое проскальзывание рыночного ордера, пунктов

input group "Служебное"
input ulong  InpMagic           = 770019; // Номер советника

//==================================================================
// СОСТОЯНИЕ
//==================================================================
CTrade   g_trade;
double   g_pt            = 0.01;  // пункт ТЗ в цене
double   g_tick          = 0.0;   // минимальный шаг цены
int      g_digits        = 2;

datetime g_dayStart      = 0;     // 00:00 текущего серверного дня
double   g_dayBalance    = 0.0;   // баланс на начало дня
bool     g_dayStopped    = false; // дневной лимит достигнут
double   g_realized      = 0.0;   // закрытый результат советника за день
bool     g_realizedDirty = true;
int      g_cycles        = 0;     // постановок пары за день/окно

datetime g_placeTime     = 0;     // когда поставлена текущая пара
datetime g_lastFlat      = 0;     // когда последний раз стали «пустыми» (для паузы)

long     g_posId         = 0;     // идентификатор открытой позиции
long     g_closedId      = 0;     // позиция, закрытие которой разбираем
datetime g_closedSeen    = 0;

int      g_chain         = 0;     // сколько разворотов уже сделано в цепочке
bool     g_revPending    = false; // нужно открыть обратную сделку
bool     g_revBuy        = false; // направление обратной сделки
int      g_revTries      = 0;

bool     g_marginWarned  = false;
datetime g_lastModifyErr = 0;
datetime g_lastStatus    = 0;
string   g_state         = "";

//==================================================================
// УТИЛИТЫ
//==================================================================
double Pts(const int n) { return n * g_pt; }

double NormPrice(const double p)
{
   if(g_tick > 0.0)
      return NormalizeDouble(MathRound(p / g_tick) * g_tick, g_digits);
   return NormalizeDouble(p, g_digits);
}

double NormLot(const double lot)
{
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double v = lot;
   if(step > 0.0)
      v = MathFloor(v / step + 1e-9) * step;
   v = MathMax(vmin, MathMin(vmax, v));
   return NormalizeDouble(v, 2);
}

double StopsLevelPrice()
{
   long lvl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long frz = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   long mx  = (lvl > frz) ? lvl : frz;
   return (double)mx * _Point;
}

double SpreadPts(const MqlTick &tk) { return (tk.ask - tk.bid) / g_pt; }

bool IsMine(const ulong magic, const string sym) { return magic == InpMagic && sym == _Symbol; }

// Открытые позиции советника. ticket = самая ранняя.
int CountPositions(ulong &ticket)
{
   int n = 0;
   ticket = 0;
   datetime best = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(!IsMine((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL)))
         continue;
      n++;
      datetime tm = (datetime)PositionGetInteger(POSITION_TIME);
      if(ticket == 0 || tm < best)
      {
         ticket = t;
         best = tm;
      }
   }
   return n;
}

// Отложенные ордера советника.
void CountPendings(int &nBuy, int &nSell)
{
   nBuy = 0;
   nSell = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0)
         continue;
      if(!IsMine((ulong)OrderGetInteger(ORDER_MAGIC), OrderGetString(ORDER_SYMBOL)))
         continue;
      long type = OrderGetInteger(ORDER_TYPE);
      if(type == ORDER_TYPE_BUY_STOP)
         nBuy++;
      else if(type == ORDER_TYPE_SELL_STOP)
         nSell++;
   }
}

void DeleteAllPendings()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0)
         continue;
      if(!IsMine((ulong)OrderGetInteger(ORDER_MAGIC), OrderGetString(ORDER_SYMBOL)))
         continue;
      if(!g_trade.OrderDelete(t))
         Print("NS: не удалось удалить ордер #", t, ": ", g_trade.ResultRetcodeDescription());
   }
}

bool IsWeekend(const datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   return d.day_of_week == 0 || d.day_of_week == 6;
}

bool InWindow(const datetime t)
{
   if(InpAlwaysOn)
      return true;
   MqlDateTime d;
   TimeToStruct(t, d);
   int now   = d.hour * 60 + d.min;
   int start = InpStartHour * 60 + InpStartMin;
   int diff  = (now - start + 1440) % 1440;   // окно может переходить через полночь
   return diff < InpWindowMin;
}

bool TradingTime(const datetime t) { return !IsWeekend(t) && InWindow(t); }

//==================================================================
// ДНЕВНОЙ ЛИМИТ (раздел 5)
//==================================================================
void NewDayCheck(const datetime now)
{
   MqlDateTime d;
   TimeToStruct(now, d);
   d.hour = 0;
   d.min = 0;
   d.sec = 0;
   datetime day = StructToTime(d);
   if(day == g_dayStart)
      return;
   g_dayStart      = day;
   g_dayBalance    = AccountInfoDouble(ACCOUNT_BALANCE);
   g_dayStopped    = false;
   g_cycles        = 0;
   g_realizedDirty = true;
   Print("NS: новый день ", TimeToString(day, TIME_DATE), ", баланс на начало ", DoubleToString(g_dayBalance, 2));
}

double RealizedToday()
{
   if(!g_realizedDirty)
      return g_realized;
   double sum = 0.0;
   if(HistorySelect(g_dayStart, TimeCurrent() + 86400))
   {
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0)
            continue;
         if(!IsMine((ulong)HistoryDealGetInteger(d, DEAL_MAGIC), HistoryDealGetString(d, DEAL_SYMBOL)))
            continue;
         sum += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
              + HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
      }
      g_realized = sum;
      g_realizedDirty = false;
   }
   return g_realized;
}

double FloatingMine()
{
   double sum = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(!IsMine((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL)))
         continue;
      sum += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return sum;
}

// true - лимит достигнут (до конца дня новых ордеров нет)
bool DailyLossCheck()
{
   if(g_dayStopped)
      return true;
   if(InpMaxDailyLossPct <= 0.0 || g_dayBalance <= 0.0)
      return false;
   double limit = g_dayBalance * InpMaxDailyLossPct / 100.0;
   double pnl = RealizedToday() + FloatingMine();
   if(pnl <= -limit)
   {
      g_dayStopped = true;
      g_revPending = false;
      g_chain = 0;
      DeleteAllPendings();
      Print("NS: дневной лимит убытка достигнут (", DoubleToString(pnl, 2), " при лимите -",
            DoubleToString(limit, 2), "). Новых ордеров до следующего дня нет.");
   }
   return g_dayStopped;
}

//==================================================================
// ПОСТАНОВКА ПАРЫ (раздел 3, пп. 2-5)
//==================================================================
bool MarginOk(const double lot, const MqlTick &tk)
{
   double m = 0.0;
   if(!OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, lot, tk.ask, m))
      return true;   // брокер не дал посчитать - решит сервер
   double fm = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(m > fm)
   {
      if(!g_marginWarned)
         Print("NS: не хватает маржи: нужно ", DoubleToString(m, 2), ", свободно ", DoubleToString(fm, 2),
               ". Уменьшите лот или проверьте плечо.");
      g_marginWarned = true;
      return false;
   }
   g_marginWarned = false;
   return true;
}

bool ResultOk()
{
   uint rc = g_trade.ResultRetcode();
   return rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED || rc == TRADE_RETCODE_DONE_PARTIAL;
}

void PlacePair(const MqlTick &tk, const datetime now)
{
   double lot = NormLot(InpLot);
   if(!MarginOk(lot, tk))
   {
      g_lastFlat = now;
      return;
   }
   double lvl = StopsLevelPrice();
   double off = MathMax(Pts(InpOffsetPts), lvl + g_tick);
   double sl  = MathMax(Pts(InpSLPts), lvl + g_tick);

   double bPrice = NormPrice(tk.ask + off);
   double bSL    = NormPrice(bPrice - sl);
   double bTP    = InpTPPts > 0 ? NormPrice(bPrice + Pts(InpTPPts)) : 0.0;
   double sPrice = NormPrice(tk.bid - off);
   double sSL    = NormPrice(sPrice + sl);
   double sTP    = InpTPPts > 0 ? NormPrice(sPrice - Pts(InpTPPts)) : 0.0;

   bool okB = g_trade.BuyStop(lot, bPrice, _Symbol, bSL, bTP, ORDER_TIME_GTC, 0, "NS_BuyStop") && ResultOk();
   if(!okB)
      Print("NS: Buy Stop не поставлен: ", g_trade.ResultRetcodeDescription());
   bool okS = false;
   if(okB)
   {
      okS = g_trade.SellStop(lot, sPrice, _Symbol, sSL, sTP, ORDER_TIME_GTC, 0, "NS_SellStop") && ResultOk();
      if(!okS)
         Print("NS: Sell Stop не поставлен: ", g_trade.ResultRetcodeDescription());
   }
   if(!okB || !okS)
   {
      DeleteAllPendings();   // одна из пары не встала - удаляем и вторую
      g_lastFlat = now;
      return;
   }
   g_placeTime = now;
   g_cycles++;
   g_chain = 0;             // новая пара - новая цепочка разворотов
}

//==================================================================
// ВЕДЕНИЕ ПОЗИЦИИ (раздел 3, пп. 6-8)
//==================================================================
void ManagePosition(const ulong ticket, const MqlTick &tk, const datetime now)
{
   if(!PositionSelectByTicket(ticket))
      return;
   long   type = PositionGetInteger(POSITION_TYPE);
   double open = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl   = PositionGetDouble(POSITION_SL);
   double tp   = PositionGetDouble(POSITION_TP);
   datetime opened = (datetime)PositionGetInteger(POSITION_TIME);

   if(InpMaxPosSec > 0 && now - opened >= InpMaxPosSec)
   {
      if(!g_trade.PositionClose(ticket))
         Print("NS: закрытие по времени не прошло: ", g_trade.ResultRetcodeDescription());
      return;
   }

   double lvl  = StopsLevelPrice();
   double cand = sl;

   if(type == POSITION_TYPE_BUY)
   {
      if(InpBEStartPts > 0 && tk.bid - open >= Pts(InpBEStartPts) && (sl == 0.0 || sl < open))
         cand = NormPrice(open);
      if(InpTrailOn)
      {
         double t = NormPrice(tk.bid - Pts(InpTrailDistPts));
         if(cand == 0.0 || t >= cand + Pts(InpTrailStepPts) - g_tick / 2.0)
            cand = (cand == 0.0) ? t : MathMax(cand, t);
      }
      if(cand > tk.bid - lvl)
         cand = NormPrice(tk.bid - lvl - g_tick);
      if(cand > 0.0 && (sl == 0.0 || cand > sl + g_tick / 2.0))
         ModifySL(ticket, cand, tp, now);
   }
   else
   {
      if(InpBEStartPts > 0 && open - tk.ask >= Pts(InpBEStartPts) && (sl == 0.0 || sl > open))
         cand = NormPrice(open);
      if(InpTrailOn)
      {
         double t = NormPrice(tk.ask + Pts(InpTrailDistPts));
         if(cand == 0.0 || t <= cand - Pts(InpTrailStepPts) + g_tick / 2.0)
            cand = (cand == 0.0) ? t : MathMin(cand, t);
      }
      if(cand > 0.0 && cand < tk.ask + lvl)
         cand = NormPrice(tk.ask + lvl + g_tick);
      if(cand > 0.0 && (sl == 0.0 || cand < sl - g_tick / 2.0))
         ModifySL(ticket, cand, tp, now);
   }
}

void ModifySL(const ulong ticket, const double sl, const double tp, const datetime now)
{
   if(g_trade.PositionModify(ticket, sl, tp) && ResultOk())
      return;
   if(now - g_lastModifyErr >= 10)   // не засоряем журнал
   {
      Print("NS: перенос стопа не прошёл: ", g_trade.ResultRetcodeDescription());
      g_lastModifyErr = now;
   }
}

// Лишние позиции (если на новостях сработали обе стороны) закрываем.
void CloseExtraPositions(const ulong keep)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0 || t == keep)
         continue;
      if(!IsMine((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL)))
         continue;
      if(!g_trade.PositionClose(t))
         Print("NS: не удалось закрыть лишнюю позицию #", t, ": ", g_trade.ResultRetcodeDescription());
   }
}

//==================================================================
// РАЗВОРОТ (раздел 3, «Разворот»)
//==================================================================
// Причина и направление закрывающей сделки позиции.
bool GetCloseInfo(const long posId, long &reason, bool &closedByBuyDeal)
{
   if(!HistorySelectByPosition(posId))
      return false;
   bool found = false;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0)
         continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY && entry != DEAL_ENTRY_INOUT)
         continue;
      reason = HistoryDealGetInteger(d, DEAL_REASON);
      closedByBuyDeal = HistoryDealGetInteger(d, DEAL_TYPE) == DEAL_TYPE_BUY;
      found = true;   // берём последнюю закрывающую сделку
   }
   return found;
}

void OpenReversal(const MqlTick &tk)
{
   double lot = NormLot(InpLot);
   if(!MarginOk(lot, tk))
   {
      g_revPending = false;
      g_chain = 0;
      return;
   }
   double lvl = StopsLevelPrice();
   double sl  = MathMax(Pts(InpSLPts), lvl + g_tick);
   bool ok;
   if(g_revBuy)
   {
      double s = NormPrice(tk.ask - sl);
      double t = InpTPPts > 0 ? NormPrice(tk.ask + Pts(InpTPPts)) : 0.0;
      ok = g_trade.Buy(lot, _Symbol, 0.0, s, t, "NS_Reverse") && ResultOk();
   }
   else
   {
      double s = NormPrice(tk.bid + sl);
      double t = InpTPPts > 0 ? NormPrice(tk.bid - Pts(InpTPPts)) : 0.0;
      ok = g_trade.Sell(lot, _Symbol, 0.0, s, t, "NS_Reverse") && ResultOk();
   }
   if(ok)
   {
      g_chain++;
      g_revPending = false;
      Print("NS: разворот ", g_chain, "/", InpMaxReversals, " - ", (g_revBuy ? "покупка" : "продажа"));
      return;
   }
   g_revTries++;
   Print("NS: разворот не открылся (попытка ", g_revTries, "): ", g_trade.ResultRetcodeDescription());
   if(g_revTries >= 3)
   {
      g_revPending = false;
      g_chain = 0;
   }
}

//==================================================================
// ГЛАВНЫЙ ЦИКЛ
//==================================================================
void Process()
{
   datetime now = TimeCurrent();
   NewDayCheck(now);
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk) || tk.bid <= 0.0 || tk.ask <= 0.0)
      return;

   ulong posTicket = 0;
   int nPos = CountPositions(posTicket);

   // Позиция исчезла - разбираем, почему закрылась.
   if(nPos == 0 && g_posId != 0)
   {
      g_closedId = g_posId;
      g_closedSeen = now;
      g_posId = 0;
      g_realizedDirty = true;
   }
   if(g_closedId != 0)
   {
      long reason = 0;
      bool byBuy = false;
      if(GetCloseInfo(g_closedId, reason, byBuy))
      {
         g_closedId = 0;
         g_lastFlat = now;
         g_realizedDirty = true;
         if(reason == DEAL_REASON_SL && InpReverseOn && g_chain < InpMaxReversals)
         {
            // закрыли продажу (сделка Buy) -> покупка; закрыли покупку (сделка Sell) -> продажа
            g_revPending = true;
            g_revBuy = byBuy;
            g_revTries = 0;
         }
         else
            g_chain = 0;
      }
      else if(now - g_closedSeen > 10)
         g_closedId = 0;   // история так и не пришла - не ждём дальше
      else
         return;           // ждём историю, чтобы не поставить пару вместо разворота
   }

   //--- есть позиция: OCO + сопровождение
   if(nPos > 0)
   {
      if(nPos > 1)
         CloseExtraPositions(posTicket);
      DeleteAllPendings();
      if(PositionSelectByTicket(posTicket))
         g_posId = PositionGetInteger(POSITION_IDENTIFIER);
      ManagePosition(posTicket, tk, now);
      DailyLossCheck();
      g_state = "позиция открыта, разворотов в цепочке: " + IntegerToString(g_chain);
      return;
   }

   //--- позиции нет
   if(DailyLossCheck())
   {
      g_state = "дневной лимит, ждём следующий день";
      return;
   }
   if(!TradingTime(now))
   {
      DeleteAllPendings();
      g_revPending = false;
      g_chain = 0;
      g_state = IsWeekend(now) ? "выходные" : "вне окна";
      return;
   }

   double spread = SpreadPts(tk);

   if(g_revPending)
   {
      if(spread > InpMaxSpreadPts)
      {
         Print("NS: цепочка разворотов прервана: спред ", DoubleToString(spread, 0), " п.");
         g_revPending = false;
         g_chain = 0;
      }
      else
      {
         OpenReversal(tk);
         return;
      }
   }

   int nB = 0, nS = 0;
   CountPendings(nB, nS);
   if(nB + nS > 0)
   {
      if(nB == 0 || nS == 0)
      {
         DeleteAllPendings();   // осталась одна сторона без позиции
         g_lastFlat = now;
      }
      else if(now - g_placeTime >= InpPendingLifeSec)
      {
         DeleteAllPendings();   // 20 сек без срабатывания - переставим от новой цены
         g_lastFlat = now;
      }
      g_state = "пара стоит";
      return;
   }

   if(now - g_lastFlat < InpCooldownSec)
   {
      g_state = "пауза";
      return;
   }
   if(InpMaxCycles > 0 && g_cycles >= InpMaxCycles)
   {
      g_state = "лимит постановок";
      return;
   }
   if(spread > InpMaxSpreadPts)
   {
      g_state = "спред " + DoubleToString(spread, 0) + " п. > " + IntegerToString(InpMaxSpreadPts);
      return;
   }
   PlacePair(tk, now);
   g_state = "пара поставлена";
}

void ShowStatus()
{
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE))
      return;
   datetime now = TimeCurrent();
   if(now == g_lastStatus)
      return;
   g_lastStatus = now;
   double limit = g_dayBalance * InpMaxDailyLossPct / 100.0;
   Comment("NewsStraddle XAU  |  ", g_state,
           "\nДень: ", DoubleToString(RealizedToday() + FloatingMine(), 2), " / лимит -", DoubleToString(limit, 2),
           "\nПостановок сегодня: ", g_cycles, "   Разворотов: ", g_chain, "/", InpMaxReversals,
           "\nРежим: ", (InpAlwaysOn ? "весь день по будням" : "окно новости"));
}

//==================================================================
// СОБЫТИЯ
//==================================================================
int OnInit()
{
   if(InpLot <= 0.0 || InpPtsSize <= 0.0 || InpSLPts <= 0 || InpOffsetPts <= 0 || InpTrailDistPts <= 0 ||
      InpTrailStepPts < 0 || InpPendingLifeSec <= 0 || InpCooldownSec < 0 || InpWindowMin <= 0 ||
      InpStartHour < 0 || InpStartHour > 23 || InpStartMin < 0 || InpStartMin > 59 || InpMaxReversals < 0)
   {
      Print("NS: неверные параметры");
      return INIT_PARAMETERS_INCORRECT;
   }
   g_pt     = InpPtsSize;
   g_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   g_tick   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(g_tick <= 0.0)
      g_tick = _Point;

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints((ulong)MathRound(InpSlippagePts * g_pt / _Point));
   g_trade.SetTypeFillingBySymbol(_Symbol);
   g_trade.LogLevel(LOG_LEVEL_ERRORS);

   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      Print("NS: внимание, символ ", _Symbol, " не похож на золото. Дистанции рассчитаны на XAUUSD.");
   if(_Period != PERIOD_M1)
      Print("NS: ТЗ предполагает график M1 (логика от таймфрейма не зависит).");

   // перезапуск с открытой позицией - подхватываем её
   ulong t = 0;
   if(CountPositions(t) > 0 && PositionSelectByTicket(t))
      g_posId = PositionGetInteger(POSITION_IDENTIFIER);

   Print("NS: старт. ", _Symbol, ", _Point=", DoubleToString(_Point, g_digits), ", пункт ТЗ=", DoubleToString(g_pt, 3),
         ", отступ ", DoubleToString(Pts(InpOffsetPts), 2), ", стоп ", DoubleToString(Pts(InpSLPts), 2), " в цене.");
   EventSetTimer(1);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   DeleteAllPendings();   // не оставляем стоп-ордера без присмотра
   Comment("");
}

void OnTick()
{
   Process();
   ShowStatus();
}

void OnTimer()
{
   Process();   // удаление пары по времени и без тиков
   ShowStatus();
}
//+------------------------------------------------------------------+
