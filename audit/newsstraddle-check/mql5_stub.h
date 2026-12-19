// Заглушка MQL5 API для синтаксической проверки через g++ (не для исполнения)
#pragma once
#include <string>
#include <vector>
#include <deque>
#include <cmath>
#include <cfloat>
#include <climits>

typedef long long datetime;
typedef unsigned long ulong;
typedef unsigned int uint;
typedef unsigned char uchar;
typedef unsigned short ushort;
typedef unsigned int color;

struct string
{
   std::string s;
   string() {}
   string(const char *c) : s(c ? c : "") {}
   string(const std::string &x) : s(x) {}
   friend string operator+(const string &a, const string &b) { return string(a.s + b.s); }
   string &operator+=(const string &b) { s += b.s; return *this; }
   friend bool operator==(const string &a, const string &b) { return a.s == b.s; }
   friend bool operator!=(const string &a, const string &b) { return a.s != b.s; }
   friend bool operator<(const string &a, const string &b) { return a.s < b.s; }
};

template<typename T> struct Arr
{
   std::deque<T> v;
   T &operator[](long i) { return v[(size_t)i]; }
   const T &operator[](long i) const { return v[(size_t)i]; }
};
template<typename T> int ArraySize(const Arr<T> &a) { return (int)a.v.size(); }
template<typename T, size_t N> int ArraySize(const T (&)[N]) { return (int)N; }
template<typename T> int ArrayResize(Arr<T> &a, int n, int reserve = 0) { a.v.resize((size_t)n); return n; }
template<typename T> bool ArraySetAsSeries(Arr<T> &, bool) { return true; }

enum ENUM_TIMEFRAMES { PERIOD_CURRENT = 0, PERIOD_M1 = 1, PERIOD_M5 = 5, PERIOD_M15 = 15, PERIOD_M30 = 30, PERIOD_H1 = 16385,
                       PERIOD_H4 = 16388, PERIOD_D1 = 16408, PERIOD_W1 = 32769, PERIOD_MN1 = 49153 };
