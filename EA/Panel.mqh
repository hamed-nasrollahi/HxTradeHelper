// Management controls share the existing CAppDialog frame and tab row.
CButton btnTM;
bool tmOpen=false,tmShown=false,tmLines=false,tmRefresh=true;
int tmDeleting=-1;
ulong tmDeleteUntil=0;

void TMTabLayout()
{
   AppWindow.ManagementLayout(tmOpen);
   if(AppWindow.IsMinimized()) return;
   int x=AppWindow.ClientX()+7,y=AppWindow.ClientY()+10;
   int dx=tmOpen ? 83 : 24;
   int w=tmOpen ? 80 : 22;
   btnTabTrade.Move(x,y);
   btnTabTest.Move(x+dx,y);
   btnTabJournal.Move(x+2*dx,y);
   btnTM.Move(x+3*dx,y);
   btnTabTrade.Width(w);
   btnTabTest.Width(w);
   btnTabJournal.Width(w);
   btnTM.Width(w);
   btnTabTrade.Text(tmOpen ? "Trade" : "TR");
   btnTabTest.Text(tmOpen ? "Test" : "TE");
   btnTabJournal.Text(tmOpen ? "Journal" : "JR");
   btnTM.Text(tmOpen ? "Manage" : "TM");
   if(tmOpen) lblRepo.Hide();
   else lblRepo.Show();
}

int tmX=-1,tmY=-1,tmMouseX=-1,tmMouseY=-1;
string tmEditing="",tmDraft="";
ulong tmNext=0,tmHistoryNext=0;
long tmLogin=0;
string tmSymbol="";
string ui="HxTM.";
string tmLevelPrefix="HxPlan.";
color tmBG=HX_BG,tmLight=HX_LIGHT,tmMuted=HX_MUTED,tmField=HX_FIELD,
      tmAccent=HX_ACCENT,tmBlue=HX_BLUE,tmRed=HX_RED;
string tmLineNames[]={"Entry","SL","TP","Trigger"};
double tmLastLine[4];

void TMWidget(string id,ENUM_OBJECT kind,int x,int y,int w,int h,string value,
              color bg,color fg,bool readonly=true,int size=9)
{
   string name=ui+id;
   ObjectCreate(0,name,kind,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,tmX+x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,tmY+y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,name,OBJPROP_ZORDER,kind==OBJ_RECTANGLE_LABEL ? 1 : 50);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_COLOR,fg);
   if(kind==OBJ_RECTANGLE_LABEL)
   {
      ObjectSetInteger(0,name,OBJPROP_BORDER_TYPE,BORDER_FLAT);
      return;
   }
   ObjectSetString(0,name,OBJPROP_FONT,"Segoe UI");
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetString(0,name,OBJPROP_TEXT,value);
   if(kind==OBJ_EDIT)
   {
      ObjectSetInteger(0,name,OBJPROP_READONLY,readonly);
      ObjectSetInteger(0,name,OBJPROP_ALIGN,ALIGN_CENTER);
   }
}

void TMLabel(string id,int x,int y,string text,color fg,int size=9)
{
   TMWidget(id,OBJ_LABEL,x,y,0,0,text,tmBG,fg,true,size);
}
void TMButton(string id,int x,int y,int w,string caption,color bg)
{
   TMWidget(id,OBJ_BUTTON,x,y,w,23,caption,bg,tmLight);
}
void TMEdit(string id,int x,int y,int w,string value,bool locked=false)
{
   TMWidget(id,OBJ_EDIT,x,y,w,23,value,locked ? C'31,45,60' : tmField,
            locked ? tmAccent : tmLight,locked);
}

