#include <..\Indicators\Hx\HxTradeHelper\EA\Positions.mqh>
// Count filled positions only. Risk is the loss from entry to the current
// SL, floored at zero per ticket. Profitable stops cannot subsidize risk.
bool TMExposure()
{
   tmOpenCash=0;
   tmCount=PositionsTotal();
   for(int i=0;i<tmCount;i++)
   {
      ulong ticket=PositionGetTicket(i);
      if(!ticket || !PositionSelectByTicket(ticket)) return false;
      string symbol=PositionGetString(POSITION_SYMBOL);
      double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      double vol=PositionGetDouble(POSITION_VOLUME);
      if(sl<=0 || entry<=0 || vol<=0) return false;
      bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
      if(buy ? sl>=entry : sl<=entry) continue;
      double pnl=0;
      if(!OrderCalcProfit(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,symbol,vol,entry,sl,pnl)) return false;
      tmOpenCash+=MathMax(0,-pnl);
   }
   return tmCount==PositionsTotal();
}

bool TMCapacity()
{
   if(tmMaxPositions<=0 || tmMaxOpen<=0 || tmMaxOpen>100) return TMFail("Check open position limits");
   if(tmCount>=tmMaxPositions) return TMFail("Max open positions reached");
   if(!tmOpenKnown) return TMFail("Unknown open risk - check all stops");
   if(tmOpenCash+tmAmount>AccountInfoDouble(ACCOUNT_BALANCE)*tmMaxOpen/100+1e-8)
      return TMFail("Combined open risk would exceed cap");
   if(tmBreakEven && (tmBEAt<1 || tmBEAt>100 || tmBEAt!=MathFloor(tmBEAt)))
      return TMFail("Enter a whole TPx from 1 to 100");
   return true;
}

bool TMValidate(bool refresh)
{
   if(refresh) TMReadDay();
   tmOpenKnown=TMExposure();
   if(!TMBuild() || !TMCapacity()) return false;
   if(!tmSaved) return TMFail("Settings not saved - orders blocked");
   if(!TMComplete()) return TMFail(ArraySize(tmItems)==0 ? "Add checklist items first" : "Complete every checklist item");
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) return TMFail("Terminal disconnected");
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) || !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return TMFail("Algo Trading is disabled");
   if(tmBreakEven)
   {
      double base=tmMode==TM_STOP_LIMIT ? tmRequest.stoplimit : tmRequest.price;
      if(MathAbs(tmRequest.tp-base)<=tmBEAt*MathAbs(base-tmRequest.sl)+1e-10)
         return TMFail("TP must be beyond break-even trigger");
      tmRequest.comment="HxTM BE="+IntegerToString((int)tmBEAt);
   }
   return true;
}

string TMMoney(double amount)
{
   string currency=AccountInfoString(ACCOUNT_CURRENCY);
   return (currency=="USD" ? "$" : currency+" ")+DoubleToString(amount,2);
}

string TMPriceText(double value)
{
   return value>0 ? DoubleToString(value,_Digits) : "";
}

string TMNum(double n)
{
   string s=DoubleToString(n,8);
   while(StringLen(s)>0 && StringSubstr(s,StringLen(s)-1)=="0") s=StringSubstr(s,0,StringLen(s)-1);
   if(StringLen(s)>0 && StringSubstr(s,StringLen(s)-1)==".") s=StringSubstr(s,0,StringLen(s)-1);
   return s;
}

bool TMPreflight()
{
   if(!TMValidate(true)) return false;
   MqlTradeCheckResult check={};
   if(!OrderCheck(tmRequest,check)) return TMFail("Order check: "+check.comment+" "+(string)check.retcode);
   return true;
}

double tmApprovedAmount=0;
long tmAccount=0;
ulong tmExpiry=0;

// Bind Enter only for a successful Shift+T review. MT5 normally intercepts
// Enter to open quick navigation. Restore the user's setting on every exit.
bool tmEnterArmed=false,tmRestoreNavigation=false;

void TMEndReview()
{
   TMCancelPosition();
   tmReview=false;
   tmEnterArmed=false;
   if(tmRestoreNavigation)
      ChartSetInteger(0,CHART_QUICK_NAVIGATION,true);
   tmRestoreNavigation=false;
}

void TMArmEnter()
{
   if(!tmReview) return;
   long enabled=0;
   if(!ChartGetInteger(0,CHART_QUICK_NAVIGATION,0,enabled)) return;
   if(enabled && !ChartSetInteger(0,CHART_QUICK_NAVIGATION,false)) return;
   tmRestoreNavigation=(enabled!=0);
   tmEnterArmed=true;
}

void TMExecute()
{
   if(tmEditing!="") { TMNote("Finish editing first"); return; }
   if(!TMComplete()) { TMNote(!tmSaved ? "Settings not saved" : "Complete the checklist first"); return; }
   if(!TMPreflight()) { TMNote(tmReason); return; }
   tmApproved=tmRequest;
   tmApprovedAmount=tmAmount;
   tmAccount=AccountInfoInteger(ACCOUNT_LOGIN);
   tmReview=true;
   tmExpiry=GetTickCount64()+30000;
}

