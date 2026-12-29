// Shared by the indicator and EA. The chart objects belong to separate
// namespaces so that either edition can clean up its own drawings.
#ifdef HX_EXPERT
const string linePrefix="HxEA.";
#else
const string linePrefix="HxInd.";
#endif
#include <Generic\HashMap.mqh>

struct LineSpec
{
   string name;
   datetime from,to;
   double price;
   color clr;
   ENUM_LINE_STYLE style;
   int width;
   bool unchanged;
};

struct DayLayer
{
   LineSpec lines[];
   int revision;
};

CArrayObj panelTrades;
DayLayer layers[2001];
LineSpec plan[];
CHashMap<string,int> byName;
MqlRates daily[],weekly[];
int revision=1, active=-1, cursor=1, removeAt=0, drawAt=0;
int firstDay=1,lastDay=0,historyDays=0;
bool viewDirty=true, dataDirty=true, liveDirty=true, retained=false;
string panelSymbol="";
ulong nextView=0,nextData=0,nextDisplay=0;
datetime currentDay=0;
bool partialDaily=false,partialWeekly=false;
double liveATR=0;

// The later enabled level wins at a shared price, just as in the indicator.
void AddLine(string name,datetime from,datetime to,double price,color clr,ENUM_LINE_STYLE style,int width)
{
   name=linePrefix+name;
   int i;
   if(!byName.TryGetValue(name,i))
   {
      i=ArraySize(plan);
      ArrayResize(plan,i+1,256);
      byName.Add(name,i);
   }
   plan[i].name=name;
   plan[i].from=from;
   plan[i].to=to;
   plan[i].price=price;
   plan[i].clr=clr;
   plan[i].style=style;
   plan[i].width=width;
   plan[i].unchanged=false;
}

void DrawVerticalLine(string name,datetime time,color clr,ENUM_LINE_STYLE style,int width)
{
   AddLine(name,time,0,0,clr,style,width);
}

void Paint(const LineSpec &line)
{
   if(line.to==0)
      ObjectCreate(0,line.name,OBJ_VLINE,0,line.from,0);
   else
   {
      ObjectCreate(0,line.name,OBJ_TREND,0,line.from,line.price,line.to,line.price);
      ObjectSetInteger(0,line.name,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,line.name,OBJPROP_RAY_LEFT,false);
   }
   ObjectSetInteger(0,line.name,OBJPROP_COLOR,line.clr);
   ObjectSetInteger(0,line.name,OBJPROP_STYLE,line.style);
   ObjectSetInteger(0,line.name,OBJPROP_WIDTH,line.width);
   ObjectSetInteger(0,line.name,OBJPROP_BACK,true);
}

bool SameLine(const LineSpec &a,const LineSpec &b)
{
   return a.from==b.from && a.to==b.to && a.price==b.price &&
          a.clr==b.clr && a.style==b.style && a.width==b.width;
}

void RoundLines(int d,string suffix,double step)
{
   double low=daily[d].low, high=daily[d].high;
   if(step<=0 || low+step<=low || high+step<=high) return;
   double first=low-step-MathMod(low,step);
   if(MathMod(low,step)==0) first=low;
   double last=high+step-MathMod(high,step);
   color clr=step==Level1 ? Color_Level1 : (step==Level2 ? Color_Level2 : Color_Level3);
   ENUM_LINE_STYLE style=step==Level1 ? Style_Level1 : (step==Level2 ? Style_Level2 : Style_Level3);
   int width=step==Level1 ? Width_Level1 : (step==Level2 ? Width_Level2 : Width_Level3);
   datetime t=daily[d].time;
   for(double p=first;p<=last && !IsStopped();p+=step)
   {
      string name="StepLine_"+DoubleToString(p)+suffix;
      if(Level_AsZone && Level_ZoneSize>0)
      {
         AddLine(name+"_Up",t,t+86400,p+Level_ZoneSize,clr,style,width);
         AddLine(name+"_Dn",t,t+86400,p-Level_ZoneSize,clr,style,width);
      }
      else AddLine(name,t,t+86400,p,clr,style,width);
   }
}

