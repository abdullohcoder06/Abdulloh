#include "mql5_stub.h"
string _Symbol("GOLD#");
double g_testBal = 300.0;
datetime TimeCurrent(){ return datetime(); }
datetime TimeTradeServer(){ return datetime(); }
datetime TimeGMT(){ return datetime(); }
bool TimeToStruct(datetime, MqlDateTime &){ return bool(); }
datetime StructToTime(MqlDateTime &){ return datetime(); }
string TimeToString(datetime, int){ return string(); }
datetime StringToTime(const string &){ return datetime(); }
string DoubleToString(double x,int d){char b[64];snprintf(b,64,"%.*f",d,x);return string(b);}
string IntegerToString(long x,int,ushort){return string(std::to_string(x));}
int StringSplit(const string &, ushort, Arr<string> &){ return int(); }
int StringTrimLeft(string &){ return int(); }
int StringTrimRight(string &){ return int(); }
long StringToInteger(const string &){ return long(); }
double StringToDouble(const string &){ return double(); }
int StringReplace(string &, const string &, const string &){ return int(); }
int StringLen(const string &){ return int(); }
int StringToCharArray(const string &, Arr<uchar> &, int, int, uint){ return int(); }
int StringToCharArray(const string &, Arr<char> &, int, int, uint){ return int(); }
string CharArrayToString(const Arr<uchar> &, int, int, uint){ return string(); }
string CharToString(uchar){ return string(); }
double MathAbs(double x){return std::fabs(x);}
double MathMax(double a,double b){return a>b?a:b;}
double MathMin(double a,double b){return a<b?a:b;}
double MathRound(double x){return std::round(x);}
double MathFloor(double x){return std::floor(x);}
double NormalizeDouble(double x,int d){double p=std::pow(10.0,d);return std::round(x*p)/p;}
double SymbolInfoDouble(const string &, ENUM_SYMBOL_INFO_DOUBLE p){ switch(p){case SYMBOL_POINT:return 0.01;case SYMBOL_TRADE_TICK_SIZE:return 0.01;case SYMBOL_TRADE_TICK_VALUE:return 1.0;case SYMBOL_VOLUME_STEP:return 0.01;case SYMBOL_VOLUME_MIN:return 0.01;case SYMBOL_VOLUME_MAX:return 100;} return 0;}
long SymbolInfoInteger(const string &, ENUM_SYMBOL_INFO_INTEGER){ return long(); }
bool SymbolInfoTick(const string &, MqlTick &){ return bool(); }
bool SymbolInfoSessionTrade(const string &, ENUM_DAY_OF_WEEK, uint, datetime &, datetime &){ return bool(); }
double AccountInfoDouble(ENUM_ACCOUNT_INFO_DOUBLE){ return g_testBal; }
long AccountInfoInteger(ENUM_ACCOUNT_INFO_INTEGER){ return long(); }
int CopyRates(const string &, ENUM_TIMEFRAMES, int, int, Arr<MqlRates> &){ return int(); }
datetime iTime(const string &, ENUM_TIMEFRAMES, int){ return datetime(); }
int PeriodSeconds(ENUM_TIMEFRAMES t){switch(t){case PERIOD_M5:return 300;case PERIOD_M15:return 900;case PERIOD_H1:return 3600;case PERIOD_H4:return 14400;case PERIOD_D1:return 86400;case PERIOD_W1:return 604800;default:return 60;}}
int PositionsTotal(){ return int(); }
ulong PositionGetTicket(int){ return ulong(); }
string PositionGetString(ENUM_POSITION_PROPERTY_STRING){ return string(); }
long PositionGetInteger(ENUM_POSITION_PROPERTY_INTEGER){ return long(); }
double PositionGetDouble(ENUM_POSITION_PROPERTY_DOUBLE){ return double(); }
bool PositionSelectByTicket(ulong){ return bool(); }
bool HistorySelect(datetime, datetime){ return bool(); }
bool HistorySelectByPosition(long){ return bool(); }
int HistoryDealsTotal(){ return int(); }
ulong HistoryDealGetTicket(int){ return ulong(); }
long HistoryDealGetInteger(ulong, ENUM_DEAL_PROPERTY_INTEGER){ return long(); }
double HistoryDealGetDouble(ulong, ENUM_DEAL_PROPERTY_DOUBLE){ return double(); }
string HistoryDealGetString(ulong, ENUM_DEAL_PROPERTY_STRING){ return string(); }
bool HistoryDealSelect(ulong){ return bool(); }
datetime GlobalVariableSet(const string &, double){ return datetime(); }
double GlobalVariableGet(const string &){ return double(); }
bool GlobalVariableCheck(const string &){ return bool(); }
bool GlobalVariableDel(const string &){ return bool(); }
int FileOpen(const string &, int, short, uint){ return int(); }
void FileClose(int){  }
ulong FileSize(int){ return ulong(); }
bool FileSeek(int, long, ENUM_FILE_POSITION){ return bool(); }
bool FileIsEnding(int){ return bool(); }
string FileReadString(int, int){ return string(); }
uint FileWriteString(int, const string &, int){ return uint(); }
int GetLastError(){ return int(); }
void ResetLastError(){  }
int WebRequest(const string &, const string &, const string &, int, const Arr<char> &, Arr<char> &, string &){ return int(); }
int ObjectFind(long, const string &){ return int(); }
bool ObjectCreate(long, const string &, ENUM_OBJECT, int, datetime, double, datetime, double){ return bool(); }
bool ObjectSetInteger(long, const string &, ENUM_OBJECT_PROPERTY_INTEGER, long){ return bool(); }
bool ObjectSetString(long, const string &, ENUM_OBJECT_PROPERTY_STRING, const string &){ return bool(); }
int ObjectsDeleteAll(long, const string &, int, int){ return int(); }
void ChartRedraw(long){  }
bool EventSetTimer(int){ return bool(); }
void EventKillTimer(){  }
long MQLInfoInteger(ENUM_MQL_INFO_INTEGER){ return long(); }
int CalendarValueHistory(Arr<MqlCalendarValue> &, datetime, datetime, const string &, const string &){ return int(); }
bool CalendarEventById(ulong, MqlCalendarEvent &){ return bool(); }