void TMBuildPanel()
{
   TMLabel("Title",12,7,_Symbol,tmAccent,10);
   TMLabel("Symbol",93,8,"Magic "+(string)TradeMagicNumber,tmMuted);
   TMButton("Placement",172,5,94,AppWindow.PlacementName(),tmField);
   ObjectSetString(0,ui+"Placement",OBJPROP_TOOLTIP,"Click to change corner or drag the title bar to save a custom location");
   ObjectSetString(0,ui+"Symbol",OBJPROP_TOOLTIP,"Set TradeMagicNumber in EA inputs");
   TMButton("Clear",271,5,59,"Clear",tmField);
   TMButton("Side",12,35,78,tmBuy ? "BUY" : "SELL",tmBuy ? C'19,135,118' : C'173,66,79');
   TMButton("Mode",96,35,118,tmMode==TM_MARKET ? "Market" : (tmMode==TM_PENDING ? "Pending" : "Stop Limit"),tmBlue);
   TMButton("Lines",220,35,110,tmLines ? "Hide lines  H" : "Show lines  H",tmField);
   TMLabel("LEntry",12,66,tmMode==TM_STOP_LIMIT ? "Limit" : "Entry",tmMuted);
   TMEdit("Entry",68,63,100,TMPriceText(TMBase()),tmMode==TM_MARKET);
   if(tmMode==TM_MARKET)
   {
      TMLabel("LSlip",176,66,"Slip (pts)",tmMuted);
      TMEdit("Slip",245,63,85,(string)tmSlip,tmReview);
      ObjectSetString(0,ui+"Slip",OBJPROP_TOOLTIP,"Slippage in symbol points. Zero requires the exact reviewed price.");
   }
   else
   {
      TMLabel("LTrigger",176,66,"Trigger",tmMuted);
      TMEdit("Trigger",230,63,100,tmMode==TM_STOP_LIMIT ? TMPriceText(tmTrigger) : "-",tmMode!=TM_STOP_LIMIT);
   }
   TMButton("SLMode",12,91,53,tmSLPoints ? "SL pts" : "SL",tmField);
   TMEdit("SL",68,91,100,tmSLPoints ? TMNum(tmSL) : TMPriceText(tmSL));
   TMButton("TPMode",175,91,52,tmTPPoints ? "TP pts" : "TP",tmField);
   TMEdit("TP",230,91,100,tmTPPoints ? TMNum(tmTP) : TMPriceText(tmTP));
   TMLabel("LRisk",12,125,"Risk %",tmMuted);
   TMEdit("Risk",100,122,68,TMNum(tmRisk));
   TMLabel("LCap",176,125,"Daily cap %",tmMuted);
   TMEdit("Cap",261,122,69,TMNum(tmCap));
   TMLabel("LCount",12,153,"Max trades",tmMuted);
   TMEdit("Max",100,150,68,(string)tmMaxPositions);
   TMLabel("LOpen",176,153,"Open cap %",tmMuted);
   TMEdit("Open",261,150,69,TMNum(tmMaxOpen));
   TMLabel("LLots",12,181,"Lots",tmMuted);
   TMEdit("Lots",54,178,114,"",true);
   TMLabel("LCash",176,181,"Risk",tmMuted);
   TMEdit("Cash",215,178,115,"",true);
   TMLabel("Daily",12,206,"",tmMuted);
   TMLabel("Exposure",12,226,"",tmMuted);
   TMButton("BE",12,248,24,tmBreakEven ? "X" : "",tmBreakEven ? tmBlue : tmField);
   TMLabel("BEL",43,251,"Move SL to entry at TPx",tmLight);
   TMEdit("Mult",232,248,64,TMNum(tmBEAt));
   TMLabel("R",304,251,"R",tmMuted);
   if(tmReview)
   {
      TMLabel("Review",12,285,"CONFIRM ORDER",tmAccent,10);
      TMLabel("Order",12,312,tmOrderName+"   "+_Symbol+"   "+TMNum(tmApproved.volume)+" lots",tmLight,10);
      TMLabel("Account",12,338,"Account "+(string)tmAccount+"   Magic "+(string)TradeMagicNumber,tmMuted);
      TMLabel("Price",12,362,(tmMode==TM_STOP_LIMIT ? "Trigger "+TMPriceText(tmTrigger)+"   " : "")+
              "Entry "+TMPriceText(tmMode==TM_MARKET ? tmApproved.price : tmEntry),tmLight);
      TMLabel("Stops",12,386,"SL "+TMPriceText(tmApproved.sl)+"     TP "+TMPriceText(tmApproved.tp),tmLight);
      TMLabel("RiskNote",12,410,"Risk "+TMMoney(tmApprovedAmount)+" before fees and gaps",tmMuted);
      TMLabel("Fill",12,434,tmMode==TM_MARKET ? "Slippage limit   "+(string)tmSlip+" pts   (+/- "+DoubleToString(tmSlip*_Point,_Digits)+")" : "Pending fills can exceed later limits",tmMuted);
      TMButton("Cancel",12,491,96,"Cancel",tmField);
      TMButton("Confirm",114,491,216,tmEnterArmed ? "Confirm and send   [Enter]" : "Confirm and send",C'19,123,111');
   }
   else
   {
   int n=ArraySize(tmItems);
   TMLabel("Check",12,282,"CHECKLIST    "+(string)(tmPage+1)+" / "+(string)MathMax(1,(n+4)/5),tmAccent);
   TMButton("Prev",238,278,43,"<",tmField);
   TMButton("Next",287,278,43,">",tmField);
   if(!n) TMLabel("Empty",12,317,"Add your first item below to enable trading.",tmMuted);
   for(int row=0;row<5;row++)
   {
      int i=tmPage*5+row;
      if(i>=n) break;
      string key=(string)row;
      int y=306+row*26;
      TMButton("Tick"+key,12,y,24,tmDone[i] ? "X" : "",tmDone[i] ? tmBlue : tmField);
      string caption=tmItems[i];
      if(StringLen(caption)>34) caption=StringSubstr(caption,0,31)+"...";
      TMButton("Item"+key,39,y,262,caption,tmBG);
      ObjectSetString(0,ui+"Item"+key,OBJPROP_TOOLTIP,tmItems[i]);
      TMButton("Del"+key,304,y,26,"-",tmField);
   }
   TMEdit("Draft",12,438,247,tmDraft);
   TMButton("Add",264,438,66,"+ Add",tmBlue);
   TMButton("Submit",12,491,318,"Review order   Shift+T",tmBlue);
   }
   TMLabel("Status",12,468,"",tmMuted);
   if(tmPositionExpiry)
   {
      string action=tmClosingHalf ? "Close "+TMNum(tmCloseLots)+" lots" : "SL to "+TMPriceText(tmPinned.entry);
      TMLabel("PositionReview",12,521,action+"   #"+(string)tmPinned.ticket,tmLight);
      TMButton("PositionCancel",12,546,100,"Cancel",tmField);
      TMButton("PositionConfirm",118,546,212,tmClosingHalf ? "Confirm partial close" : "Confirm break-even",tmBlue);
   }
   else
   {
      TMButton("Ticket",12,519,318,"",tmField);
      ObjectSetString(0,ui+"Ticket",OBJPROP_TOOLTIP,"Click to cycle positions with this symbol and magic number");
      TMButton("Half",12,546,156,"Close 50%",tmField);
      TMButton("Free",174,546,156,"Free trade",tmField);
      ObjectSetString(0,ui+"Free",OBJPROP_TOOLTIP,"Move stop to entry and keep TP");
   }
   TMLabel("Guide",12,578,"Tab  Side     O  Type     E  Entry     S  Stop     P  Target",tmMuted,8);
   TMLabel("Guide2",12,595,"Shift+S / Shift+P   Price or points      H   Lines",tmMuted,8);
}