void TMConfirm()
{
   if(!tmReview) return;
   if(GetTickCount64()>tmExpiry || tmAccount!=AccountInfoInteger(ACCOUNT_LOGIN) ||
      tmApproved.symbol!=_Symbol) { TMEndReview(); TMNote("Order review expired"); return; }
   // Retain the approved market size and quote through the final risk check.
   bool valid=TMPreflight();
   TMEndReview();
   if(!valid) { TMNote("Blocked: "+tmReason); return; }
   if(tmApproved.type!=tmRequest.type || tmApproved.volume!=tmRequest.volume ||
      tmApproved.comment!=tmRequest.comment || tmApproved.stoplimit!=tmRequest.stoplimit ||
      (tmMode!=TM_MARKET && (tmApproved.price!=tmRequest.price || tmAmount>tmApprovedAmount+0.01)))
   { TMNote("Price or risk changed. Review again"); return; }
   TMResetChecks();
   MqlTradeResult result={};
   bool sent=OrderSend(tmRequest,result);
   if(!sent || (result.retcode!=TRADE_RETCODE_DONE && result.retcode!=TRADE_RETCODE_PLACED &&
                result.retcode!=TRADE_RETCODE_DONE_PARTIAL))
      TMNote("Order response "+(string)result.retcode+" "+result.comment);
   else TMNote("Accepted #"+(string)result.order+" "+result.comment);
   tmHistoryOK=false;
}

double TMBreakPrice(bool buy,double entry,double initialSL,int multiple)
{
   double side=buy ? 1 : -1;
   double distance=(entry-initialSL)*side;
   if(initialSL<=0 || distance<=0 || multiple<1) return 0;
   return entry+side*distance*multiple;
}

// Opt-in travels with the original order, including a pending order. Read
// the initial stop from its opening deal, never from a later moved stop.
struct TMInitialRisk
{
   long id;
   double sl;
};
TMInitialRisk tmOriginal[];

double TMOriginalSL(long id)
{
   for(int k=0;k<ArraySize(tmOriginal);k++)
      if(tmOriginal[k].id==id) return tmOriginal[k].sl;
   if(!HistorySelectByPosition(id) || HistoryDealsTotal()<1) return 0;
   ulong first=HistoryDealGetTicket(0);
   if(!first || (ulong)HistoryDealGetInteger(first,DEAL_MAGIC)!=TradeMagicNumber ||
      HistoryDealGetInteger(first,DEAL_ENTRY)!=DEAL_ENTRY_IN) return 0;
   double initial=HistoryDealGetDouble(first,DEAL_SL);
   if(initial<=0) return 0;
   int n=ArraySize(tmOriginal);
   if(ArrayResize(tmOriginal,n+1,8)>0)
   {
      tmOriginal[n].id=id;
      tmOriginal[n].sl=initial;
   }
   return initial;
}

void TMManageStops()
{
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED) || !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      !TerminalInfoInteger(TERMINAL_CONNECTED)) return;
   static ulong retry=0;
   if(GetTickCount64()<retry) return;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(!ticket || PositionGetString(POSITION_SYMBOL)!=_Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=TradeMagicNumber) continue;
      string comment=PositionGetString(POSITION_COMMENT);
      if(StringFind(comment,"HxTM BE=")!=0) continue;
      int multiple=(int)StringToInteger(StringSubstr(comment,8));
      bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
      double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double stop=PositionGetDouble(POSITION_SL);
      if(stop>0 && (buy ? stop>=entry : stop<=entry)) continue;
      long id=PositionGetInteger(POSITION_IDENTIFIER);
      double trigger=TMBreakPrice(buy,entry,TMOriginalSL(id),multiple);
      MqlTick tick;
      if(trigger<=0 || !SymbolInfoTick(_Symbol,tick) || tick.bid<=0 || tick.ask<=0 ||
         (buy ? tick.bid<trigger : tick.ask>trigger)) continue;
      if(!PositionSelectByTicket(ticket) || PositionGetDouble(POSITION_PRICE_OPEN)!=entry ||
         PositionGetDouble(POSITION_SL)!=stop) continue;
      MqlTradeRequest modify={};
      modify.action=TRADE_ACTION_SLTP;
      modify.position=ticket;
      modify.symbol=_Symbol;
      modify.magic=TradeMagicNumber;
      modify.sl=TMPrice(entry);
      modify.tp=PositionGetDouble(POSITION_TP);
      MqlTradeResult result={};
      if(!OrderSend(modify,result) || result.retcode!=TRADE_RETCODE_DONE)
      {
         retry=GetTickCount64()+3000;
         Print("Hx break-even #",ticket," ",result.retcode," ",result.comment);
      }
      else Print("Hx break-even #",ticket," SL moved to ",modify.sl);
   }
}