double DailyATR(int d)
{
   double sum=0;
   for(int i=d;i<d+ATR_Period;i++)
   {
      double h=daily[i].high,l=daily[i].low,c=daily[i+1].close;
      sum+=MathMax(h-l,MathMax(MathAbs(h-c),MathAbs(l-c)));
   }
   return sum/ATR_Period;
}

void WeekLines(int w,datetime start,datetime end,double close)
{
   string suffix=w==0 ? "" : "_HW"+IntegerToString(w);
   if(lastWeekEnable)
      AddLine("LastWeekClose"+suffix,start,end,close,Color_LastWeek,Style_LastWeek,Width_LastWeek);
   if(!lastWeekMapEnable || w+1>=ArraySize(weekly)) return;
   double h=weekly[w+1].high,l=weekly[w+1].low;
   AddLine("LastWeekHigh"+suffix,start,end,h,Color_HighLow,Style_HighLow,Width_HighLow);
   AddLine("LastWeekLow"+suffix,start,end,l,Color_HighLow,Style_HighLow,Width_HighLow);
   for(int q=25;q<=75;q+=25)
      AddLine(IntegerToString(q)+"Percent"+suffix,start,end,l+(h-l)*(q/100.0),Color_MidLevels,Style_MidLevels,Width_MidLevels);
}

void BuildDay(int d)
{
   datetime t=daily[d].time,end=t+86400;
   string suffix=d==0 ? "" : "_H"+IntegerToString(d);
   MqlRates prev=daily[d+1];
   if(atrEnable && d+ATR_Period<ArraySize(daily))
   {
      double atr=d==0 ? liveATR : DailyATR(d);
      AddLine("ATRTOP"+suffix,t,end,prev.close+atr,ATR_Color,ATR_Style,1);
      AddLine("ATRLow"+suffix,t,end,prev.close-atr,ATR_Color,ATR_Style,1);
   }
   if(yesterdayEnable)
   {
      AddLine("YesterdayClose"+suffix,t,end,prev.close,Color_Yesterday,Style_Yesterday,Width_Yesterday);
      AddLine("YesterdayOpen"+suffix,t,end,prev.open,Color_YesterdayOpen,Style_Yesterday,Width_Yesterday);
      AddLine("YesterdayHigh"+suffix,t,end,prev.high,Color_YesterdayHigh,Style_Yesterday,Width_Yesterday);
      AddLine("YesterdayLow"+suffix,t,end,prev.low,Color_YesterdayLow,Style_Yesterday,Width_Yesterday);
   }
   if(dayBeforeEnable && d+2<ArraySize(daily))
      AddLine("DayBeforeYesterdayClose"+suffix,prev.time,end,daily[d+2].close,Color_DayBefore,Style_DayBefore,Width_DayBefore);
   if(level1Enable) RoundLines(d,suffix,Level1);
   if(level2Enable) RoundLines(d,suffix,Level2);
   if(level3Enable) RoundLines(d,suffix,Level3);
   if(verticalSessionEnable) DrawDaySessions(d==0 ? 0 : t,suffix);
   if(d!=0 || !(lastWeekEnable || lastWeekMapEnable)) return;

   // Preserve the live line's day-of-week shift and historical W1 spans.
   MqlDateTime dt;
   TimeCurrent(dt);
   int shift=dt.day_of_week;
   if(shift<ArraySize(daily))
      WeekLines(0,daily[shift].time,end,daily[shift].close);
   for(int w=1;w+1<ArraySize(weekly) && historyDays>0;w++)
   {
      if(weekly[w].time+7*86400<=daily[historyDays].time) break;
      WeekLines(w,weekly[w].time,weekly[w-1].time,weekly[w+1].close);
   }
}