void TMRemovePanel()
{
   if(!tmShown) return;
   ObjectsDeleteAll(0,ui,0);
   tmEditing="";
   tmShown=false;
}

void TMLayout()
{
   if(!tmOpen || AppWindow.IsMinimized()) { TMRemovePanel(); return; }
   int x=AppWindow.Left()+5;
   int y=AppWindow.Top()+57;
   if(tmShown && !tmRefresh && x==tmX && y==tmY) return;
   TMRemovePanel();
   tmX=x;
   tmY=y;
   TMBuildPanel();
   tmShown=true;
   tmRefresh=false;
}

void TMText(string id,string text)
{
   if(tmEditing!=id) ObjectSetString(0,ui+id,OBJPROP_TEXT,text);
}

void TMDrawLines()
{
   double base=TMBase();
   double prices[4];
   prices[0]=base;
   prices[1]=TMLevel(true,base);
   prices[2]=TMLevel(false,base);
   prices[3]=tmMode==TM_STOP_LIMIT ? tmTrigger : 0;
   for(int i=0;i<4;i++)
   {
      string name=tmLevelPrefix+tmLineNames[i];
      double p=tmLines ? prices[i] : 0;
      if(tmLastLine[i]==p) continue;
      if(p<=0) ObjectDelete(0,name);
      else
      {
         if(tmLastLine[i]<=0)
         {
            ObjectCreate(0,name,OBJ_HLINE,0,0,p);
            ObjectSetInteger(0,name,OBJPROP_COLOR,i==1 ? tmRed : (i==2 ? tmAccent : (i==3 ? clrOrange : clrDodgerBlue)));
            ObjectSetInteger(0,name,OBJPROP_STYLE,STYLE_DASH);
            ObjectSetInteger(0,name,OBJPROP_BACK,true);
            ObjectSetInteger(0,name,OBJPROP_SELECTABLE,true);
            ObjectSetInteger(0,name,OBJPROP_SELECTED,true);
            ObjectSetString(0,name,OBJPROP_TEXT,"Hx "+tmLineNames[i]);
         }
         else ObjectSetDouble(0,name,OBJPROP_PRICE,p);
      }
      tmLastLine[i]=p;
   }
}

