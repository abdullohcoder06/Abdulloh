// Численные тесты HCS по шагам ТЗ р.8 «HCS пошагово»
#include <cstdio>
#include "full_noinc.cpp"
static void mk(MqlRates &c, double o, double h, double l, double cl) { c.open = o; c.high = h; c.low = l; c.close = cl; c.time = 0; }
static void base(Arr<MqlRates> &r)
{
   for(int k = 0; k < 14; k++) mk(r[k], 106, 107, 105, 106.5);
   mk(r[9], 105, 106, 104, 104.5);
   mk(r[8], 104.5, 104.8, 103, 103.2);
   mk(r[7], 103.2, 104.3, 101, 104);      // FU №1 (AFU №3), FU-зона 101..103.2
   mk(r[6], 104, 105.0, 103.8, 104.9);
   mk(r[5], 104.9, 106.0, 104.7, 105.8);  // шаг 2: ушла вверх на ширину FU-зоны (выше 105.4)
   mk(r[4], 105.8, 105.9, 104.0, 104.2);
   mk(r[3], 104.2, 104.3, 102.9, 103.1);
   mk(r[2], 103.1, 103.3, 102.5, 102.7);
   mk(r[1], 102.7, 103.8, 101.5, 103.6);  // шаги 3-4: FU №2 в FU-зоне №1
}
int main()
{
   Arr<MqlRates> r; ArrayResize(r, 14);
   int first; double ext;
   base(r);
   int c = HCSSeries(r, 1, 1, HCSGap(PERIOD_M5), first, ext);
   printf("HCS %d, FU №1 = [%d], стоп-база %.2f (ожидаю 1, [7], 101.00)\n", c, first, ext);
   base(r); mk(r[5], 104.9, 105.2, 104.7, 105.0); mk(r[4], 105.0, 105.3, 104.0, 104.2);
   printf("Не ушла на ширину зоны: HCS %d (ожидаю 0)\n", HCSSeries(r, 1, 1, HCSGap(PERIOD_M5), first, ext));
   base(r); mk(r[3], 104.2, 104.3, 100.5, 100.8);
   printf("Закрытие ниже лоя FU №1: HCS %d (ожидаю 0)\n", HCSSeries(r, 1, 1, HCSGap(PERIOD_M5), first, ext));
   base(r);
   printf("Лимит 4 свечи между FU (а их 6): HCS %d (ожидаю 0)\n", HCSSeries(r, 1, 1, 4, first, ext));
   printf("HCSGap M5=%d M15=%d H1=%d (ожидаю 48, 16, 48)\n", HCSGap(PERIOD_M5), HCSGap(PERIOD_M15), HCSGap(PERIOD_H1));
   return 0;
}
