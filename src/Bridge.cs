using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Runtime.InteropServices;

namespace ViaProxy {
    [ComImport, Guid("2E941141-7F97-4756-BA1D-9DECDE894A3D"),
     InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IActivate {
        [PreserveSig] int ActivateApplication(
            [MarshalAs(UnmanagedType.LPWStr)] string app,
            [MarshalAs(UnmanagedType.LPWStr)] string args, uint flags, out uint pid);
    }
    public sealed class Bridge : IDisposable {
        public static uint Launch(string app, string args) {
            object obj = Activator.CreateInstance(Type.GetTypeFromCLSID(
                new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")));
            try {
                uint pid;
                Marshal.ThrowExceptionForHR(((IActivate)obj).ActivateApplication(app,args,0,out pid));
                return pid;
            } finally { Marshal.ReleaseComObject(obj); }
        }
        readonly IPEndPoint endpoint;
        readonly string protocol;
        readonly byte[] credentials;
        readonly TcpListener listener;
        readonly SemaphoreSlim slots = new SemaphoreSlim(96);
        readonly System.Collections.Generic.Stack<byte[]> buffers=new System.Collections.Generic.Stack<byte[]>();
        const int Chunk=32768, Retained=16;
        async Task Forward(Stream source,Stream sink) {
            byte[] data;
            lock(buffers) data=buffers.Count>0 ? buffers.Pop() : new byte[Chunk];
            try {
                for(;;) {
                    int count=await source.ReadAsync(data,0,data.Length).ConfigureAwait(false);
                    if(count==0)return;
                    await sink.WriteAsync(data,0,count).ConfigureAwait(false);
                }
            } finally {
                Array.Clear(data,0,data.Length);
                lock(buffers) if(buffers.Count<Retained) buffers.Push(data);
            }
        }
        readonly object gate = new object();
        readonly System.Collections.Generic.HashSet<TcpClient> sockets =
            new System.Collections.Generic.HashSet<TcpClient>();
        readonly Timer deadline;
        long expires;
        volatile bool verified;
        volatile bool closed;
        public bool Closed {get {return closed;}}
        public int Tunnels;
        public int Rejected;
        public volatile int LastStatus;
        public int Port { get { return ((IPEndPoint)listener.LocalEndpoint).Port; } }
        readonly Func<IPEndPoint,int,bool> permitted;
        readonly string internalHeader;
        public Bridge(string ip,int port,string user,string password,int local,string scheme,bool guarded)
            : this(ip,port,user,password,local,scheme,guarded,null,null) {}
        public Bridge(string ip,int port,string user,string password,int local,string scheme,bool guarded,
                      Func<IPEndPoint,int,bool> validate,string token) {
            permitted=validate;
            if(validate!=null){
                if(String.IsNullOrEmpty(token))throw new ArgumentException("Missing session token");
                internalHeader="\r\nX-CVP-Session: "+token+"\r\n";
            }
            protocol=scheme.ToLowerInvariant();
            if(protocol!="http" && protocol!="https" && protocol!="socks5")
                throw new ArgumentException("Unsupported proxy protocol");
            endpoint = new IPEndPoint(IPAddress.Parse(ip),port);
            if(!String.IsNullOrEmpty(user)) {
                credentials=protocol=="socks5" ? SocksCredentials(user,password) :
                    Encoding.ASCII.GetBytes("Proxy-Authorization: Basic " +
                        Convert.ToBase64String(Encoding.UTF8.GetBytes(user+":"+password)) + "\r\n");
            }
            listener = new TcpListener(IPAddress.Loopback,local);
            listener.ExclusiveAddressUse = true;
            verified=!guarded;
            if(guarded) deadline=new Timer(CheckDeadline,null,Timeout.Infinite,Timeout.Infinite);
            listener.Start();
            listener.BeginAcceptTcpClient(Accept,null);
        }
        public void Renew(int seconds) {
            lock(gate) {
                if(closed || deadline==null || seconds<1 || seconds>50) throw new InvalidOperationException();
                expires=DateTime.UtcNow.AddSeconds(seconds).Ticks;
                verified=true;
                deadline.Change(seconds*1000,Timeout.Infinite);
            }
        }
        void CheckDeadline(object state) {
            lock(gate) {
                if(closed) return;
                long remaining=(expires-DateTime.UtcNow.Ticks)/TimeSpan.TicksPerMillisecond;
                if(remaining<=0) Dispose();
                else deadline.Change((int)Math.Min(remaining,50000L),Timeout.Infinite);
            }
        }
        bool Track(TcpClient socket) {
            lock(gate) {
                if(closed || (verified && deadline!=null && DateTime.UtcNow.Ticks>=expires)) return false;
                sockets.Add(socket);
                return true;
            }
        }
        public void Dispose() {
            lock(gate) {
                if(closed) return;
                closed=true;
                if(deadline!=null) deadline.Dispose();
                listener.Stop();
                foreach(var socket in sockets) try {socket.Close();} catch {}
                sockets.Clear();
            }
        }
        void Accept(IAsyncResult ar) {
            TcpClient client = null;
            try {
                client = listener.EndAcceptTcpClient(ar);
                listener.BeginAcceptTcpClient(Accept,null);
                if (!slots.Wait(0)) { client.Close(); return; }
                Serve(client);
            } catch { if (client != null) client.Close(); }
        }
        // Parse headers in blocks. A TCP read may include the first TLS record.
        static string FirstLine(Stream stream, out ArraySegment<byte> tail, string required = null) {
            byte[] buf=new byte[2048];
            int used=0, first=-1;
            while(used<16384) {
                if(used==buf.Length) Array.Resize(ref buf,buf.Length*2);
                int count=stream.Read(buf,used,buf.Length-used);
                if(count==0) break;
                int end=used+count;
                for(int i=used;i<end;i++) {
                    if(first<0 && buf[i]==13) first=i;
                    if(i>=3 && buf[i]==10 && buf[i-1]==13 && buf[i-2]==10 && buf[i-3]==13) {
                        tail=new ArraySegment<byte>(buf,i+1,end-i-1);
                        if(required!=null && Encoding.ASCII.GetString(buf,0,i+1).IndexOf(required,StringComparison.Ordinal)<0)
                            throw new UnauthorizedAccessException();
                        return Encoding.ASCII.GetString(buf,0,first);
                    }
                }
                used=end;
            }
            throw new InvalidDataException();
        }
        static void Send(Stream stream,string message) {
            byte[] b=Encoding.ASCII.GetBytes(message);
            stream.Write(b,0,b.Length);
        }
        static byte[] SocksCredentials(string user,string password) {
            byte[] u=Encoding.UTF8.GetBytes(user), p=Encoding.UTF8.GetBytes(password);
            if(u.Length>255 || p.Length<1 || p.Length>255) throw new ArgumentException("SOCKS5 credentials must be 1-255 bytes");
            byte[] packet=new byte[3+u.Length+p.Length];
            packet[0]=1;
            packet[1]=(byte)u.Length;
            u.CopyTo(packet,2);
            packet[2+u.Length]=(byte)p.Length;
            p.CopyTo(packet,3+u.Length);
            return packet;
        }
        static byte[] ReadExact(Stream s,int count) {
            byte[] data=new byte[count];
            for(int pos=0;pos<count;) {
                int n=s.Read(data,pos,count-pos);
                if(n==0) throw new EndOfStreamException();
                pos+=n;
            }
            return data;
        }
        void Fail(int status) {
            LastStatus=status;
            throw new InvalidDataException();
        }
        // RFC 1928 CONNECT only. Never resolve a destination hostname on this computer.
        void OpenSocks(Stream s,string host,int port) {
            byte method=(byte)(credentials==null ? 0 : 2);
            s.Write(new byte[]{5,1,method},0,3);
            var greeting=ReadExact(s,2);
            if(greeting[0]!=5) Fail(-10);
            if(greeting[1]!=method) Fail(-11);
            if(credentials!=null) {
                s.Write(credentials,0,credentials.Length);
                var auth=ReadExact(s,2);
                if(auth[0]!=1 || auth[1]!=0) Fail(-12);
            }
            IPAddress ip;
            using(var request=new MemoryStream()) {
                request.Write(new byte[]{5,1,0},0,3);
                if(IPAddress.TryParse(host,out ip)) {
                    byte[] address=ip.GetAddressBytes();
                    request.WriteByte((byte)(address.Length==4 ? 1 : 4));
                    request.Write(address,0,address.Length);
                } else {
                    byte[] domain=Encoding.ASCII.GetBytes(host);
                    if(domain.Length==0 || domain.Length>255) Fail(-10);
                    request.WriteByte(3);
                    request.WriteByte((byte)domain.Length);
                    request.Write(domain,0,domain.Length);
                }
                request.WriteByte((byte)(port>>8));
                request.WriteByte((byte)(port&255));
                request.WriteTo(s);
            }
            var reply=ReadExact(s,4);
            if(reply[0]!=5 || reply[2]!=0) Fail(-10);
            if(reply[1]!=0) Fail(-100-reply[1]);
            int size=reply[3]==1 ? 4 : reply[3]==4 ? 16 : reply[3]==3 ? ReadExact(s,1)[0] : 0;
            if(size==0) Fail(-10);
            ReadExact(s,size+2);
            LastStatus=200;
        }
        Stream OpenTunnel(Stream remote,string authority,int separator,int port,out ArraySegment<byte> tail) {
            tail=default(ArraySegment<byte>);
            if(protocol=="socks5") {
                OpenSocks(remote,authority.Substring(0,separator).Trim('[',']'),port);
                return remote;
            }
            if(protocol=="https") {
                var secure=new System.Net.Security.SslStream(remote,false);
                secure.AuthenticateAsClient(endpoint.Address.ToString());
                remote=secure;
            }
            Send(remote,"CONNECT "+authority+" HTTP/1.1\r\nHost: "+authority+"\r\n");
            if(credentials!=null) remote.Write(credentials,0,credentials.Length);
            Send(remote,"\r\n");
            string[] response=FirstLine(remote,out tail).Split(' ');
            int status=int.Parse(response[1]);
            LastStatus=status;
            if(status<200 || status>=300) throw new IOException();
            return remote;
        }
        async void Serve(TcpClient client) {
            bool opened=false;
            TcpClient tracked=null;
            try {
                if(!Track(client)) return;
                client.ReceiveTimeout=10000;
                NetworkStream local=client.GetStream();
                ArraySegment<byte> requestTail, responseTail;
                bool internalOnly=permitted!=null && !permitted((IPEndPoint)client.Client.RemoteEndPoint,Port);
                string[] request=FirstLine(local,out requestTail,internalOnly?internalHeader:null).Split(' ');
                if(request.Length!=3 || request[0]!="CONNECT") {
                    Send(local,"HTTP/1.1 405 Method Not Allowed\r\nConnection: close\r\n\r\n");
                    return;
                }
                string authority=request[1];
                if(internalOnly && authority!="www.cloudflare.com:443" && authority!="api.anthropic.com:443" &&
                   authority!="api.github.com:443" && authority!="raw.githubusercontent.com:443")return;
                if(!verified && authority!="www.cloudflare.com:443") return;
                if(!System.Text.RegularExpressions.Regex.IsMatch(authority,
                    @"\A(?:[A-Za-z0-9._-]+|\[[0-9A-Fa-f:]+\]):[0-9]{1,5}\z")) return;
                int separator=authority.LastIndexOf(':');
                int port=int.Parse(authority.Substring(separator+1));
                if(port<1 || port>65535) return;
                using(var upstream=new TcpClient(endpoint.AddressFamily)) {
                    tracked=upstream;
                    if(!Track(upstream)) return;
                    var dial=upstream.ConnectAsync(endpoint.Address,endpoint.Port);
                    if(await Task.WhenAny(dial,Task.Delay(9000))!=dial) throw new TimeoutException();
                    await dial;
                    upstream.ReceiveTimeout=10000;
                    Stream remote=OpenTunnel(upstream.GetStream(),authority,separator,port,out responseTail);
                    client.ReceiveTimeout=upstream.ReceiveTimeout=0;
                    Send(local,"HTTP/1.1 200 Connection Established\r\n\r\n");
                    opened=true;
                    Interlocked.Increment(ref Tunnels);
                    if(responseTail.Count!=0) local.Write(responseTail.Array,responseTail.Offset,responseTail.Count);
                    if(requestTail.Count!=0) remote.Write(requestTail.Array,requestTail.Offset,requestTail.Count);
                    var outbound=Forward(local,remote);
                    var inbound=Forward(remote,local);
                    await Task.WhenAny(outbound,inbound);
                    upstream.Close();
                    client.Close();
                    await Task.WhenAll(outbound,inbound);
                }
            } catch (UnauthorizedAccessException) {
                Interlocked.Increment(ref Rejected);
                try { Send(client.GetStream(),"HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n"); } catch {}
            } catch (Exception error) {
                if (!opened && LastStatus == 0) {
                    if (error is System.Security.Authentication.AuthenticationException) LastStatus=-1;
                    else if (error is TimeoutException) LastStatus=-2;
                    else if (error is SocketException) LastStatus=-3;
                }
                if(!opened) try { Send(client.GetStream(),"HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\n\r\n"); } catch {}
            } finally {
                lock(gate){sockets.Remove(client);if(tracked!=null) sockets.Remove(tracked);}
                client.Close();
                slots.Release();
            }
        }
    }
}