// Preview only. OrderCheck can account for existing exposure. If the
// request is incomplete or trading is disabled, show a margin estimate.
bool TMShortMargin()
{
   if(tmVolume<=0 || tmRequest.price<=0) return false;
   MqlTradeCheckResult check={};
   if(tmRequest.volume>0 && tmRequest.tp>0)
   {
      bool checked=OrderCheck(tmRequest,check);
      if(check.retcode==TRADE_RETCODE_NO_MONEY) return true;
      if(checked) return check.margin_free<0;
   }
   double margin=0;
   double price=tmRequest.stoplimit>0 ? tmRequest.stoplimit : tmRequest.price;
   if(!OrderCalcMargin(tmRequest.type,_Symbol,tmVolume,price,margin)) return false;
   return margin>AccountInfoDouble(ACCOUNT_MARGIN_FREE);
}

void TMUpdate()
{
   if(tmPositionExpiry && (GetTickCount64()>tmPositionExpiry || AppWindow.IsMinimized() || !tmOpen))
   {
      TMCancelPosition();
      tmRefresh=true;
   }
   TMLayout();
   TMDrawLines();
   if(!tmShown) return;
   if(!tmPositionExpiry)
   {
      TMSelectPosition();
      bool available=tmSelected.ticket!=0 && !tmReview;
      string ticket=tmSelected.ticket ? "#"+(string)tmSelected.ticket+
         (tmSelected.buy ? "   Buy   " : "   Sell   ")+TMNum(tmSelected.volume)+" lots     >" : "No matching open position";
      TMText("Ticket",ticket);
      ObjectSetInteger(0,ui+"Half",OBJPROP_COLOR,available ? tmLight : tmMuted);
      ObjectSetInteger(0,ui+"Free",OBJPROP_COLOR,available ? tmAccent : tmMuted);
   }
   ulong now=GetTickCount64();
   datetime server=TimeCurrent();
   if(now>=tmHistoryNext || tmDay!=server-server%86400)
   {
      tmHistoryNext=now+15000;
      TMReadDay();
   }
   bool ready=TMValidate(false);
   bool shortMargin=TMShortMargin();
   if(tmMode==TM_MARKET) TMText("Entry",TMPriceText(TMBase()));
   TMText("Lots",TMNum(tmVolume));
   ObjectSetInteger(0,ui+"Lots",OBJPROP_COLOR,shortMargin ? tmRed : tmAccent);
   TMText("Cash",TMMoney(tmAmount));
   TMText("Daily","Closed today   "+TMMoney(tmDailyNet)+"     Limit   "+TMMoney(tmDailyLimit));
   TMText("Exposure","Open   "+(string)tmCount+"/"+(string)tmMaxPositions+"     Risk   "+
          (tmOpenKnown ? TMMoney(tmOpenCash) : "unknown")+" / "+TMMoney(AccountInfoDouble(ACCOUNT_BALANCE)*tmMaxOpen/100));
   string status=tmPositionExpiry ? "Confirm the selected position below" :
      (now<tmNoteUntil ? tmNote : (shortMargin ? "Insufficient free margin" : (ready ? "Ready for review" : tmReason)));
   TMText("Status",StringLen(status)>45 ? StringSubstr(status,0,42)+"..." : status);
   ObjectSetString(0,ui+"Status",OBJPROP_TOOLTIP,status);
   ObjectSetInteger(0,ui+"Status",OBJPROP_COLOR,shortMargin ? tmRed : (ready ? tmAccent : clrOrange));
   if(!tmReview) TMText("Submit","Review "+tmOrderName+"    Shift+T");
}

