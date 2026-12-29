using System;
using System.Collections.Concurrent;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;

// No MQL buffer survives a native call. Only Poll writes to the chart's thread.
public static class BackgroundGet
{
    static readonly HttpClient Client = new();
    static readonly ConcurrentDictionary<long, Task<(int Code,string Body)>> Jobs = new();
    static long next;

    [UnmanagedCallersOnly(EntryPoint="HxBegin")]
    public static long Begin(IntPtr url, IntPtr key, int timeout)
    {
        string address = Marshal.PtrToStringUni(url) ?? "";
        string token = Marshal.PtrToStringUni(key) ?? "";
        long id = Interlocked.Increment(ref next);
        Jobs[id] = Task.Run(() => Fetch(address, token, timeout));
        return id;
    }

    static async Task<(int,string)> Fetch(string url, string key, int timeout)
    {
        try
        {
            using var cancel = new CancellationTokenSource(timeout);
            using var req = new HttpRequestMessage(HttpMethod.Get, url);
            req.Headers.UserAgent.ParseAdd("HxTradeHelper/1.0");
            if (key.Length > 0) req.Headers.Add("X-Api-Key", key);
            using var response = await Client.SendAsync(req, cancel.Token);
            return ((int)response.StatusCode, await response.Content.ReadAsStringAsync(cancel.Token));
        }
        catch (Exception ex) { return (-1, ex.Message); }
    }

    [UnmanagedCallersOnly(EntryPoint="HxPoll")]
    public static int Poll(long id, IntPtr buffer, int capacity)
    {
        if (!Jobs.TryGetValue(id, out var job)) return -1;
        if (!job.IsCompleted) return 0;
        if (capacity == 0) return 1; // completion probe
        Jobs.TryRemove(id, out _);
        if (!job.IsCompletedSuccessfully || buffer == IntPtr.Zero || capacity < 1) return -1;
        var (code, body) = job.Result;
        int n = Math.Min(capacity - 1, body.Length);
        Marshal.Copy(body.ToCharArray(), 0, buffer, n);
        Marshal.WriteInt16(buffer, n * 2, 0);
        return code;
    }

    [UnmanagedCallersOnly(EntryPoint="HxForget")]
    public static void Forget(long id) => Jobs.TryRemove(id, out _);
}

