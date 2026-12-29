// Indicators are unloaded on a period change. Hand the next instance a
// one-use snapshot so the renderer can reuse the objects still on this chart.
struct IndicatorView
{
   uint version;
   ushort symbol[64];
   int tab,days,wins,losses;
   bool backtest,yesterday,dayBefore,week,weekMap,atr,sessions,l1,l2,l3;
   bool ma20,ma60,ma200,stats;
};

// Fixed-width records allow a bulk read/write per day. All drawing names
// are ASCII and MT5 limits object names to 63 characters.
struct SavedLine
{
   uchar name[64];
   datetime from,to;
   double price;
   color clr;
   ENUM_LINE_STYLE style;
   int width;
};

bool restoredView=false;

string ViewPath()
{
   return "HxTradeHelper\\View_"+(string)ChartID()+".bin";
}

void PackLine(const LineSpec &src,SavedLine &dst,bool unfinished)
{
   StringToCharArray(src.name,dst.name,0,64,CP_UTF8);
   dst.from=unfinished ? 0 : src.from;
   dst.to=src.to;
   dst.price=src.price;
   dst.clr=src.clr;
   dst.style=src.style;
   dst.width=src.width;
}

bool WriteView(int file)
{
   IndicatorView state={};
   state.version=1;
   StringToShortArray(panelSymbol,state.symbol);
   state.tab=dialog_tab;
   state.days=btLinesDays;
   state.wins=winTrades;
   state.losses=loseTrades;
   state.backtest=btLinesEnable;
   state.yesterday=yesterdayEnable;
   state.dayBefore=dayBeforeEnable;
   state.week=lastWeekEnable;
   state.weekMap=lastWeekMapEnable;
   state.atr=atrEnable;
   state.sessions=verticalSessionEnable;
   state.l1=level1Enable;
   state.l2=level2Enable;
   state.l3=level3Enable;
   state.ma20=ma20Enable;
   state.ma60=ma60Enable;
   state.ma200=ma200Enable;
   state.stats=statEnable;
   if(FileWriteStruct(file,state)!=sizeof(state)) return false;
   SavedLine block[];
   for(int d=0;d<ArraySize(layers);d++)
   {
      int n=ArraySize(layers[d].lines);
      // A period change can interrupt a batch. Keep both sets of names,
      // forcing a repaint of just this day to reconcile partial updates.
      int size=n+(d==active ? drawAt : 0);
      if(size==0) continue;
      if(ArrayResize(block,size,128)!=size) return false;
      for(int i=0;i<n;i++) PackLine(layers[d].lines[i],block[i],d==active);
      for(int i=n;i<size;i++) PackLine(plan[i-n],block[i],true);
      if(FileWriteInteger(file,d)!=4 || FileWriteInteger(file,size)!=4 ||
         FileWriteArray(file,block,0,size)!=(uint)size) return false;
   }
   return FileWriteInteger(file,-1)==4;
}

bool ReadView(int file)
{
   IndicatorView state={};
   if(FileReadStruct(file,state)!=sizeof(state) || state.version!=1 ||
      ShortArrayToString(state.symbol)!=_Symbol || state.days<1 || state.days>2000 ||
      state.tab<TAB_TRADE || state.tab>TAB_JOURNAL) return false;
   SavedLine block[];
   int previous=-1;
   for(;;)
   {
      if(FileIsEnding(file)) return false;
      int d=FileReadInteger(file);
      if(d==-1) break;
      if(d<=previous || d>=ArraySize(layers)) return false;
      previous=d;
      int n=FileReadInteger(file);
      if(n<=0 || (ulong)n>(FileSize(file)-FileTell(file))/sizeof(SavedLine)) return false;
      if(ArrayResize(block,n,128)!=n || FileReadArray(file,block,0,n)!=(uint)n ||
         ArrayResize(layers[d].lines,n)!=n) return false;
      for(int i=0;i<n;i++)
      {
         LineSpec line={};
         line.name=CharArrayToString(block[i].name,0,-1,CP_UTF8);
         if(StringFind(line.name,linePrefix)!=0) return false;
         line.from=block[i].from;
         line.to=block[i].to;
         line.price=block[i].price;
         line.clr=block[i].clr;
         line.style=block[i].style;
         line.width=block[i].width;
         layers[d].lines[i]=line;
      }
   }
   dialog_tab=state.tab;
   btLinesDays=state.days;
   winTrades=state.wins;
   loseTrades=state.losses;
   btLinesEnable=state.backtest;
   yesterdayEnable=state.yesterday;
   dayBeforeEnable=state.dayBefore;
   lastWeekEnable=state.week;
   lastWeekMapEnable=state.weekMap;
   atrEnable=state.atr;
   verticalSessionEnable=state.sessions;
   level1Enable=state.l1;
   level2Enable=state.l2;
   level3Enable=state.l3;
   ma20Enable=state.ma20;
   ma60Enable=state.ma60;
   ma200Enable=state.ma200;
   statEnable=state.stats;
   return true;
}

void RestoreIndicatorState()
{
   string path=ViewPath();
   if(!FileIsExist(path)) return;
   int file=FileOpen(path,FILE_READ|FILE_BIN);
   if(file==INVALID_HANDLE) return;
   restoredView=ReadView(file);
   FileClose(file);
   FileDelete(path);
   if(!restoredView)
      for(int d=0;d<ArraySize(layers);d++) ArrayFree(layers[d].lines);
}

void StartIndicatorView()
{
   if(!restoredView)
      ObjectsDeleteAll(0,linePrefix,0);
   if(ma20Enable) RebindAverage(20,ma20Handle);
   if(ma60Enable) RebindAverage(60,ma60Handle);
   if(ma200Enable) RebindAverage(200,ma200Handle);
   if(dialog_tab==TAB_BACKTEST) FetchStrategies(false);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   StopRequests();
   bool saved=false;
   if(reason==REASON_CHARTCHANGE && panelSymbol!="")
   {
      int file=FileOpen(ViewPath(),FILE_WRITE|FILE_BIN);
      if(file!=INVALID_HANDLE)
      {
         saved=WriteView(file);
         FileClose(file);
      }
   }
   AppWindow.Destroy(reason);
   if(!saved)
   {
      if(FileIsExist(ViewPath())) FileDelete(ViewPath());
      DeleteLines();
   }
   else
   {
      // News rows are transient, unlike the market overlays.
      for(int row=0;row<newsListRows;row++) ObjectDelete(0,"NewsList_"+(string)row);
   }
   panelTrades.Clear();
   tradeElements=NULL;
}