enum ENUM_DAY_OF_WEEK { SUNDAY, MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY };
enum ENUM_LINE_STYLE { STYLE_SOLID, STYLE_DASH, STYLE_DOT, STYLE_DASHDOT, STYLE_DASHDOTDOT };
enum ENUM_OBJECT { OBJ_LABEL, OBJ_RECTANGLE_LABEL, OBJ_TEXT, OBJ_TREND, OBJ_RECTANGLE };
enum ENUM_LOG_LEVELS { LOG_LEVEL_NO, LOG_LEVEL_ERRORS, LOG_LEVEL_ALL };
enum ENUM_INIT_RETCODE { INIT_SUCCEEDED = 0, INIT_FAILED = 1, INIT_PARAMETERS_INCORRECT = 2 };
enum ENUM_CALENDAR_EVENT_IMPORTANCE { CALENDAR_IMPORTANCE_NONE, CALENDAR_IMPORTANCE_LOW, CALENDAR_IMPORTANCE_MODERATE, CALENDAR_IMPORTANCE_HIGH };
enum ENUM_TRADE_TRANSACTION_TYPE { TRADE_TRANSACTION_ORDER_ADD, TRADE_TRANSACTION_DEAL_ADD };
enum ENUM_DEAL_ENTRY { DEAL_ENTRY_IN, DEAL_ENTRY_OUT, DEAL_ENTRY_INOUT, DEAL_ENTRY_OUT_BY };
enum ENUM_DEAL_TYPE { DEAL_TYPE_BUY, DEAL_TYPE_SELL, DEAL_TYPE_BALANCE };
enum ENUM_DEAL_REASON { DEAL_REASON_CLIENT, DEAL_REASON_MOBILE, DEAL_REASON_WEB, DEAL_REASON_EXPERT, DEAL_REASON_SL, DEAL_REASON_TP, DEAL_REASON_SO };
enum ENUM_DEAL_PROPERTY_INTEGER { DEAL_TYPE, DEAL_ENTRY, DEAL_TIME, DEAL_MAGIC, DEAL_REASON, DEAL_POSITION_ID };
enum ENUM_DEAL_PROPERTY_DOUBLE { DEAL_PROFIT, DEAL_SWAP, DEAL_COMMISSION, DEAL_FEE, DEAL_PRICE, DEAL_SL, DEAL_TP, DEAL_VOLUME };
enum ENUM_DEAL_PROPERTY_STRING { DEAL_SYMBOL, DEAL_COMMENT };
enum ENUM_POSITION_TYPE { POSITION_TYPE_BUY, POSITION_TYPE_SELL };
enum ENUM_POSITION_PROPERTY_INTEGER { POSITION_MAGIC, POSITION_IDENTIFIER, POSITION_TYPE, POSITION_TIME };
enum ENUM_POSITION_PROPERTY_DOUBLE { POSITION_PRICE_OPEN, POSITION_SL, POSITION_TP, POSITION_VOLUME, POSITION_PROFIT, POSITION_SWAP };
enum ENUM_POSITION_PROPERTY_STRING { POSITION_SYMBOL, POSITION_COMMENT };
enum ENUM_SYMBOL_INFO_DOUBLE { SYMBOL_POINT, SYMBOL_TRADE_TICK_SIZE, SYMBOL_TRADE_TICK_VALUE, SYMBOL_VOLUME_STEP, SYMBOL_VOLUME_MIN, SYMBOL_VOLUME_MAX };
enum ENUM_SYMBOL_INFO_INTEGER { SYMBOL_DIGITS, SYMBOL_TRADE_STOPS_LEVEL, SYMBOL_TRADE_FREEZE_LEVEL };
enum ENUM_ACCOUNT_INFO_DOUBLE { ACCOUNT_BALANCE, ACCOUNT_EQUITY, ACCOUNT_MARGIN_FREE };
enum ENUM_ACCOUNT_INFO_INTEGER { ACCOUNT_LOGIN };
enum ENUM_MQL_INFO_INTEGER { MQL_TESTER, MQL_VISUAL_MODE };
enum ENUM_OBJECT_PROPERTY_INTEGER { OBJPROP_CORNER, OBJPROP_XDISTANCE, OBJPROP_YDISTANCE, OBJPROP_FONTSIZE, OBJPROP_SELECTABLE, OBJPROP_HIDDEN,
   OBJPROP_COLOR, OBJPROP_XSIZE, OBJPROP_YSIZE, OBJPROP_BGCOLOR, OBJPROP_BORDER_TYPE, OBJPROP_BACK, OBJPROP_ANCHOR, OBJPROP_STYLE,
   OBJPROP_WIDTH, OBJPROP_RAY_RIGHT, OBJPROP_FILL };
enum ENUM_OBJECT_PROPERTY_STRING { OBJPROP_TEXT, OBJPROP_FONT, OBJPROP_TOOLTIP };
enum ENUM_BASE_CORNER { CORNER_LEFT_UPPER };
enum ENUM_BORDER_TYPE { BORDER_FLAT };
enum ENUM_ANCHOR_POINT { ANCHOR_UPPER, ANCHOR_LOWER, ANCHOR_LEFT_LOWER, ANCHOR_RIGHT_UPPER, ANCHOR_RIGHT_LOWER };
enum ENUM_FILE_POSITION { SEEK_SET_, SEEK_CUR_, SEEK_END_ };
#undef SEEK_END
#define SEEK_END SEEK_END_

const uint TRADE_RETCODE_DONE = 10009, TRADE_RETCODE_PLACED = 10008, TRADE_RETCODE_DONE_PARTIAL = 10010;
const int TIME_DATE = 1, TIME_MINUTES = 2, TIME_SECONDS = 4;
const int FILE_READ = 1, FILE_WRITE = 2, FILE_BIN = 4, FILE_CSV = 8, FILE_TXT = 16, FILE_ANSI = 32, FILE_UNICODE = 64, FILE_SHARE_READ = 128;
const int INVALID_HANDLE = -1;
const int WHOLE_ARRAY = -1;
const uint CP_ACP = 0, CP_UTF8 = 65001;
const color clrBlack = 0, clrWhite = 1, clrYellow = 2, clrOrange = 3, clrLime = 4, clrDeepSkyBlue = 5, clrHotPink = 6, clrGold = 7,
            clrTomato = 8, clrSilver = 9, clrDimGray = 10, clrSeaGreen = 11, clrFireBrick = 12, clrGoldenrod = 13, clrDodgerBlue = 14,
            clrViolet = 15;