// Finish an in-flight day even when a toggle changes. Its old revision will
// then be reconciled against the newest settings, with no orphaned lines.
bool FlushDay(int &budget)
{
   while(removeAt<ArraySize(layers[active].lines) && budget>0)
   {
      int i;
      LineSpec old=layers[active].lines[removeAt++];
      if(!byName.TryGetValue(old.name,i))
      {
         ObjectDelete(0,old.name);
         budget--;
      }
      else plan[i].unchanged=SameLine(old,plan[i]);
   }
   while(drawAt<ArraySize(plan) && budget>0)
   {
      if(!plan[drawAt].unchanged)
      {
         Paint(plan[drawAt]);
         budget--;
      }
      drawAt++;
   }
   if(removeAt<ArraySize(layers[active].lines) || drawAt<ArraySize(plan)) return false;
   ArraySwap(layers[active].lines,plan);
   ArrayResize(plan,0);
   byName.Clear();
   active=-1;
   return true;
}

void Render()
{
   int budget=128;
   ulong until=GetMicrosecondCount()+5000;
   while(budget>0 && GetMicrosecondCount()<until && !IsStopped())
   {
      if(active>=0 && !FlushDay(budget)) return;
      if(dataDirty || ArraySize(daily)<2) return;
      if(liveDirty)
      {
         active=0;
         liveDirty=false;
      }
      else
      {
         // A new rates buffer can be shorter while chart history is loading.
         if(viewDirty) return;
         while(cursor<=2000)
         {
            int d=cursor++;
            bool wanted=d>=firstDay && d<=lastDay;
            if(wanted ? layers[d].revision==revision : ArraySize(layers[d].lines)==0) continue;
            active=d;
            break;
         }
         if(active<0) return;
      }
      removeAt=drawAt=0;
      bool visible=active==0 || (active>=firstDay && active<=lastDay);
      layers[active].revision=visible ? revision : 0;
      if(visible) BuildDay(active);
   }
}

// Recheck the endpoints while scrolling, including drag events that don't
// produce CHART_CHANGE. Keep adjacent days ready for the next pan.
void UpdateView()
{
   int first=1,last=0;
   if(historyDays>0)
   {
      int left=(int)ChartGetInteger(0,CHART_FIRST_VISIBLE_BAR);
      int right=MathMax(0,left-(int)ChartGetInteger(0,CHART_VISIBLE_BARS)+1);
      datetime a=iTime(_Symbol,_Period,left),b=iTime(_Symbol,_Period,right);
      if(!a || !b) return;
      last=historyDays;
      while(first<=last && daily[first].time>b+3*86400) first++;
      while(last>=first && daily[last].time<a-4*86400) last--;
   }
   if(first!=firstDay || last!=lastDay)
   {
      firstDay=first;
      lastDay=last;
      cursor=1;
   }
   viewDirty=false;
}

void RefreshLines()
{
   dataDirty=true;
   nextData=0;
}

bool LoadRates()
{
   int days=btLinesEnable ? btLinesDays : 0;
   int count=(int)MathMin(TerminalInfoInteger(TERMINAL_MAXBARS),MathMax(7,days+ATR_Period+3));
   int n=CopyRates(_Symbol,PERIOD_D1,0,count,daily);
   if(n<2) return false;
   historyDays=MathMax(0,MathMin(days,n-ATR_Period-3));
   partialDaily=n<count;
   partialWeekly=false;
   if(lastWeekMapEnable || (lastWeekEnable && historyDays>0))
   {
      int weeks=CopyRates(_Symbol,PERIOD_W1,daily[historyDays].time-21*86400,
                         daily[0].time+86400,weekly);
      if(weeks<2)
      {
         // Missing weekly history must not block other line groups.
         ArrayResize(weekly,0);
         partialWeekly=true;
      }
   }
   liveATR=n>ATR_Period ? DailyATR(0) : 0;
   currentDay=daily[0].time;
   revision++;
   liveDirty=viewDirty=true;
   cursor=1;
   dataDirty=false;
   return true;
}

#ifdef HX_EXPERT
void OnTick()
{
   if(PositionsTotal()>0) TMManageStops();
   CheckDayRange();
}
#endif

