// All amounts use the deposit currency. OrderCalcProfit applies the broker's
// contract size, symbol calculation mode and currency conversion.
input group "Trade management"
input ulong TradeMagicNumber=53;
input double DefaultRiskPercent=1.0;
input double DefaultDailyLossPercent=3.0;
input uint MaxDeviationPoints=10; // Initial slippage in points (editable in TM)
uint tmSlip=10;
input int DefaultMaxPositions=3;
input double DefaultMaxOpenRiskPercent=3.0;

int tmMaxPositions=3,tmCount=0;
double tmMaxOpen=3,tmOpenCash=0,tmBEAt=1;
bool tmBreakEven=false,tmOpenKnown=true;

enum TMMode { TM_MARKET, TM_PENDING, TM_STOP_LIMIT };
TMMode tmMode=TM_MARKET;
bool tmBuy=true,tmSLPoints=false,tmTPPoints=false;
double tmRisk=1,tmCap=3,tmEntry=0,tmTrigger=0,tmSL=0,tmTP=0;
double tmDailyNet=0,tmDailyLimit=0,tmVolume=0,tmAmount=0;
datetime tmDay=0;
bool tmHistoryOK=false;
string tmOrderName="",tmReason="";
MqlTradeRequest tmRequest={};
bool tmReview=false;
MqlTradeRequest tmApproved={};

double TMPrice(double p)
{
   double step=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(step<=0 || !MathIsValidNumber(p)) return 0;
   return NormalizeDouble(MathRound(p/step)*step,_Digits);
}

double TMMarket()
{
   MqlTick quote;
   if(!SymbolInfoTick(_Symbol,quote)) return 0;
   return tmBuy ? quote.ask : quote.bid;
}

double TMBase()
{
   return tmMode==TM_MARKET ? TMMarket() : tmEntry;
}

double TMLevel(bool stop,double base)
{
   double value=stop ? tmSL : tmTP;
   if(value<=0) return 0;
   if(stop ? tmSLPoints : tmTPPoints)
      value=base+(tmBuy!=stop ? 1 : -1)*value*_Point;
   return TMPrice(value);
}

// Count realized exits on this account regardless of symbol or magic.
// Attribute entry commission/fees to the volume actually closed. A partial
// exit must not charge the entire opening deal again on the next exit.
struct TMClosed
{
   long position;
   double volume;
};

