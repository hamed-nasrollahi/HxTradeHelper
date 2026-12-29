#import "HxHelperAsync.dll"
long HxBegin(string url, string key, int timeoutMs);
int HxPoll(long job, string &buffer, int capacity);
void HxForget(long job);
#import

long strategyJob=0, newsJob=0;
bool notifyStrategies=false;

void StopRequests()
{
   if(strategyJob) HxForget(strategyJob);
   if(newsJob) HxForget(newsJob);
   newsJob=strategyJob=0;
   notifyStrategies=false;
}

bool Ready(long &job,int capacity,int &status,string &body)
{
   if(!job) return false;
   // Probe completion without allocating the full response on every poll.
   status=HxPoll(job,body,0);
   if(status==0) return false;
   StringInit(body,capacity);
   status=HxPoll(job,body,capacity);
   job=0;
   body=StringSubstr(body,0,StringLen(body));
   return true;
}

void PollRequests()
{
   string body="";
   int status;
   if(Ready(strategyJob,65536,status,body))
   {
      bool any=AcceptStrategies(status,body,notifyStrategies);
      if(notifyStrategies && strategiesLoaded)
         Alert(any ? "Pick a strategy in the list, then press Load." : "No strategies on the dashboard yet.");
      notifyStrategies=false;
      if(!AppWindow.IsMinimized()) ApplyTabVisibility();
   }
   if(Ready(newsJob,262144,status,body))
      FetchNewsEvents(status,body);
}