void CheckDayRange()
{
   if(dataDirty) return;
   if((datetime)SeriesInfoInteger(_Symbol,PERIOD_D1,SERIES_LASTBAR_DATE)!=currentDay)
   {
      RefreshLines();
      return;
   }
   if(!(level1Enable || level2Enable || level3Enable)) return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick)) return;
   double p=SymbolInfoInteger(_Symbol,SYMBOL_CHART_MODE)==SYMBOL_CHART_MODE_LAST ? tick.last : tick.bid;
   if(p<=0 || (p>=daily[0].low && p<=daily[0].high)) return;
   MqlRates today[1];
   if(CopyRates(_Symbol,PERIOD_D1,0,1,today)==1 && today[0].time==currentDay)
   {
      daily[0]=today[0];
      liveDirty=true;
   }
}

void OnTimer()
{
   ulong now=GetTickCount64();
#ifdef HX_EXPERT
   TMPulse();
#endif
   PollRequests();
   if(now>=nextDisplay)
   {
      nextDisplay=now+1000;
      if(showCandleTime || showSlipage || showSessions || ShowNews) UpdateDisplays();
   }
   if((partialDaily || partialWeekly) && !dataDirty && now>=nextData)
   {
      nextData=now+5000;
      if((partialDaily && Bars(_Symbol,PERIOD_D1)>ArraySize(daily)) ||
         (partialWeekly && Bars(_Symbol,PERIOD_W1)>=2))
         RefreshLines();
   }
   if(dataDirty && now>=nextData)
   {
      nextData=now+1000;
      LoadRates();
   }
   if(!dataDirty && (viewDirty || (historyDays>0 && now>=nextView)))
   {
      nextView=now+250;
      UpdateView();
   }
   if(active>=0 || liveDirty || cursor<=2000) Render();
}

bool StartPanel()
{
   if(ATR_Period<1 || ATR_Period>TerminalInfoInteger(TERMINAL_MAXBARS)-3)
   {
      Print("Invalid ATR period for this terminal's maximum bar count.");
      return false;
   }
   panelSymbol=_Symbol;
#ifdef HX_EXPERT
   ObjectsDeleteAll(0,linePrefix,0);
   TMStart();
#else
   StartIndicatorView();
#endif
   ArraySetAsSeries(daily,true);
   ArraySetAsSeries(weekly,true);
   RefreshLines();
   return EventSetMillisecondTimer(40);
}

// MT5 carries chart indicators across a period change, but their old
// handles still refer to the old series. Reacquire without adding copies.
void RebindAverage(int period,int &handle)
{
   int current=iMA(_Symbol,_Period,period,0,MODE_EMA,PRICE_CLOSE);
   if(current==INVALID_HANDLE) return;
   if(handle!=INVALID_HANDLE) IndicatorRelease(handle);
   handle=current;
}

#ifdef HX_EXPERT
// MT5 retains EA globals on REASON_CHARTCHANGE. Keep the dialog, its
// controls, trade objects and layer cache alive until actual removal.
bool ResumePanel()
{
   if(!retained) return false;
   retained=false;
   AppWindow.Reflow();
   if(ma20Enable) RebindAverage(20,ma20Handle);
   if(ma60Enable) RebindAverage(60,ma60Handle);
   if(ma200Enable) RebindAverage(200,ma200Handle);
   if(panelSymbol!=_Symbol)
   {
      panelSymbol=_Symbol;
      StopRequests();
      lastNewsFetch=0;
      ArrayResize(newsEvents,0);
      if(dialog_tab==TAB_BACKTEST && !strategiesLoaded) FetchStrategies(false);
      RefreshLines();
   }
   viewDirty=true;
   nextDisplay=0;
   if(!EventSetMillisecondTimer(40)) Print("Cannot restart EA timer ",GetLastError());
   return true;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(tmReview || tmPositionExpiry) { TMEndReview(); tmRefresh=true; }
   if(reason==REASON_CHARTCHANGE)
   {
      retained=true;
      return;
   }
   StopRequests();
   TMRemovePanel();
   ObjectsDeleteAll(0,tmLevelPrefix,0);
   AppWindow.Destroy(reason);
   DeleteLines();
   panelTrades.Clear();
   tradeElements=NULL;
}
#endif
