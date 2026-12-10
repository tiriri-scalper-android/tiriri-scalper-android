
#property strict
#property version "1.00"
#property description "Tiriri Scalper - Multi Symbol M5 EA"

#include <Trade/Trade.mqh>

CTrade trade;

// ===== SETTINGS =====

input string InpSymbols =
"XAUUSD,EURUSD,GBPUSD,USDJPY,USDCHF";

input ENUM_TIMEFRAMES Timeframe = PERIOD_M5;

input double RiskPercent = 1.0;
input double StopATR = 1.5;
input double TargetATR = 3.0;

input int FastEMA = 9;
input int SlowEMA = 21;
input int RSIPeriod = 14;
input int ATRPeriod = 14;

input double DailyLossLimitPercent = 3.0;
input int MaxTotalPositions = 3;
input int MaxSpreadPoints = 0;

input ulong MagicNumber = 6122026;
input int ScanSeconds = 5;

// ===== MARKET DATA =====

struct MarketData
{
   string symbol;
   int fastHandle;
   int slowHandle;
   int rsiHandle;
   int atrHandle;
   datetime lastBar;
};

MarketData markets[];

double dayStartEquity = 0;
int currentDay = -1;

// ===== INITIALIZATION =====

int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(20);

   string symbols[];
   int count = StringSplit(InpSymbols, ',', symbols);

   if(count <= 0)
      return INIT_FAILED;

   ArrayResize(markets, count);

   for(int i = 0; i < count; i++)
   {
      StringTrimLeft(symbols[i]);
      StringTrimRight(symbols[i]);

      markets[i].symbol = symbols[i];

      if(!SymbolSelect(symbols[i], true))
      {
         Print("Cannot select symbol: ", symbols[i]);
         return INIT_FAILED;
      }

      markets[i].fastHandle =
         iMA(symbols[i], Timeframe, FastEMA, 0,
             MODE_EMA, PRICE_CLOSE);

      markets[i].slowHandle =
         iMA(symbols[i], Timeframe, SlowEMA, 0,
             MODE_EMA, PRICE_CLOSE);

      markets[i].rsiHandle =
         iRSI(symbols[i], Timeframe, RSIPeriod,
              PRICE_CLOSE);

      markets[i].atrHandle =
         iATR(symbols[i], Timeframe, ATRPeriod);

      if(markets[i].fastHandle == INVALID_HANDLE ||
         markets[i].slowHandle == INVALID_HANDLE ||
         markets[i].rsiHandle == INVALID_HANDLE ||
         markets[i].atrHandle == INVALID_HANDLE)
      {
         Print("Indicator initialization failed: ",
               symbols[i]);
         return INIT_FAILED;
      }

      markets[i].lastBar = 0;
   }

   UpdateDailyEquity();

   EventSetTimer(ScanSeconds);

   Print("Tiriri Scalper Robot initialized.");

   return INIT_SUCCEEDED;
}

// ===== SHUTDOWN =====

void OnDeinit(const int reason)
{
   EventKillTimer();

   for(int i = 0; i < ArraySize(markets); i++)
   {
      IndicatorRelease(markets[i].fastHandle);
      IndicatorRelease(markets[i].slowHandle);
      IndicatorRelease(markets[i].rsiHandle);
      IndicatorRelease(markets[i].atrHandle);
   }
}

// ===== DAILY PROTECTION =====

void UpdateDailyEquity()
{
   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);

   int today = now.year * 10000 +
               now.mon * 100 +
               now.day;

   if(today != currentDay)
   {
      currentDay = today;
      dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);

      Print("New trading day. Starting equity: ",
            dayStartEquity);
   }
}

bool DailyLossReached()
{
   UpdateDailyEquity();

   if(dayStartEquity <= 0)
      return true;

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);

   double lossPercent =
      (dayStartEquity - equity) /
      dayStartEquity * 100.0;

   return lossPercent >= DailyLossLimitPercent;
}

// ===== POSITION CONTROL =====

int CountPositions()
{
   int count = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);

      if(ticket == 0)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) ==
         (long)MagicNumber)
         count++;
   }

   return count;
}

bool HasSymbolPosition(string symbol)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);

      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) == symbol &&
         PositionGetInteger(POSITION_MAGIC) ==
         (long)MagicNumber)
         return true;
   }

   return false;
}

// ===== VOLUME CALCULATION =====

int VolumeDigits(double step)
{
   for(int d = 0; d <= 8; d++)
   {
      if(MathAbs(step - NormalizeDouble(step, d)) < 0.00000001)
         return d;
   }

   return 2;
}

