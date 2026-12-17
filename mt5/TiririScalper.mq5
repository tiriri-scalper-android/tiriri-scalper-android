//+------------------------------------------------------------------+
//| Tiriri Scalper - MT5 Expert Advisor                              |
//| Initial demo-only foundation                                    |
//+------------------------------------------------------------------+
#property strict
#property version "1.00"

#include <Trade/Trade.mqh>
CTrade trade;

input ENUM_TIMEFRAMES Timeframe = PERIOD_M5;
input double RiskPercent = 1.0;
input double StopLossATR = 1.5;
input double TakeProfitATR = 3.0;
input int MaxSpreadPoints = 80;
input int ADXMinimum = 18;
input ulong MagicNumber = 171217;

input bool EnableTrading = false;

int ema9Handle, ema21Handle, ema50Handle;
int rsiHandle, adxHandle, atrHandle;
datetime lastBarTime = 0;

int OnInit()
{
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) != ACCOUNT_TRADE_MODE_DEMO)
   {
      Print("TIRIRI: DEMO ACCOUNT REQUIRED. Trading disabled.");
      return INIT_FAILED;
   }

   ema9Handle  = iMA(_Symbol, Timeframe, 9, 0, MODE_EMA, PRICE_CLOSE);
   ema21Handle = iMA(_Symbol, Timeframe, 21, 0, MODE_EMA, PRICE_CLOSE);
   ema50Handle = iMA(_Symbol, Timeframe, 50, 0, MODE_EMA, PRICE_CLOSE);
   rsiHandle   = iRSI(_Symbol, Timeframe, 14, PRICE_CLOSE);
   adxHandle   = iADX(_Symbol, Timeframe, 14);
   atrHandle   = iATR(_Symbol, Timeframe, 14);

   if(ema9Handle == INVALID_HANDLE ||
      ema21Handle == INVALID_HANDLE ||
      ema50Handle == INVALID_HANDLE ||
      rsiHandle == INVALID_HANDLE ||
      adxHandle == INVALID_HANDLE ||
      atrHandle == INVALID_HANDLE)
   {
      Print("TIRIRI: Indicator initialization failed.");
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(MagicNumber);
   Print("TIRIRI SCALPER initialized on ", _Symbol);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   IndicatorRelease(ema9Handle);
   IndicatorRelease(ema21Handle);
   IndicatorRelease(ema50Handle);
   IndicatorRelease(rsiHandle);
   IndicatorRelease(adxHandle);
   IndicatorRelease(atrHandle);
}

double GetLotSize(double stopDistance)
{
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY)
                      * RiskPercent / 100.0;

   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(tickSize <= 0 || tickValue <= 0 || step <= 0)
      return 0;

   double lossPerLot = (stopDistance / tickSize) * tickValue;
   if(lossPerLot <= 0)
      return 0;

   double lots = riskMoney / lossPerLot;
   lots = MathFloor(lots / step) * step;

   if(lots < minLot)
      return 0;

   return MathMin(lots, maxLot);
}

void OnTick()
{
   if(!EnableTrading)
      return;

   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) != ACCOUNT_TRADE_MODE_DEMO)
      return;

   datetime currentBar = iTime(_Symbol, Timeframe, 0);
   if(currentBar == 0 || currentBar == lastBarTime)
      return;

   lastBarTime = currentBar;

   if(PositionSelect(_Symbol))
   {
      if((ulong)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         return;
   }

   double spread = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > MaxSpreadPoints)
   {
      Print("TIRIRI: WAIT - spread too high.");
      return;
   }

   double e9[], e21[], e50[], rsi[], adx[], atr[];
   ArraySetAsSeries(e9, true);
   ArraySetAsSeries(e21, true);
   ArraySetAsSeries(e50, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(adx, true);
   ArraySetAsSeries(atr, true);

   if(CopyBuffer(ema9Handle, 0, 0, 3, e9) < 3 ||
      CopyBuffer(ema21Handle, 0, 0, 3, e21) < 3 ||
      CopyBuffer(ema50Handle, 0, 0, 3, e50) < 3 ||
      CopyBuffer(rsiHandle, 0, 0, 3, rsi) < 3 ||
      CopyBuffer(adxHandle, 0, 0, 3, adx) < 3 ||
      CopyBuffer(atrHandle, 0, 0, 3, atr) < 3)
      return;

   MqlRates candle[];
   ArraySetAsSeries(candle, true);
   if(CopyRates(_Symbol, Timeframe, 0, 3, candle) < 3)
      return;

   double closePrice = candle[1].close;
   double stopDistance = atr[1] * StopLossATR;
   double takeDistance = atr[1] * TakeProfitATR;

   if(stopDistance <= 0 || takeDistance <= 0)
      return;

   bool bullish = e9[1] > e21[1] &&
                  closePrice > e50[1] &&
                  rsi[1] > 50 && rsi[1] < 70 &&
                  e21[1] > e21[2] &&
                  adx[1] >= ADXMinimum &&
                  candle[1].close > candle[1].open;

   bool bearish = e9[1] < e21[1] &&
                  closePrice < e50[1] &&
                  rsi[1] < 50 && rsi[1] > 30 &&
                  e21[1] < e21[2] &&
                  adx[1] >= ADXMinimum &&
                  candle[1].close < candle[1].open;

   if(bullish && bearish)
      return;

   double lots = GetLotSize(stopDistance);
   if(lots <= 0)
   {
      Print("TIRIRI: WAIT - calculated lot is below broker minimum.");
      return;
   }

   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(bullish)
   {
      double sl = NormalizeDouble(ask - stopDistance, digits);
      double tp = NormalizeDouble(ask + takeDistance, digits);
      trade.Buy(lots, _Symbol, 0, sl, tp, "Tiriri BUY");
   }
   else if(bearish)
   {
      double sl = NormalizeDouble(bid + stopDistance, digits);
      double tp = NormalizeDouble(bid - takeDistance, digits);
      trade.Sell(lots, _Symbol, 0, sl, tp, "Tiriri SELL");
   }
   else
   {
      Print("TIRIRI: WAIT - entry conditions not met.");
   }
}
