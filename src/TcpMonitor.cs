namespace ViaProxy {
    // Owned by one watcher. Reuse IP Helper buffers and inspect only external connection owners.
    public sealed class TcpMonitor : IDisposable {
        [DllImport("iphlpapi.dll")]
        static extern uint GetExtendedTcpTable([Out] byte[] data,ref int length,bool sort,int family,int table,uint reserved);
        [DllImport("kernel32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)]
        static extern int GetPackageFamilyName(IntPtr process,ref uint length,[Out] byte[] name);
        [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint rights,bool inherit,int id);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
        [DllImport("kernel32.dll")] static extern bool ProcessIdToSessionId(int pid,out int session);
        [DllImport("kernel32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)]
        static extern bool QueryFullProcessImageNameW(IntPtr process,uint flags,StringBuilder path,ref int size);
        [StructLayout(LayoutKind.Sequential)]
        struct FileRecord {
            public uint attributes,createdLo,createdHi,accessLo,accessHi,writeLo,writeHi,volume,high,low,links,idHigh,idLow;
        }
        [DllImport("kernel32.dll")]
        static extern bool GetFileInformationByHandle(Microsoft.Win32.SafeHandles.SafeFileHandle file,out FileRecord data);
        static string Stamp(FileStream file) {
            FileRecord data;
            if(!GetFileInformationByHandle(file.SafeFileHandle,out data))return null;
            return String.Join(".",data.volume,data.idHigh,data.idLow,data.high,data.low,data.writeHi,data.writeLo);
        }
        // Verified under a read lock by the launcher after the path-specific firewall rule is active.
        readonly System.Collections.Concurrent.ConcurrentDictionary<string,string> trustedCode=
            new System.Collections.Concurrent.ConcurrentDictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        public void RegisterCode(FileStream file){
            string stamp=Stamp(file);
            if(stamp!=null)trustedCode[file.Name]=stamp;
        }
        public bool Registered(FileStream file){
            string stamp;
            return trustedCode.TryGetValue(file.Name,out stamp) && stamp==Stamp(file);
        }
        readonly StringBuilder socketImage=new StringBuilder(1024);
        public int CodeConnections;
        bool DesktopCode(IntPtr process){
            int length=socketImage.Capacity;
            if(!QueryFullProcessImageNameW(process,0,socketImage,ref length))return false;
            string path=socketImage.ToString();
            if(!trustedCode.ContainsKey(path))return false;
            try {
                using(var stream=File.Open(path,FileMode.Open,FileAccess.Read,FileShare.Read|FileShare.Delete)){
                    if(!Registered(stream))return false;
                    Interlocked.Increment(ref CodeConnections);
                    return true;
                }
            } catch(IOException){return false;}
              catch(UnauthorizedAccessException){return false;}
        }
        const string Family="Claude_pzs8sxrjxfjjc";
        readonly int session=System.Diagnostics.Process.GetCurrentProcess().SessionId;
        readonly byte[] familyName=new byte[512];
        readonly System.Collections.Generic.HashSet<int> visited=new System.Collections.Generic.HashSet<int>();
        byte[] ipv4=new byte[8192],ipv6=new byte[4096];
        readonly object sync=new object();
        readonly object acceptSync=new object();
        byte[] clients=new byte[4096];
        readonly byte[] clientName=new byte[512];
        readonly ManualResetEvent signal=new ManualResetEvent(false);
        readonly DesktopGuard protection=new DesktopGuard();
        public WaitHandle Signal {get{return signal;}}
        public bool Failed {get;private set;}
        public int Suspended {get;private set;}
        Timer timer;
        Bridge relay;
        bool disposed;
        public volatile bool Idle;
        bool IsClaude(int pid){
            return visited.Add(pid) && InPackage(pid,familyName);
        }
        bool InPackage(int pid, byte[] name){
            int ownerSession;
            if(pid<=4 || !ProcessIdToSessionId(pid,out ownerSession) || ownerSession!=session)return false;
            IntPtr handle=OpenProcess(0x1000,false,pid);
            if(handle==IntPtr.Zero)return false;
            try{
                uint n=256;

                if(GetPackageFamilyName(handle,ref n,name)==0 && n==Family.Length+1 && Encoding.Unicode.GetString(name,0,Family.Length*2)==Family)return true;
                // Only the socket admission path can admit the separately signed Desktop agent.
                return Object.ReferenceEquals(name,clientName) && DesktopCode(handle);
            }finally{CloseHandle(handle);}
        }
        public static bool Local(byte[] data,int pos,bool v6){
            if(!v6)return data[pos]==127;
            for(int i=0;i<10;i++)if(data[pos+i]!=0)return false;
            if(data[pos+10]==255 && data[pos+11]==255)return data[pos+12]==127;
            for(int i=10;i<15;i++)if(data[pos+i]!=0)return false;
            return data[pos+15]==1;
        }
        static int Query(ref byte[] data,bool v6){
            int stride=v6?56:24;
            for(int attempt=0;attempt<4;attempt++){
                int length=data.Length;
                uint status=GetExtendedTcpTable(data,ref length,false,v6?23:2,4,0);
                if(status==122 && length>0 && length<=64*1024*1024){
                    data=new byte[length+1024];continue;
                }
                if(status!=0)throw new System.ComponentModel.Win32Exception((int)status);
                int rows=BitConverter.ToInt32(data,0);
                if(rows<0 || rows>(data.Length-4)/stride)throw new InvalidDataException("TCP table length");
                return rows;
            }
            throw new IOException("TCP table changed repeatedly");
        }
        // The socket endpoint is supplied by Winsock, never by HTTP headers.
        public bool AcceptPackage(IPEndPoint source,int relayPort){
            if(!source.Address.Equals(IPAddress.Loopback))return false;
            lock(acceptSync){
                int rows=Query(ref clients,false);
                for(int i=0,p=4;i<rows;i++,p+=24){
                    if(BitConverter.ToInt32(clients,p)!=5 || BitConverter.ToUInt32(clients,p+4)!=0x0100007f ||
                       BitConverter.ToUInt32(clients,p+12)!=0x0100007f)continue;
                    if((clients[p+8]*256+clients[p+9])!=source.Port || (clients[p+16]*256+clients[p+17])!=relayPort)continue;
                    return InPackage(BitConverter.ToInt32(clients,p+20),clientName);
                }
                return false;
            }
        }
        public Bridge CreateRelay(string ip,int port,string user,string password,int local,string scheme,bool guarded,string token){
            return new Bridge(ip,port,user,password,local,scheme,guarded,AcceptPackage,token);
        }
        bool External(ref byte[] data,bool v6){
            int rows=Query(ref data,v6),stride=v6?56:24;
            for(int i=0,offset=4;i<rows;i++,offset+=stride){
                    int state=BitConverter.ToInt32(data,offset+(v6?48:0));
                    if(state!=3 && state!=5)continue;
                    if(Local(data,offset+(v6?24:12),v6))continue;
                    if(IsClaude(BitConverter.ToInt32(data,offset+stride-4)))return true;
            }
            return false;
        }
        public bool DirectConnection(){
            visited.Clear();
            return External(ref ipv4,false)||External(ref ipv6,true);
        }
        public void Start(Bridge bridge){
            lock(sync){
                if(disposed||timer!=null)throw new InvalidOperationException();
                relay=bridge;
                timer=new Timer(Check,null,0,Timeout.Infinite);
            }
        }
        void Check(object state){
            lock(sync){
                if(disposed)return;
                try{
                    if(Idle || !DirectConnection()){
                        timer.Change(500,Timeout.Infinite);
                        return;
                    }
                }catch{Failed=true;}
                // Do not wait for the PowerShell host, which may be performing a TLS check.
                try {
                    if(!Failed)Suspended=protection.Hold();
                } catch { Failed=true; }
                finally { signal.Set(); relay.Dispose(); }
            }
        }
        public void Dispose(){
            lock(sync){
                if(disposed)return;
                disposed=true;
                if(timer!=null)timer.Dispose();
                protection.Dispose();
                signal.Dispose();
            }
        }
    }
}
