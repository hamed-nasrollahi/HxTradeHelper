void TMToggleWindow()
{
   bool minimize=!AppWindow.IsMinimized();
   ObjectSetInteger(0,AppWindow.Name()+"MinMax",OBJPROP_STATE,minimize);
   if(minimize) { TMEndReview(); AppWindow.Minimize(); }
   else
   {
      AppWindow.Maximize();
      ApplyTabVisibility();
   }
   TMLayout();
   ChartRedraw();
}

void TMSwitchMode()
{
   double base=TMBase();
   tmMode=(TMMode)(((int)tmMode+1)%3);
   if(tmMode==TM_PENDING && tmEntry<=0) tmEntry=base;
   if(tmMode==TM_STOP_LIMIT && tmTrigger<=0) tmTrigger=tmEntry;
   tmLines=true;
   TMResetChecks();
}

void TMPointMode(bool stop)
{
   double base=TMBase(),level=TMLevel(stop,base);
   bool points=stop ? tmSLPoints : tmTPPoints;
   double v=points ? level : (level>0 ? MathRound(MathAbs(base-level)/_Point) : 0);
   if(stop) { tmSLPoints=!points; tmSL=v; }
   else { tmTPPoints=!points; tmTP=v; }
   TMResetChecks();
}

// Only an explicit SL edit can infer direction. A passing quote must never
// reverse a plan. Re-read the entry after switching between ask and bid.
void TMSetStopPrice(double price)
{
   double base=TMBase();
   if(price>0 && base>0 && (tmBuy ? price>base : price<base))
   {
      TMChangeSide();
      base=TMBase();
   }
   double distance=(tmBuy ? base-price : price-base);
   if(base<=0 || distance<=0) tmSLPoints=false;
   tmSL=tmSLPoints ? MathRound(distance/_Point) : price;
}

void TMPlace(string id,double price)
{
   price=TMPrice(price);
   if(price<=0) return;
   if(id=="Entry")
   {
      if(tmMode==TM_MARKET) tmMode=TM_PENDING;
      tmEntry=price;
   }
   if(id=="Trigger") tmTrigger=price;
   if(id=="SL") TMSetStopPrice(price);
   if(id=="TP")
   {
      double delta=(price-TMBase())*(tmBuy ? 1 : -1);
      if(delta<=0) tmTPPoints=false;
      tmTP=tmTPPoints ? MathRound(delta/_Point) : price;
   }
   tmLines=true;
   TMResetChecks();
}

double TMNumber(string text)
{
   StringTrimLeft(text);
   StringTrimRight(text);
   StringReplace(text,",",".");
   bool dot=false;
   for(int i=0;i<StringLen(text);i++)
   {
      ushort c=StringGetCharacter(text,i);
      if(c=='.' && !dot) dot=true;
      else if(c<'0' || c>'9') return 0;
   }
   double v=StringToDouble(text);
   return MathIsValidNumber(v) && v>0 ? v : 0;
}

void TMEndEdit(string id)
{
   string value=ObjectGetString(0,ui+id,OBJPROP_TEXT);
   tmEditing="";
   TMEndReview();
   if(id=="Draft") { tmDraft=value; return; }
   double v=TMNumber(value);
   TMResetChecks();
   if(id=="SL")
   {
      if(tmSLPoints) tmSL=MathRound(v);
      else TMSetStopPrice(TMPrice(v));
   }
   else if(id=="TP") tmTP=tmTPPoints ? MathRound(v) : TMPrice(v);
   else if(id=="Entry" && tmMode!=TM_MARKET) tmEntry=TMPrice(v);
   else if(id=="Trigger" && tmMode==TM_STOP_LIMIT) tmTrigger=TMPrice(v);
   else if(id=="Mult") tmBEAt=v;
   else if(id=="Slip" || id=="Risk" || id=="Cap" || id=="Open" || id=="Max")
   {
      if(id=="Slip")
      {
         StringTrimLeft(value);
         StringTrimRight(value);
         bool digits=StringLen(value)>0 && StringLen(value)<=10;
         for(int i=0;i<StringLen(value) && digits;i++)
         {
            ushort c=StringGetCharacter(value,i);
            if(c<'0' || c>'9') digits=false;
         }
         if(!digits || v>4294967295.0)
            TMNote("Use whole points. Previous value kept");
         else tmSlip=(uint)v;
      }
      if(id=="Risk") tmRisk=v;
      if(id=="Cap") tmCap=v;
      if(id=="Open") tmMaxOpen=v;
      if(id=="Max") tmMaxPositions=(v<=100000 && v==MathFloor(v)) ? (int)v : 0;
      if(tmRisk<0.000001 || tmRisk>100 || tmCap<0.000001 || tmCap>100 ||
         tmMaxOpen<0.000001 || tmMaxOpen>100 || tmMaxPositions<=0)
      {
         tmSaved=false;
         TMNote("Invalid risk or limit - orders blocked");
      }
      else if(!TMSave()) TMNote("Cannot save settings - orders blocked");
   }
   tmRefresh=true;
}

