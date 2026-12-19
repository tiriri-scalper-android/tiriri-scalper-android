
//+------------------------------------------------------------------+
//| TIRIRI SCALPER - MT5 DEMO EXPERT ADVISOR                          |
//+------------------------------------------------------------------+
#property strict
#property version "1.10"

input ENUM_TIMEFRAMES Timeframe = PERIOD_M5;
input double RiskPercent = 1.0;
input double StopLossATR = 1.5;
input double TakeProfitATR = 3.0;
input int MaxSpreadPoints = 80;
input int ADXMinimum = 18;
input ulong MagicNumber = 171217;
input bool EnableTrading = false;

int ema9Handle = INVALID_HANDLE;
int ema21Handle = INVALID_HANDLE;
int ema50Handle = INVALID_HANDLE;
int rsiHandle = INVALID_HANDLE;
int adxHandle = INVALID_HANDLE;
int atrHandle = INVALID_HANDLE;

datetime lastBarTime = 0;

int OnInit()
{
   if(EnableTrading &&
      AccountInfoInteger(ACCOUNT_TRADE_MODE) != ACCOUNT_TRADE_MODE_DEMO)
   {
      Print("TIRIRI: DEMO ACCOUNT REQUIRED.");
      return INIT_FAILED;
   }

   ema9Handle = iMA(_Symbol,Timeframe,9,0,MODE_EMA,PRICE_CLOSE);
   ema21Handle = iMA(_Symbol,Timeframe,21,0,MODE_EMA,PRICE_CLOSE);
   ema50Handle = iMA(_Symbol,Timeframe,50,0,MODE_EMA,PRICE_CLOSE);
   rsiHandle = iRSI(_Symbol,Timeframe,14,PRICE_CLOSE);
   adxHandle = iADX(_Symbol,Timeframe,14);
   atrHandle = iATR(_Symbol,Timeframe,14);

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

   Print("TIRIRI SCALPER initialized on ",_Symbol);
   Print("Trading enabled: ",EnableTrading);

   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(ema9Handle != INVALID_HANDLE) IndicatorRelease(ema9Handle);
   if(ema21Handle != INVALID_HANDLE) IndicatorRelease(ema21Handle);
   if(ema50Handle != INVALID_HANDLE) IndicatorRelease(ema50Handle);
   if(rsiHandle != INVALID_HANDLE) IndicatorRelease(rsiHandle);
   if(adxHandle != INVALID_HANDLE) IndicatorRelease(adxHandle);
   if(atrHandle != INVALID_HANDLE) IndicatorRelease(atrHandle);
}

double GetLotSize(double entry,double stopLoss,ENUM_ORDER_TYPE type)
{
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY)
                      * RiskPercent / 100.0;

   double lossForOneLot = 0;

   if(!OrderCalcProfit(type,_Symbol,1.0,entry,stopLoss,lossForOneLot))
      return 0;

   lossForOneLot = MathAbs(lossForOneLot);

   if(lossForOneLot <= 0)
      return 0;

   double minLot = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);

   if(step <= 0)
      return 0;

   double lots = riskMoney / lossForOneLot;
   lots = MathFloor(lots / step) * step;

   if(lots < minLot)
      return 0;

   int digits = 0;
   double checkStep = step;

   while(checkStep < 1.0 && digits < 8)
   {
      checkStep *= 10.0;
      digits++;
   }

   lots = NormalizeDouble(lots,digits);

   return MathMin(lots,maxLot);
}

bool SendTrade(ENUM_ORDER_TYPE type,double lots,double sl,double tp)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   double price = (type == ORDER_TYPE_BUY)
                  ? SymbolInfoDouble(_Symbol,SYMBOL_ASK)
                  : SymbolInfoDouble(_Symbol,SYMBOL_BID);

   if(price <= 0)
      return false;

   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = lots;
   request.type = type;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = 20;
   request.magic = MagicNumber;
   request.comment = "Tiriri Scalper";

   long filling = SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);

   if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      request.type_filling = ORDER_FILLING_FOK;
   else if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      request.type_filling = ORDER_FILLING_IOC;
   else
      request.type_filling = ORDER_FILLING_RETURN;

   request.type_time = ORDER_TIME_GTC;

   ResetLastError();

   if(!OrderSend(request,result))
   {
      Print("TIRIRI: OrderSend failed. Error: ",GetLastError());
      return false;
   }

   Print("TIRIRI trade result: ",result.retcode,
         " | ",result.comment);

   return (result.retcode == TRADE_RETCODE_DONE ||
           result.retcode == TRADE_RETCODE_DONE_PARTIAL ||
           result.retcode == TRADE_RETCODE_PLACED);
}