struct MqlRates { datetime time; double open, high, low, close; long tick_volume; int spread; long real_volume; };
struct MqlTick { datetime time; double bid, ask, last; ulong volume; };
struct MqlDateTime { int year, mon, day, hour, min, sec, day_of_week, day_of_year; };
struct MqlCalendarValue { ulong id; ulong event_id; datetime time; };
struct MqlCalendarEvent { ulong id; ENUM_CALENDAR_EVENT_IMPORTANCE importance; };
struct MqlTradeTransaction { ulong deal; ulong order; ENUM_TRADE_TRANSACTION_TYPE type; };
struct MqlTradeRequest { ulong magic; };
struct MqlTradeResult { uint retcode; };

enum ENUM_ORDER_TYPE { ORDER_TYPE_BUY, ORDER_TYPE_SELL, ORDER_TYPE_BUY_LIMIT, ORDER_TYPE_SELL_LIMIT, ORDER_TYPE_BUY_STOP, ORDER_TYPE_SELL_STOP };
enum ENUM_ORDER_TYPE_TIME { ORDER_TIME_GTC, ORDER_TIME_DAY, ORDER_TIME_SPECIFIED };
enum ENUM_ORDER_PROPERTY_INTEGER { ORDER_MAGIC, ORDER_TYPE };
enum ENUM_ORDER_PROPERTY_STRING { ORDER_SYMBOL };
int OrdersTotal(); ulong OrderGetTicket(int); long OrderGetInteger(ENUM_ORDER_PROPERTY_INTEGER); string OrderGetString(ENUM_ORDER_PROPERTY_STRING);
bool OrderCalcMargin(ENUM_ORDER_TYPE, const string &, double, double, double &);
int StringFind(const string &, const string &, int = 0);
template<typename... A> void Comment(const A &...) {}
extern double _Point; extern ENUM_TIMEFRAMES _Period;
class CTrade
{
public:
   bool BuyStop(double, double, const string &, double, double, ENUM_ORDER_TYPE_TIME, datetime, const string &) { return true; }
   bool SellStop(double, double, const string &, double, double, ENUM_ORDER_TYPE_TIME, datetime, const string &) { return true; }
   bool OrderDelete(ulong) { return true; }
   bool Buy(double, const string &, double, double, double, const string &) { return true; }
   bool Sell(double, const string &, double, double, double, const string &) { return true; }
   bool PositionClose(ulong, ulong = ULONG_MAX) { return true; }
   bool PositionModify(ulong, double, double) { return true; }
   uint ResultRetcode() { return 0; }
   string ResultRetcodeDescription() { return ""; }
   void SetDeviationInPoints(ulong) {}
   void SetExpertMagicNumber(ulong) {}
   bool SetTypeFillingBySymbol(const string &) { return true; }
   void LogLevel(ENUM_LOG_LEVELS) {}
};

