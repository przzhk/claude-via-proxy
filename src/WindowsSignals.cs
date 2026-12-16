namespace ViaProxy {
    // Borrow the existing process handle. The Process object outlives this wait handle.
    public sealed class ExitSignal : WaitHandle {
        public ExitSignal(System.Diagnostics.Process app){
            SafeWaitHandle=new Microsoft.Win32.SafeHandles.SafeWaitHandle(app.Handle,false);
        }
    }

    // Keep an outstanding notification for each firewall store, including between audits.
    public sealed class RuleSignal : IDisposable {
        [DllImport("advapi32.dll")]
        static extern int RegNotifyChangeKeyValue(
            Microsoft.Win32.SafeHandles.SafeRegistryHandle key, bool tree, uint changes,
            Microsoft.Win32.SafeHandles.SafeWaitHandle signal,bool async);
        readonly Microsoft.Win32.RegistryKey key;
        public readonly AutoResetEvent Signal=new AutoResetEvent(false);
        public RuleSignal(bool policy){
            string path=policy ? @"SOFTWARE\Policies\Microsoft\WindowsFirewall\FirewallRules"
                : @"SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules";
            key=Microsoft.Win32.Registry.LocalMachine.OpenSubKey(path);
            if(key==null)throw new IOException("Missing firewall store");
            Arm();
        }
        public void Arm(){
            int rc=RegNotifyChangeKeyValue(key.Handle,false,0x10000000 | 0x00000004,Signal.SafeWaitHandle,true);
            if(rc!=0)throw new System.ComponentModel.Win32Exception(rc);
        }
        public void Dispose(){key.Dispose();Signal.Dispose();}
    }
}
namespace ViaProxy {
    public sealed class CodeSignal : IDisposable {
        readonly FileSystemWatcher watcher;
        readonly Timer delay;
        readonly object gate=new object();
        bool closed;
        public readonly AutoResetEvent Signal=new AutoResetEvent(false);
        public CodeSignal(string root){
            watcher=new FileSystemWatcher(root);
            delay=new Timer(Fire,null,Timeout.Infinite,Timeout.Infinite);
            watcher.IncludeSubdirectories=true;
            watcher.NotifyFilter=NotifyFilters.DirectoryName|NotifyFilters.FileName|NotifyFilters.LastWrite;
            watcher.Created+=Changed;
            watcher.Renamed+=Changed;
            watcher.Changed+=Changed;
            watcher.EnableRaisingEvents=true;
        }
        void Changed(object sender,FileSystemEventArgs e){
            if(!System.Text.RegularExpressions.Regex.IsMatch(e.Name,
                @"^claude-code(?:\\\d+(?:\.\d+){2,3}(?:\\[a-f0-9]{8,64}(?:\\claude\.exe)?)?)?$",
                System.Text.RegularExpressions.RegexOptions.IgnoreCase))return;
            lock(gate)if(!closed)delay.Change(350,Timeout.Infinite);
        }
        void Fire(object state){lock(gate)if(!closed)Signal.Set();}
        public void Dispose(){
            lock(gate){closed=true;delay.Dispose();Signal.Dispose();}
            watcher.Dispose();
        }
    }
}