void TMChangeSide()
{
   tmBuy=!tmBuy;
   double base=TMBase();
   if(!tmSLPoints && tmSL>0) tmSL=TMPrice(base+(tmBuy ? -1 : 1)*MathAbs(tmSL-base));
   if(!tmTPPoints && tmTP>0) tmTP=TMPrice(base+(tmBuy ? 1 : -1)*MathAbs(tmTP-base));
   TMResetChecks();
}

void TMAction(string id)
{
   tmNoteUntil=0;
   if(id=="PositionConfirm" || id=="PositionCancel")
   {
      if(id=="PositionConfirm" && tmShown && tmOpen && !AppWindow.IsMinimized()) TMConfirmPosition();
      else TMCancelPosition();
      tmRefresh=true;
      return;
   }
   if(tmReview && (id=="Ticket" || id=="Half" || id=="Free"))
   {
      TMNote("Cancel the new order review first");
      return;
   }
   if(id!="Confirm") TMEndReview();
   if(StringFind(id,"Del")!=0) tmDeleting=-1;
   if(id=="Ticket") TMSelectPosition(true);
   else if(id=="Placement") AppWindow.NextPlacement();
   else if(id=="Half" || id=="Free") TMPreparePosition(id=="Half");
   else if(id=="Confirm") TMConfirm();
   else if(id=="Clear")
   {
      tmSL=tmTP=tmEntry=tmTrigger=0;
      tmMode=TM_MARKET;
      tmBreakEven=tmLines=false;
      TMResetChecks();
   }
   else if(id=="Side") TMChangeSide();
   else if(id=="Mode") TMSwitchMode();
   else if(id=="Lines") tmLines=!tmLines;
   else if(id=="SLMode") TMPointMode(true);
   else if(id=="TPMode") TMPointMode(false);
   else if(id=="BE") { tmBreakEven=!tmBreakEven; TMResetChecks(); }
   else if(id=="Prev") tmPage=MathMax(0,tmPage-1);
   else if(id=="Next" && (tmPage+1)*5<ArraySize(tmItems)) tmPage++;
   else if(id=="Submit") TMExecute();
   else if(id=="Add")
   {
      string item=ObjectGetString(0,ui+"Draft",OBJPROP_TEXT);
      TMChangeItems(-1,item);
      tmDraft="";
   }
   else if(StringFind(id,"Tick")==0 || StringFind(id,"Item")==0)
   {
      int index=tmPage*5+(int)StringToInteger(StringSubstr(id,4));
      if(index>=0 && index<ArraySize(tmDone)) tmDone[index]=!tmDone[index];
   }
   else if(StringFind(id,"Del")==0)
   {
      int index=tmPage*5+(int)StringToInteger(StringSubstr(id,3));
      if(index==tmDeleting && GetTickCount64()<=tmDeleteUntil)
      {
         TMChangeItems(index,"");
         tmDeleting=-1;
      }
      else
      {
         tmDeleting=index;
         tmDeleteUntil=GetTickCount64()+4000;
         TMNote("Press minus again to remove this item");
      }
   }
   tmRefresh=true;
}

bool TMKey(int key,long flags)
{
   if((tmEditing!="" && key!=192) || (flags & 16384)!=0 ||
      TerminalInfoInteger(TERMINAL_KEYSTATE_CONTROL)<0 || TerminalInfoInteger(TERMINAL_KEYSTATE_MENU)<0) return false;
   bool shift=TerminalInfoInteger(TERMINAL_KEYSTATE_SHIFT)<0;
   if(key==13 && !shift)
   {
      if(!tmEnterArmed || !tmReview || !tmOpen || !tmShown || AppWindow.IsMinimized()) return false;
      TMAction("Confirm");
      return true;
   }
   if(key==192 && !shift) { TMToggleWindow(); return true; }
   string command="";
   if(shift)
   {
      if(key=='T') command="Submit";
      if(key=='S') command="SLMode";
      if(key=='P') command="TPMode";
   }
   else
   {
      if(key=='O') command="Mode";
      if(key==9) command="Side";
      if(key=='H') command="Lines";
      if(key=='S' || key=='P' || key=='E')
      {
         int win=0;
         datetime when;
         double price;
         if(tmMouseX<0 || !ChartXYToTimePrice(0,tmMouseX,tmMouseY,win,when,price) || win!=0) return false;
         TMPlace(key=='S' ? "SL" : (key=='P' ? "TP" : "Entry"),price);
         command="Placed";
      }
   }
   if(command=="") return false;
   if(command!="Lines")
   {
      if(AppWindow.IsMinimized()) TMToggleWindow();
      if(!tmOpen) { tmOpen=true; tmLines=true; }
   }
   TMAction(command);
   if(command=="Submit") TMArmEnter();
   return true;
}