double CalculateVolume(string symbol,
                       ENUM_ORDER_TYPE orderType,
                       double entry,
                       double stop)
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);

   double riskMoney = equity * RiskPercent / 100.0;

   double oneLotProfit = 0;

   if(!OrderCalcProfit(orderType, symbol, 1.0,
                       entry, stop, oneLotProfit))
      return 0;

   double oneLotLoss = MathAbs(oneLotProfit);

   if(oneLotLoss <= 0)
      return 0;

   double rawVolume = riskMoney / oneLotLoss;

   double minVolume =
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);

   double maxVolume =
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);

   double step =
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);

   if(step <= 0 || minVolume <= 0)
      return 0;

   // Never force the broker's minimum volume
   // if it exceeds the selected risk budget.

   double minimumRisk = oneLotLoss * minVolume;

   if(minimumRisk > riskMoney)
   {
      Print("Trade skipped: minimum lot exceeds risk budget: ",
            symbol);
      return 0;
   }

   double volume =
      MathFloor(rawVolume / step) * step;

   volume = MathMin(volume, maxVolume);

   if(volume < minVolume)
      return 0;

   return NormalizeDouble(volume, VolumeDigits(step));
}

// ===== TRADE SCANNER =====

void OnTimer()
{
   if(DailyLossReached())
   {
      Print("Daily loss limit reached. New trades disabled.");
      return;
   }

   if(CountPositions() >= MaxTotalPositions)
      return;

   for(int i = 0; i < ArraySize(markets); i++)
   {
      if(CountPositions() >= MaxTotalPositions)
         break;

      ScanMarket(i);
   }
}

// ===== MARKET ANALYSIS =====

void ScanMarket(int index)
{
   string symbol = markets[index].symbol;

   if(HasSymbolPosition(symbol))
      return;

   if(BarsCalculated(markets[index].fastHandle) < 30 ||
      BarsCalculated(markets[index].slowHandle) < 30 ||
      BarsCalculated(markets[index].rsiHandle) < 30 ||
      BarsCalculated(markets[index].atrHandle) < 30)
      return;

   datetime bar = iTime(symbol, Timeframe, 0);

   if(bar == 0 || bar == markets[index].lastBar)
      return;

   // Mark this candle as checked.
   markets[index].lastBar = bar;

   double fast[1], slow[1], rsi[1], atr[1];

   if(CopyBuffer(markets[index].fastHandle, 0, 1, 1, fast) != 1)
      return;

   if(CopyBuffer(markets[index].slowHandle, 0, 1, 1, slow) != 1)
      return;

   if(CopyBuffer(markets[index].rsiHandle, 0, 1, 1, rsi) != 1)
      return;

   if(CopyBuffer(markets[index].atrHandle, 0, 1, 1, atr) != 1)
      return;

   if(atr[0] <= 0)
      return;

   MqlTick tick;

   if(!SymbolInfoTick(symbol, tick))
      return;

   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);

   if(point <= 0)
      return;

   double spread = (tick.ask - tick.bid) / point;

   if(MaxSpreadPoints > 0 &&
      spread > MaxSpreadPoints)
      return;

   bool buySignal =
      fast[0] > slow[0] &&
      rsi[0] > 50 &&
      rsi[0] < 70;

   bool sellSignal =
      fast[0] < slow[0] &&
      rsi[0] < 50 &&
      rsi[0] > 30;

   if(buySignal)
      OpenTrade(symbol, ORDER_TYPE_BUY, tick, atr[0]);

   else if(sellSignal)
      OpenTrade(symbol, ORDER_TYPE_SELL, tick, atr[0]);
}

// ===== AUTOMATIC EXECUTION =====

void OpenTrade(string symbol,
               ENUM_ORDER_TYPE direction,
               MqlTick &tick,
               double atr)
{
   double entry, stop, target;

   double distance = atr * StopATR;
   double reward = atr * TargetATR;

   int digits =
      (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

   if(direction == ORDER_TYPE_BUY)
   {
      entry = tick.ask;
      stop = entry - distance;
      target = entry + reward;
   }
   else
   {
      entry = tick.bid;
      stop = entry + distance;
      target = entry - reward;
   }

   entry = NormalizeDouble(entry, digits);
   stop = NormalizeDouble(stop, digits);
   target = NormalizeDouble(target, digits);

   double minDistance =
      SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL) *
      SymbolInfoDouble(symbol, SYMBOL_POINT);

   if(MathAbs(entry - stop) < minDistance ||
      MathAbs(target - entry) < minDistance)
   {
      Print("Trade skipped: broker stop-distance rule: ", symbol);
      return;
   }

   double volume = CalculateVolume(
      symbol, direction, entry, stop);

   if(volume <= 0)
      return;

   trade.SetTypeFillingBySymbol(symbol);

   bool result = false;

   if(direction == ORDER_TYPE_BUY)
   {
      result = trade.Buy(
         volume, symbol, 0, stop, target,
         "Tiriri Scalper BUY");
   }
   else
   {
      result = trade.Sell(
         volume, symbol, 0, stop, target,
         "Tiriri Scalper SELL");
   }

   if(result)
   {
      Print("Trade request accepted: ", symbol,
            " Volume: ", volume,
            " SL: ", stop,
            " TP: ", target);
   }
   else
   {
      Print("Trade failed: ", symbol,
            " Retcode: ", trade.ResultRetcode(),
            " ", trade.ResultRetcodeDescription());
   }
}
