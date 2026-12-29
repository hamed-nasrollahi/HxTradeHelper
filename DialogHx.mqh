//+------------------------------------------------------------------+
//|                                                     DialogHx.mqh |
//|                                  Copyright 2025, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property strict
#include <Controls\Dialog.mqh>

class DialogHx : public CAppDialog
  {
public:
   bool Create(const long chart_id,
               const string title,
               const int  subwin,
               const int  x,
               const int  y,
               const int  w,
               const int  h)
     {
      return CAppDialog::Create(chart_id, title,subwin,x,y,w,h);
     }

   virtual void Maximize(void)
     {
      CAppDialog::Maximize();
     }

   virtual void Minimize(void)
     {
      CAppDialog::Minimize();
     }

#ifdef HX_EXPERT
private:
   string placementFile;
   int anchor,padX,padY;
   bool customPlacement;

   void StorePlacement()
     {
      int f=FileOpen(placementFile,FILE_WRITE|FILE_BIN);
      if(f==INVALID_HANDLE) { Print("Cannot save panel placement: ",GetLastError()); return; }
      FileWriteInteger(f,anchor);
      FileWriteInteger(f,padX);
      FileWriteInteger(f,padY);
      FileWriteInteger(f,customPlacement ? 1 : 0);
      FileClose(f);
     }

   // Measure offsets from the nearest edges so changing tab width or chart
   // dimensions doesn't move a right-anchored panel off screen.
   virtual bool OnDialogDragEnd(void)
     {
      if(!CDialog::OnDialogDragEnd()) return false;
      int right=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS)-Right();
      int bottom=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS)-Bottom();
      anchor=(right<Left() ? 1 : 0)+(bottom<Top() ? 2 : 0);
      padX=MathMax(0,MathMin(Left(),right));
      padY=MathMax(0,MathMin(Top(),bottom));
      customPlacement=true;
      StorePlacement();
      Reflow();
      return true;
     }

public:
   string PlacementName()
     {
      if(customPlacement) return "Position";
      string labels[]={"Top left","Top right","Bottom left","Bottom right"};
      return labels[anchor];
     }

   void LoadPlacement(ulong magic)
     {
      string symbol=_Symbol;
      StringReplace(symbol,"/","_");
      StringReplace(symbol,"\\","_");
      StringReplace(symbol,":","_");
      placementFile="HxTradeHelper\\Panel_"+symbol+"_"+(string)magic+".bin";
      anchor=1;
      padX=10;
      padY=100;
      customPlacement=true;
      if(FileIsExist(placementFile))
        {
         int f=FileOpen(placementFile,FILE_BIN|FILE_READ|FILE_SHARE_READ);
         if(f!=INVALID_HANDLE)
           {
            if(FileSize(f)==16)
              {
               int a=FileReadInteger(f),x=FileReadInteger(f),y=FileReadInteger(f);
               if(a>=0 && a<=3 && x>=0 && y>=0)
                 {
                  anchor=a;
                  padX=x;
                  padY=y;
                  customPlacement=FileReadInteger(f)!=0;
                 }
              }
            FileClose(f);
           }
        }
      Reflow();
     }

   void NextPlacement()
     {
      anchor=customPlacement ? 1 : (anchor+1)%4;
      customPlacement=false;
      padX=padY=10;
      StorePlacement();
      Reflow();
     }

   void Reflow()
     {
      if(placementFile=="") return;
      int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
      int ch=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
      if(cw<1 || ch<1) return;
      int w=m_norm_rect.Width(),h=m_norm_rect.Height();
      int x=MathMax(0,MathMin(cw-w,(anchor&1)!=0 ? cw-w-padX : padX));
      int y=MathMax(0,MathMin(ch-h,(anchor&2)!=0 ? ch-h-padY : padY));
      m_norm_rect.Move(x,y);
      int mw=m_min_rect.Width(),mh=m_min_rect.Height();
      m_min_rect.Move(MathMax(0,MathMin(cw-mw,(anchor&1)!=0 ? cw-mw-padX : padX)),
                      MathMax(0,MathMin(ch-mh,(anchor&2)!=0 ? ch-mh-padY : padY)));
      if(m_minimized) Rebound(m_min_rect);
      else if(Left()!=x || Top()!=y || Width()!=w || Height()!=h) Rebound(m_norm_rect);
     }

   // Keep one caption, one drag target and one minimize state across tabs.
   void ManagementLayout(bool expanded)
     {
      int w=expanded ? 352 : 110;
      int h=expanded ? 674 : 530;
      if(m_norm_rect.Width()==w && m_norm_rect.Height()==h) return;
      m_norm_rect.Width(w);
      m_norm_rect.Height(h);
      Reflow();
     }

   int ClientX() { return ClientAreaLeft(); }
   int ClientY() { return ClientAreaTop(); }
#endif

   bool IsMinimized(void)
     {
      return(m_minimized);
     }


protected:
   virtual bool OnEvent(const int id,
                        const long &lparam,
                        const double &dparam,
                        const string &sparam)
     {
      return CAppDialog::OnEvent(id,lparam,dparam,sparam);
     }
  };