void OnTick()
{
   if(!EnableTrading)
      return;

   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) != ACCOUNT_TRADE_MODE_DEMO)
      return;

   datetime currentBar = iTime(_Symbol,Timeframe,0);

   if(currentBar == 0 || currentBar == lastBarTime)
      return;

   if(PositionSelect(_Symbol))
      return;

   double spread = (double)SymbolInfoInteger(_Symbol,SYMBOL_SPREAD);

   if(spread > MaxSpreadPoints)
   {
      Print("TIRIRI: WAIT - spread too high.");
      return;
   }

   double e9[],e21[],e50[],rsi[],adx[],atr[];

   ArraySetAsSeries(e9,true);
   ArraySetAsSeries(e21,true);
   ArraySetAsSeries(e50,true);
   ArraySetAsSeries(rsi,true);
   ArraySetAsSeries(adx,true);
   ArraySetAsSeries(atr,true);

   if(CopyBuffer(ema9Handle,0,0,3,e9) < 3 ||
      CopyBuffer(ema21Handle,0,0,3,e21) < 3 ||
      CopyBuffer(ema50Handle,0,0,3,e50) < 3 ||
      CopyBuffer(rsiHandle,0,0,3,rsi) < 3 ||
      CopyBuffer(adxHandle,0,0,3,adx) < 3 ||
      CopyBuffer(atrHandle,0,0,3,atr) < 3)
      return;

   MqlRates candle[];
   ArraySetAsSeries(candle,true);

   if(CopyRates(_Symbol,Timeframe,0,3,candle) < 3)
      return;

   lastBarTime = currentBar;

   double closePrice = candle[1].close;
   double stopDistance = atr[1] * StopLossATR;
   double takeDistance = atr[1] * TakeProfitATR;

   if(stopDistance <= 0 || takeDistance <= 0)
      return;

   double minimumStop =
      (double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)
      * _Point;

   if(stopDistance < minimumStop || takeDistance < minimumStop)
   {
      Print("TIRIRI: WAIT - broker stop distance restriction.");
      return;
   }

   bool bullish =
      e9[1] > e21[1] &&
      closePrice > e50[1] &&
      rsi[1] > 50 && rsi[1] < 70 &&
      e21[1] > e21[2] &&
      adx[1] >= ADXMinimum &&
      candle[1].close > candle[1].open;

   bool bearish =
      e9[1] < e21[1] &&
      closePrice < e50[1] &&
      rsi[1] < 50 && rsi[1] > 30 &&
      e21[1] < e21[2] &&
      adx[1] >= ADXMinimum &&
      candle[1].close < candle[1].open;

   if(!bullish && !bearish)
   {
      Print("TIRIRI: WAIT - entry conditions not met.");
      return;
   }

   int digits = (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);

   double ask = SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol,SYMBOL_BID);

   ENUM_ORDER_TYPE orderType =
      bullish ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;

   double entry = bullish ? ask : bid;

   double sl = bullish
      ? NormalizeDouble(entry-stopDistance,digits)
      : NormalizeDouble(entry+stopDistance,digits);

   double tp = bullish
      ? NormalizeDouble(entry+takeDistance,digits)
      : NormalizeDouble(entry-takeDistance,digits);

   double lots = GetLotSize(entry,sl,orderType);

   if(lots <= 0)
   {
      Print("TIRIRI: WAIT - calculated lot below broker minimum.");
      return;
   }

   SendTrade(orderType,lots,sl,tp);
}
