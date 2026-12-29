// Manual management is ticket-specific and independent of new-order checks.
struct TMPosition
{
   ulong ticket;
   long account;
   bool buy;
   double volume,entry,sl,tp;
};

TMPosition tmSelected={},tmPinned={};
bool tmClosingHalf=false;
ulong tmPositionExpiry=0;
double tmCloseLots=0;

void TMCancelPosition()
{
   tmPositionExpiry=0;
   tmCloseLots=0;
}

bool TMReadPosition(ulong ticket,TMPosition &p)
{
   if(!ticket || !PositionSelectByTicket(ticket) ||
      PositionGetString(POSITION_SYMBOL)!=_Symbol ||
      (ulong)PositionGetInteger(POSITION_MAGIC)!=TradeMagicNumber) return false;
   p.ticket=ticket;
   p.account=AccountInfoInteger(ACCOUNT_LOGIN);
   p.buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
   p.volume=PositionGetDouble(POSITION_VOLUME);
   p.entry=PositionGetDouble(POSITION_PRICE_OPEN);
   p.sl=PositionGetDouble(POSITION_SL);
   p.tp=PositionGetDouble(POSITION_TP);
   return p.volume>0 && p.entry>0;
}

// Keep the selection stable when the broker changes the enumeration order.
void TMSelectPosition(bool next=false)
{
   if(tmPositionExpiry) return;
   if(!next && TMReadPosition(tmSelected.ticket,tmSelected)) return;
   ulong first=0,after=0;
   TMPosition p;
   for(int i=0;i<PositionsTotal();i++)
   {
      ulong ticket=PositionGetTicket(i);
      if(!TMReadPosition(ticket,p)) continue;
      if(!first || ticket<first) first=ticket;
      if(ticket>tmSelected.ticket && (!after || ticket<after)) after=ticket;
   }
   if(!TMReadPosition(after ? after : first,tmSelected)) ZeroMemory(tmSelected);
}

double TMHalfLots(double volume,double minimum,double step,double maximum)
{
   if(step<=0 || minimum<=0 || volume<2*minimum-1e-9) return 0;
   double lots=NormalizeDouble(MathFloor(volume/(2*step)+1e-9)*step,8);
   double remainder=NormalizeDouble(volume-lots,8);
   if(lots<minimum || lots>maximum || remainder<minimum ||
      MathAbs(remainder-MathRound(remainder/step)*step)>1e-9) return 0;
   return lots;
}

bool TMSamePosition(const TMPosition &a,const TMPosition &b)
{
   return a.ticket==b.ticket && a.account==b.account && a.buy==b.buy &&
          a.volume==b.volume && a.entry==b.entry && a.sl==b.sl && a.tp==b.tp;
}

bool TMCanFree(const TMPosition &p,double bid,double ask,double gap)
{
   if(bid<=0 || ask<=0) return false;
   if(p.sl>0 && (p.buy ? p.sl>=p.entry : p.sl<=p.entry)) return false;
   double gain=p.buy ? bid-p.entry : p.entry-ask;
   return gain>0 && gain+1e-10>=gap;
}

bool TMPositionRequest(const TMPosition &p,MqlTradeRequest &req)
{
   ZeroMemory(req);
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick) || tick.bid<=0 || tick.ask<=0)
      return TMFail("Waiting for a valid quote");
   req.symbol=_Symbol;
   req.position=p.ticket;
   req.magic=TradeMagicNumber;
   if(!tmClosingHalf)
   {
      double gap=MathMax(SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),
                         SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL))*_Point;
      if(!TMCanFree(p,tick.bid,tick.ask,gap))
         return TMFail("SL already protected or too close to entry");
      req.action=TRADE_ACTION_SLTP;
      req.sl=TMPrice(p.entry);
      req.tp=p.tp;
      if(req.sl<=0 || MathAbs(req.sl-p.entry)>_Point*1e-6)
         return TMFail("Entry is off the broker's price grid");
      return true;
   }

   req.volume=TMHalfLots(p.volume,SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN),
                         SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP),SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX));
   if(req.volume<=0) return TMFail("Cannot split this volume at broker lot step");
   req.action=TRADE_ACTION_DEAL;
   req.type=p.buy ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   req.price=p.buy ? tick.bid : tick.ask;
   req.deviation=tmSlip;
   req.comment="HxTM half close";
   long fill=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   if((fill & SYMBOL_FILLING_FOK)!=0) req.type_filling=ORDER_FILLING_FOK;
   else if((fill & SYMBOL_FILLING_IOC)!=0) req.type_filling=ORDER_FILLING_IOC;
   else req.type_filling=ORDER_FILLING_FOK;
   return true;
}

void TMPreparePosition(bool half)
{
   TMCancelPosition();
   if(!TMReadPosition(tmSelected.ticket,tmPinned) || !TMSamePosition(tmPinned,tmSelected))
   {
      TMNote("Select an open position for this EA");
      return;
   }
   tmClosingHalf=half;
   MqlTradeRequest req={};
   if(!TMPositionRequest(tmPinned,req)) { TMNote(tmReason); return; }
   tmCloseLots=req.volume;
   tmPositionExpiry=GetTickCount64()+15000;
}

void TMConfirmPosition()
{
   ulong expiry=tmPositionExpiry;
   double lots=tmCloseLots;
   TMCancelPosition();
   if(!expiry || GetTickCount64()>expiry) { TMNote("Position review expired"); return; }
   TMPosition current;
   if(!TMReadPosition(tmPinned.ticket,current) || !TMSamePosition(current,tmPinned))
   { TMNote("Position changed. Review again"); return; }
   MqlTradeRequest req={};
   if(!TMPositionRequest(current,req)) { TMNote(tmReason); return; }
   if(req.volume!=lots) { TMNote("Volume changed. Review again"); return; }
   MqlTradeCheckResult check={};
   if(!OrderCheck(req,check)) { TMNote("Blocked: "+check.comment); return; }
   if(!TMReadPosition(req.position,current) || !TMSamePosition(current,tmPinned))
   { TMNote("Position changed. Review again"); return; }
   MqlTradeResult result={};
   bool sent=OrderSend(req,result);
   if(sent && result.retcode==TRADE_RETCODE_DONE)
      TMNote(tmClosingHalf ? "Closed "+TMNum(result.volume)+" lots" : "Stop moved to entry");
   else if(sent && result.retcode==TRADE_RETCODE_DONE_PARTIAL)
      TMNote("Partial fill: "+TMNum(result.volume)+" lots");
   else TMNote("Broker "+(string)result.retcode+" "+result.comment);
}