extern string _Symbol;
template<typename... A> void Print(const A &...) {}
template<typename... A> string StringFormat(const string &, const A &...) { return ""; }
datetime TimeCurrent();
datetime TimeTradeServer();
datetime TimeGMT();
bool TimeToStruct(datetime, MqlDateTime &);
datetime StructToTime(MqlDateTime &);
string TimeToString(datetime, int = TIME_DATE | TIME_MINUTES);
datetime StringToTime(const string &);
string DoubleToString(double, int = 8);
string IntegerToString(long, int = 0, ushort = ' ');
int StringSplit(const string &, ushort, Arr<string> &);
int StringTrimLeft(string &);
int StringTrimRight(string &);
long StringToInteger(const string &);
double StringToDouble(const string &);
int StringReplace(string &, const string &, const string &);
int StringLen(const string &);
int StringToCharArray(const string &, Arr<uchar> &, int = 0, int = -1, uint = CP_ACP);
int StringToCharArray(const string &, Arr<char> &, int = 0, int = -1, uint = CP_ACP);
string CharArrayToString(const Arr<uchar> &, int = 0, int = -1, uint = CP_ACP);
string CharToString(uchar);
template<typename E> string EnumToString(E) { return ""; }
double MathAbs(double);
double MathMax(double, double);
double MathMin(double, double);
double MathRound(double);
double MathFloor(double);
double NormalizeDouble(double, int);
double SymbolInfoDouble(const string &, ENUM_SYMBOL_INFO_DOUBLE);
long SymbolInfoInteger(const string &, ENUM_SYMBOL_INFO_INTEGER);
bool SymbolInfoTick(const string &, MqlTick &);
bool SymbolInfoSessionTrade(const string &, ENUM_DAY_OF_WEEK, uint, datetime &, datetime &);
double AccountInfoDouble(ENUM_ACCOUNT_INFO_DOUBLE);
long AccountInfoInteger(ENUM_ACCOUNT_INFO_INTEGER);
int CopyRates(const string &, ENUM_TIMEFRAMES, int, int, Arr<MqlRates> &);
datetime iTime(const string &, ENUM_TIMEFRAMES, int);
int PeriodSeconds(ENUM_TIMEFRAMES = PERIOD_CURRENT);
int PositionsTotal();
ulong PositionGetTicket(int);
string PositionGetString(ENUM_POSITION_PROPERTY_STRING);
long PositionGetInteger(ENUM_POSITION_PROPERTY_INTEGER);
double PositionGetDouble(ENUM_POSITION_PROPERTY_DOUBLE);
bool PositionSelectByTicket(ulong);
bool HistorySelect(datetime, datetime);
bool HistorySelectByPosition(long);
int HistoryDealsTotal();
ulong HistoryDealGetTicket(int);
long HistoryDealGetInteger(ulong, ENUM_DEAL_PROPERTY_INTEGER);
double HistoryDealGetDouble(ulong, ENUM_DEAL_PROPERTY_DOUBLE);
string HistoryDealGetString(ulong, ENUM_DEAL_PROPERTY_STRING);
bool HistoryDealSelect(ulong);
datetime GlobalVariableSet(const string &, double);
double GlobalVariableGet(const string &);
bool GlobalVariableCheck(const string &);
bool GlobalVariableDel(const string &);
int FileOpen(const string &, int, short = '\t', uint = CP_ACP);
void FileClose(int);
ulong FileSize(int);
bool FileSeek(int, long, ENUM_FILE_POSITION);
template<typename T> uint FileWriteArray(int, const Arr<T> &, int = 0, int = -1) { return 0; }
template<typename T, size_t N> uint FileWriteArray(int, const T (&)[N], int = 0, int = -1) { return 0; }
template<typename T> uint FileReadArray(int, Arr<T> &, int = 0, int = -1) { return 0; }
bool FileIsEnding(int);
string FileReadString(int, int = -1);
uint FileWriteString(int, const string &, int = -1);
int GetLastError();
void ResetLastError();
int WebRequest(const string &, const string &, const string &, int, const Arr<char> &, Arr<char> &, string &);
int ObjectFind(long, const string &);
bool ObjectCreate(long, const string &, ENUM_OBJECT, int, datetime, double, datetime = 0, double = 0);
bool ObjectSetInteger(long, const string &, ENUM_OBJECT_PROPERTY_INTEGER, long);
bool ObjectSetString(long, const string &, ENUM_OBJECT_PROPERTY_STRING, const string &);
int ObjectsDeleteAll(long, const string &, int = -1, int = -1);
void ChartRedraw(long = 0);
bool EventSetTimer(int);
void EventKillTimer();
long MQLInfoInteger(ENUM_MQL_INFO_INTEGER);
int CalendarValueHistory(Arr<MqlCalendarValue> &, datetime, datetime = 0, const string & = string(), const string & = string());
bool CalendarEventById(ulong, MqlCalendarEvent &);
