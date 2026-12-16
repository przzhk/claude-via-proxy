$ErrorActionPreference='Stop'
$root="$PSScriptRoot\..\src"
$base=[IO.File]::ReadAllText("$PSScriptRoot\baseline301.cs.txt").Replace('class DesktopGuard','class Baseline')
$perf=@"
public static class PairBenchmark {
 public static void Run() {
   var monitor=new ViaProxy.TcpMonitor();
   for(int i=0;i<20;i++){ViaProxy.Baseline.DirectConnection();monitor.DirectConnection();}
   var proc=System.Diagnostics.Process.GetCurrentProcess();
   for(int round=0;round<4;round++){
    bool old=round==0||round==3;
    int count=old?15:30;
    int interval=old?1000:500;
    GC.Collect();GC.WaitForPendingFinalizers();GC.Collect();
    long heap=GC.GetTotalMemory(false);
    var cpu=proc.TotalProcessorTime;
    var start=System.Diagnostics.Stopwatch.StartNew();
    for(int i=1;i<=count;i++){
      if(old)ViaProxy.Baseline.DirectConnection();else monitor.DirectConnection();
      int wait=i*interval-(int)start.ElapsedMilliseconds;
      if(wait>0)System.Threading.Thread.Sleep(wait);
    }
    Console.WriteLine("old={0} checks={1} cpu_ms={2:F1} elapsed_ms={3:F1} heap_change={4}",old,count,(proc.TotalProcessorTime-cpu).TotalMilliseconds,start.Elapsed.TotalMilliseconds,GC.GetTotalMemory(false)-heap);
   }
   monitor.Dispose();
 }
}
"@
Add-Type -TypeDefinition ([IO.File]::ReadAllText("$root\Bridge.cs")+$base+[IO.File]::ReadAllText("$root\DesktopGuard.cs")+[IO.File]::ReadAllText("$root\TcpMonitor.cs")+$perf)
[PairBenchmark]::Run()
