// Windows desktop session only. No PID or executable is supplied by the caller.
namespace ViaProxy {
    public sealed class DesktopGuard : IDisposable {
        const string Family="Claude_pzs8sxrjxfjjc";
        static readonly int session=System.Diagnostics.Process.GetCurrentProcess().SessionId;
        [DllImport("kernel32.dll",CharSet=CharSet.Unicode)]
        static extern int GetPackageFamilyName(IntPtr process,ref uint length,StringBuilder name);
        [DllImport("kernel32.dll")] static extern IntPtr OpenThread(uint rights,bool inherit,uint id);
        [DllImport("kernel32.dll")] static extern uint GetProcessIdOfThread(IntPtr thread);
        [DllImport("kernel32.dll")] static extern uint SuspendThread(IntPtr thread);
        [DllImport("kernel32.dll")] static extern uint ResumeThread(IntPtr thread);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
        readonly System.Collections.Generic.List<IntPtr> paused=new System.Collections.Generic.List<IntPtr>();
        static bool Desktop(System.Diagnostics.Process p) {
            try {
                if(p.SessionId!=session || !String.Equals(p.ProcessName,"claude",StringComparison.OrdinalIgnoreCase)) return false;
                uint size=256;
                var name=new StringBuilder((int)size);
                return GetPackageFamilyName(p.Handle,ref size,name)==0 &&
                    String.Equals(name.ToString(),Family,StringComparison.OrdinalIgnoreCase);
            } catch {return false;}
        }
        // Only hold threads belonging to an independently verified Claude MSIX process.
        public int Hold() {
            if(paused.Count!=0) return paused.Count;
            foreach(var p in System.Diagnostics.Process.GetProcessesByName("claude")){
                using(p) try {
                    if(!Desktop(p))continue;
                    foreach(System.Diagnostics.ProcessThread t in p.Threads) {
                        using(t) {
                            IntPtr h=OpenThread(0x0802,false,(uint)t.Id);
                            if(h==IntPtr.Zero) continue;
                            if(GetProcessIdOfThread(h)==(uint)p.Id && !p.HasExited && SuspendThread(h)!=UInt32.MaxValue)
                                paused.Add(h);
                            else CloseHandle(h);
                        }
                    }
                }catch(InvalidOperationException){}catch(System.ComponentModel.Win32Exception){}
            }
            return paused.Count;
        }
        public void Dispose() {
            foreach(var h in paused){ResumeThread(h);CloseHandle(h);}
            paused.Clear();
        }
    }
}