bool TMEvent(int event,long l,double d,string name)
{
   if(event==CHARTEVENT_CHART_CHANGE) AppWindow.Reflow();
   if(event==CHARTEVENT_MOUSE_MOVE)
   {
      tmMouseX=(int)l;
      tmMouseY=(int)d;
      return false;
   }
   // Standard Controls dispatches ON_CLICK separately from raw object
   // clicks. Only tab navigation accepts these events, never trade actions.
   if(event==CHARTEVENT_CUSTOM+ON_CLICK && !AppWindow.IsMinimized())
   {
      if(name=="btnTM" && !tmOpen) event=CHARTEVENT_OBJECT_CLICK;
      else if(name=="btnTabTrade" && tmOpen)
      {
         SelectTab(TAB_TRADE);
         ChartRedraw();
         return true;
      }
   }
   bool previousOpen=tmOpen;
   if(event==CHARTEVENT_KEYDOWN)
   {
      if(l==13 && d>1) return false;
      if(!TMKey((int)l,StringToInteger(name))) return false;
   }
   else if(event==CHARTEVENT_OBJECT_CLICK && name=="btnTM")
   {
      tmOpen=true;
      tmEditing="";
      if(!tmLines && tmSL==0 && tmTP==0) tmLines=true;
      tmRefresh=true;
   }
   else if(event==CHARTEVENT_OBJECT_CLICK && StringFind(name,ui)==0)
   {
      string id=StringSubstr(name,StringLen(ui));
      if(ObjectGetInteger(0,name,OBJPROP_TYPE)==OBJ_EDIT)
      {
         if(!ObjectGetInteger(0,name,OBJPROP_READONLY)) tmEditing=id;
         return true;
      }
      if(ObjectGetInteger(0,name,OBJPROP_TYPE)!=OBJ_BUTTON) return true;
      ObjectSetInteger(0,name,OBJPROP_STATE,false);
      TMAction(id);
   }
   else if(event==CHARTEVENT_OBJECT_ENDEDIT && StringFind(name,ui)==0)
      TMEndEdit(StringSubstr(name,StringLen(ui)));
   else if((event==CHARTEVENT_OBJECT_DRAG && StringFind(name,tmLevelPrefix)==0) ||
           (event==CHARTEVENT_OBJECT_CHANGE && name==tmLevelPrefix+"SL"))
   {
      TMEndReview();
      TMPlace(StringSubstr(name,StringLen(tmLevelPrefix)),ObjectGetDouble(0,name,OBJPROP_PRICE));
      tmRefresh=true;
   }
   else
   {
      if(event==CHARTEVENT_OBJECT_CLICK && (name=="edtBtDays" || StringFind(name,"cmbStrategy")==0))
         tmEditing="Other";
      if(event==CHARTEVENT_CLICK || event==CHARTEVENT_OBJECT_ENDEDIT ||
         (event==CHARTEVENT_OBJECT_CLICK && StringFind(name,"btn")==0)) tmEditing="";
      return false;
   }
   if(previousOpen!=tmOpen || name=="btnTM") ApplyTabVisibility();
   TMUpdate();
   ChartRedraw();
   return true;
}

void TMStart()
{
   AppWindow.LoadPlacement(TradeMagicNumber);
   TMCancelPosition();
   ZeroMemory(tmSelected);
   ArrayFree(tmOriginal);
   tmSymbol=_Symbol;
   tmLogin=AccountInfoInteger(ACCOUNT_LOGIN);
   TMLoad();
   ObjectsDeleteAll(0,ui,0);
   ObjectsDeleteAll(0,tmLevelPrefix,0);
   ArrayInitialize(tmLastLine,0);
}

void TMPulse()
{
   ulong now=GetTickCount64();
   if(now<tmNext) return;
   tmNext=now+250;
   if(tmLogin!=AccountInfoInteger(ACCOUNT_LOGIN) || tmSymbol!=_Symbol)
   {
      tmEntry=tmSL=tmTP=tmTrigger=0;
      tmMode=TM_MARKET;
      TMEndReview();
      tmBreakEven=false;
      tmRefresh=true;
      tmShown=false;
      tmHistoryNext=0;
      TMStart();
   }
   if(tmReview && (now>tmExpiry || AppWindow.IsMinimized() || !tmOpen))
   {
      TMEndReview();
      tmRefresh=true;
   }
   if(tmOpen || tmLines || tmShown) TMUpdate();
   TMManageStops();
}

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,const MqlTradeResult &result)
{
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD || trans.type==TRADE_TRANSACTION_DEAL_UPDATE ||
      trans.type==TRADE_TRANSACTION_DEAL_DELETE)
   {
      tmHistoryNext=0;
      ArrayFree(tmOriginal);
   }
}