bool TMReadDay()
{
   tmHistoryOK=false;
   datetime now=TimeCurrent();
   if(now<=0) return false;
   tmDay=now-now%86400;
   if(!HistorySelect(tmDay,now)) return false;
   double net=0;
   TMClosed exits[];
   int total=HistoryDealsTotal();
   for(int i=0;i<total;i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) return false;
      long type=HistoryDealGetInteger(deal,DEAL_TYPE);
      if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) continue;
      long entry=HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_IN) continue;
      net+=HistoryDealGetDouble(deal,DEAL_PROFIT)+HistoryDealGetDouble(deal,DEAL_SWAP)
          +HistoryDealGetDouble(deal,DEAL_COMMISSION)+HistoryDealGetDouble(deal,DEAL_FEE);
      long position=HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      int k=0;
      while(k<ArraySize(exits) && exits[k].position!=position) k++;
      if(k==ArraySize(exits))
      {
         if(ArrayResize(exits,k+1,32)<0) return false;
         exits[k].position=position;
         exits[k].volume=0;
      }
      exits[k].volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
   }
   for(int k=0;k<ArraySize(exits);k++)
   {
      if(!HistorySelectByPosition(exits[k].position)) return false;
      double fees=0,vol=0;
      for(int j=0;j<HistoryDealsTotal();j++)
      {
         ulong ticket=HistoryDealGetTicket(j);
         if(!ticket) return false;
         if(HistoryDealGetInteger(ticket,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
         vol+=HistoryDealGetDouble(ticket,DEAL_VOLUME);
         fees+=HistoryDealGetDouble(ticket,DEAL_COMMISSION)+HistoryDealGetDouble(ticket,DEAL_FEE);
      }
      if(vol>0) net+=fees*MathMin(1.0,exits[k].volume/vol);
   }
   tmDailyNet=net;
   tmHistoryOK=true;
   return true;
}

bool TMFail(string message)
{
   tmReason=message;
   return false;
}

double TMSize(double cash,double lossPerLot,double minimum,double maximum,double step)
{
   if(cash<=0 || lossPerLot<=0 || minimum<=0 || maximum<minimum || step<=0) return 0;
   double lots=NormalizeDouble(MathFloor(MathMin(maximum,cash/lossPerLot)/step+1e-10)*step,8);
   if(lots*lossPerLot>cash+1e-8) lots=NormalizeDouble(lots-step,8);
   return lots>=minimum && lots<=maximum ? lots : 0;
}

// Price drift since review and broker deviation share a single budget.
// Quotes are aligned to symbol points. Round their difference to remove
// floating point noise at the exact boundary, including zero tolerance.
bool TMSlipBudget(double reference,double quote,double point,uint allowed,ulong &remaining)
{
   if(point<=0 || reference<=0 || quote<=0) return false;
   ulong used=(ulong)MathRound(MathAbs(quote-reference)/point);
   if(used>allowed) return false;
   remaining=allowed-used;
   return true;
}

bool TMBuild()
{
   ZeroMemory(tmRequest);
   tmAmount=tmVolume=0;
   tmReason="";
   tmOrderName=tmBuy ? "Buy" : "Sell";
   double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   tmDailyLimit=MathMax(0,balance-tmDailyNet)*tmCap/100;
   if(!tmHistoryOK) return TMFail("Waiting for account history");
   if(balance<=0) return TMFail("No positive balance available");
   if(tmRisk<=0 || tmRisk>100 || tmCap<=0 || tmCap>100)
      return TMFail("Risk and daily limit must be > 0 to 100%");
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick) || tick.ask<=0 || tick.bid<=0) return TMFail("No valid price");
   double market=tmBuy ? tick.ask : tick.bid;
   double base=tmMode==TM_MARKET ? market : tmEntry;
   double sl=TMLevel(true,base),tp=TMLevel(false,base);
   double distance=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   double side=tmBuy ? 1 : -1;
   tmRequest.action=tmMode==TM_MARKET ? TRADE_ACTION_DEAL : TRADE_ACTION_PENDING;
   tmRequest.symbol=_Symbol;
   tmRequest.magic=TradeMagicNumber;
   tmRequest.deviation=tmSlip;
   tmRequest.price=base;
   tmRequest.sl=sl;
   tmRequest.tp=tp;
   tmRequest.type_time=ORDER_TIME_GTC;
   tmRequest.type_filling=ORDER_FILLING_RETURN;
   tmRequest.type=tmBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   tmRequest.comment="HxTradeHelper";
   double riskEntry=base;
   bool locked=tmReview && tmMode==TM_MARKET;
   if(tmMode==TM_MARKET)
   {
      if(locked && !TMSlipBudget(tmApproved.price,base,_Point,tmSlip,tmRequest.deviation))
         return TMFail("Outside slippage limit. Review again");
      // Reserve the adverse edge when sizing, even before Shift+T.
      riskEntry=NormalizeDouble(base+side*tmRequest.deviation*_Point,_Digits);
      if(riskEntry<=0) return TMFail("Check slippage in points");
      long fill=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
      if((fill & SYMBOL_FILLING_FOK)!=0) tmRequest.type_filling=ORDER_FILLING_FOK;
      else if((fill & SYMBOL_FILLING_IOC)!=0) tmRequest.type_filling=ORDER_FILLING_IOC;
   }
   else if(tmMode==TM_PENDING)
   {
      bool stop=(base-market)*side>0;
      tmOrderName+=stop ? " Stop" : " Limit";
      if(base<=0 || base==market || MathAbs(base-market)+1e-10<distance)
         return TMFail("Set pending entry away from market");
      if(tmBuy) tmRequest.type=stop ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_BUY_LIMIT;
      else tmRequest.type=stop ? ORDER_TYPE_SELL_STOP : ORDER_TYPE_SELL_LIMIT;
   }
   else
   {
      tmOrderName+=" Stop Limit";
      if(base<=0 || tmTrigger<=0 || (tmTrigger-market)*side<=0 ||
         (tmTrigger-market)*side+1e-10<distance || (tmTrigger-base)*side<0)
         return TMFail("Check stop trigger and limit entry");
      tmRequest.price=tmTrigger;
      tmRequest.stoplimit=base;
      tmRequest.type=tmBuy ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
   }
   double refPrice=tmMode==TM_MARKET ? (tmBuy ? tick.bid : tick.ask) : base;
   if(sl<=0 || (refPrice-sl)*side<=0 || (refPrice-sl)*side+1e-10<distance)
      return TMFail("Set a valid stop loss");
   double loss;
   ENUM_ORDER_TYPE direction=tmBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double minimum=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   if(minimum<=0 || !OrderCalcProfit(direction,_Symbol,minimum,riskEntry,sl,loss) || loss>=0)
      return TMFail("Cannot calculate stop risk");
   double cash=balance*tmRisk/100.0;
   tmVolume=locked ? tmApproved.volume : TMSize(cash,-loss/minimum,minimum,SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX),
                   SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP));
   if(tmVolume<=0) return TMFail("Minimum volume exceeds risk");
   if(!OrderCalcProfit(direction,_Symbol,tmVolume,riskEntry,sl,loss) || loss>=0 || -loss>cash+1e-6)
      return TMFail("Stop risk exceeds budget or is unavailable");
   tmAmount=-loss;
   tmRequest.volume=tmVolume;
   if(tmDailyLimit<=0 || tmDailyNet<=-tmDailyLimit+1e-8) return TMFail("Daily loss limit reached");
   if(tp<=0 || (tp-riskEntry)*side<=0 || (tp-refPrice)*side+1e-10<distance)
      return TMFail("Set a valid take profit");
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING && PositionSelect(_Symbol))
      return TMFail("Existing net position on this symbol");
   return true;
}

