// Save checklist definitions only. Approvals are never persisted.
string tmItems[];
bool tmDone[];
int tmPage=0;
bool tmSaved=true;
string tmNote="";
ulong tmNoteUntil=0;

void TMNote(string message)
{
   tmNote=message;
   tmNoteUntil=GetTickCount64()+4000;
   Print("Hx TM: ",message);
}

string TMSettings()
{
   return "HxTradeHelper\\TM_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+
          (string)TradeMagicNumber+".txt";
}

void TMResetChecks()
{
   ArrayResize(tmDone,ArraySize(tmItems));
   ArrayInitialize(tmDone,false);
}

bool TMComplete()
{
   if(!tmSaved || ArraySize(tmItems)==0 || ArraySize(tmItems)!=ArraySize(tmDone)) return false;
   for(int i=0;i<ArraySize(tmDone);i++) if(!tmDone[i]) return false;
   return true;
}

bool TMSave()
{
   tmSaved=false;
   string path=TMSettings(),temp=path+"."+(string)ChartID()+".tmp";
   int f=FileOpen(temp,FILE_WRITE|FILE_TXT|FILE_UNICODE);
   if(f==INVALID_HANDLE) return false;
   string data="HxTM2\r\n"+DoubleToString(tmRisk,6)+"\r\n"+DoubleToString(tmCap,6)+"\r\n"+
               IntegerToString(tmMaxPositions)+"\r\n"+DoubleToString(tmMaxOpen,6)+"\r\n"+
               (string)tmSlip+"\r\n"+IntegerToString(ArraySize(tmItems))+"\r\n";
   for(int i=0;i<ArraySize(tmItems);i++) data+=tmItems[i]+"\r\n";
   bool ok=FileWriteString(f,data)>0;
   FileFlush(f);
   FileClose(f);
   tmSaved=ok && FileMove(temp,0,path,FILE_REWRITE);
   return tmSaved;
}

void TMLoad()
{
   tmSlip=MaxDeviationPoints;
   tmRisk=DefaultRiskPercent;
   tmCap=DefaultDailyLossPercent;
   tmMaxPositions=DefaultMaxPositions;
   tmMaxOpen=DefaultMaxOpenRiskPercent;
   tmPage=0;
   ArrayFree(tmItems);
   TMResetChecks();
   tmSaved=true;
   if(!FileIsExist(TMSettings())) return;
   tmSaved=false;
   int f=FileOpen(TMSettings(),FILE_READ|FILE_TXT|FILE_UNICODE|FILE_SHARE_READ);
   if(f==INVALID_HANDLE) return;
   string version=FileReadString(f);
   double risk=StringToDouble(FileReadString(f));
   double cap=StringToDouble(FileReadString(f));
   int maxPos=(int)StringToInteger(FileReadString(f));
   double maxOpen=StringToDouble(FileReadString(f));
   long slip=version=="HxTM2" ? StringToInteger(FileReadString(f)) : (long)MaxDeviationPoints;
   int n=(int)StringToInteger(FileReadString(f));
   if((version=="HxTM1" || version=="HxTM2") && slip>=0 && slip<=4294967295 && risk>0 && risk<=100 && cap>0 && cap<=100 && maxPos>=1 && maxOpen>0 && maxOpen<=100 && n>=0 && n<=1000)
   {
      tmSlip=(uint)slip;
      tmRisk=risk;
      tmCap=cap;
      tmMaxPositions=maxPos;
      tmMaxOpen=maxOpen;
      ArrayResize(tmItems,n);
      tmSaved=true;
      for(int i=0;i<n;i++)
      {
         tmItems[i]=FileReadString(f);
         if(StringLen(tmItems[i])==0) tmSaved=false;
      }
   }
   FileClose(f);
   TMResetChecks();
}

void TMChangeItems(int remove,string add)
{
   StringTrimLeft(add);
   StringTrimRight(add);
   int n=ArraySize(tmItems);
   if(remove>=0 && remove<n)
   {
      for(int i=remove;i<n-1;i++) tmItems[i]=tmItems[i+1];
      ArrayResize(tmItems,n-1);
      tmPage=MathMin(tmPage,MathMax(0,n-2)/5);
   }
   else
   {
      if(add=="" || StringLen(add)>100 || n>=1000 || StringFind(add,"\n")>=0 || StringFind(add,"\r")>=0)
      {
         TMNote("Enter a checklist item (1-100 chars)");
         return;
      }
      ArrayResize(tmItems,n+1);
      tmItems[n]=add;
      tmPage=n/5;
   }
   TMResetChecks();
   if(!TMSave()) TMNote("Cannot save checklist. Orders blocked");
}

