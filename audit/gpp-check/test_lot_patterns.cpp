// Численные тесты: таблица лота ТЗ р.2, пример ТЗ р.9, распознавание свечей ТЗ р.5
#include <cstdio>
#include "full_noinc.cpp"
extern double g_testBal;
static void mk(MqlRates &c, double o, double h, double l, double cl) { c.open = o; c.high = h; c.low = l; c.close = cl; c.time = 0; }
int main()
{
   printf("== Лот на $300, риск 2%% (ТЗ р.2). Ожидаю: 3->0.02, 5->0.01, 8->0.01, 12->0.01, 13->ПРОПУСК\n");
   double stops[] = {3, 5, 8, 12, 13};
   for(double st : stops)
   {
      double lot = 0, money = 0, pct = 0; string why;
      bool ok = CalcLot(2.0, false, st, lot, money, pct, why);
      printf("стоп %4.1f: %s лот %.2f риск $%.2f %.1f%% %s\n", st, ok ? "ОК" : "ПРОПУСК", lot, money, pct, why.s.c_str());
   }
   double lot, m, p; string w;
   g_testBal = 600;  CalcLot(2.0, false, 8, lot, m, p, w); printf("$600 стоп 8: лот %.2f (ожидаю 0.02)\n", lot);
   g_testBal = 1000; CalcLot(2.0, false, 8, lot, m, p, w); printf("$1000 стоп 8: лот %.2f (ожидаю 0.02-0.03)\n", lot);
   g_testBal = 300;
   bool ok = CalcLot(2.0, true, 12, lot, m, p, w);
   printf("минимальный лот, стоп 12: %s %.2f %.1f%% (ожидаю ОК 0.01 4.0%%)\n", ok ? "ОК" : "ПРОПУСК", lot, p);
   // ТЗ р.9: вход 3617.0, точка 2 = 3612.0, стоп 3611.0, LAL 3629.3 -> тейк 3629.0, RR 2.0, лот 0.01, риск $6, цель $12
   g_digits = 2; g_tickSize = 0.01;
   double entry = 3617.0, base = 3612.0, sl = base - MathMax(PT(InpStopBuffer), InpStopBufferSpread * 0.30);
   double tp = 3629.3 - PT(InpTPFrontRun);
   CalcLot(2.0, false, entry - sl, lot, m, p, w);
   printf("== Пример р.9: стоп %.2f (%.1f п.), тейк %.2f, RR %.2f, лот %.2f, риск $%.2f (%.1f%%), цель $%.2f\n",
          sl, entry - sl, tp, (tp - entry) / (entry - sl), lot, m, p, lot * 100 * (tp - entry));
   Arr<MqlRates> r; ArrayResize(r, 10);
   for(int k = 0; k < 10; k++) mk(r[k], 100, 101, 99, 100.5);
   mk(r[2], 102, 102.2, 99.8, 100); mk(r[1], 99.9, 102.6, 98.0, 102.5);
   printf("== Свеча [1] BUY: %s (ожидаю SFU №2)\n", FUName(FUType(r, 1, 1)).s.c_str());
   mk(r[2], 101, 101.2, 98, 100.5); mk(r[1], 99.2, 99.6, 97.5, 99.5);
   printf("== Свеча [1] BUY: %s (ожидаю SFU №1 (BIW))\n", FUName(FUType(r, 1, 1)).s.c_str());
   mk(r[2], 100, 101, 99.5, 100.6); mk(r[1], 100.3, 100.8, 99.2, 100.35);
   printf("== Doji по телу %d, Doji по ТЗ %d (ожидаю 1, 0: свеча сняла лой соседней - это AFU)\n", IsDoji(r[1]), IsTrueDoji(r, 1));
   mk(r[3], 100, 100.8, 99.5, 100.2); mk(r[2], 100.2, 100.3, 98.0, 98.1); mk(r[1], 98.0, 100.6, 96.8, 100.5);
   printf("== Negation: %d (ожидаю 2 = сильный)\n", NegationType(r, 1, 1));
   return 0;
}
