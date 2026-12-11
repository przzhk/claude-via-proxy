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
        readonly string auth;
        readonly TcpListener listener;
        readonly SemaphoreSlim slots = new SemaphoreSlim(96);
        public int Tunnels;
        public volatile int LastStatus;
        public int Port { get { return ((IPEndPoint)listener.LocalEndpoint).Port; } }
        readonly bool tls;
        public Bridge(string ip,int port,string user,string password,int local,bool useTls) {
            tls=useTls;
            endpoint = new IPEndPoint(IPAddress.Parse(ip),port);
            auth = String.IsNullOrEmpty(user) ? "" : "Proxy-Authorization: Basic " +
                Convert.ToBase64String(Encoding.UTF8.GetBytes(user+":"+password)) + "\r\n";
            listener = new TcpListener(IPAddress.Loopback,local);
            listener.ExclusiveAddressUse = true;
            listener.Start();
            listener.BeginAcceptTcpClient(Accept,null);
        }
        public void Dispose() { listener.Stop(); }
        void Accept(IAsyncResult ar) {
            TcpClient client = null;
            try {
                client = listener.EndAcceptTcpClient(ar);
                listener.BeginAcceptTcpClient(Accept,null);
                if (!slots.Wait(0)) { client.Close(); return; }
                Serve(client);
            } catch { if (client != null) client.Close(); }
        }
        // Do not buffer beyond the header boundary: the next bytes can be TLS.
        static string FirstLine(Stream stream) {
            var buf = new byte[16384];
            for (int n=0;n<buf.Length;n++) {
                int c=stream.ReadByte();
                if (c<0) break;
                buf[n]=(byte)c;
                if (n>=3 && c==10 && buf[n-1]==13 && buf[n-2]==10 && buf[n-3]==13)
                    return Encoding.ASCII.GetString(buf,0,n+1).Split('\r')[0];
            }
            throw new InvalidDataException();
        }
        static void Send(Stream stream,string message) {
            byte[] b=Encoding.ASCII.GetBytes(message);
            stream.Write(b,0,b.Length);
        }
        async void Serve(TcpClient client) {
            bool opened=false;
            try {
                client.ReceiveTimeout=10000;
                NetworkStream local=client.GetStream();
                string[] request=FirstLine(local).Split(' ');
                if(request.Length!=3 || request[0]!="CONNECT") {
                    Send(local,"HTTP/1.1 405 Method Not Allowed\r\nConnection: close\r\n\r\n");
                    return;
                }
                string authority=request[1];
                if(!System.Text.RegularExpressions.Regex.IsMatch(authority,
                    @"\A(?:[A-Za-z0-9._-]+|\[[0-9A-Fa-f:]+\]):[0-9]{1,5}\z")) return;
                using(var upstream=new TcpClient(endpoint.AddressFamily)) {
                    var dial=upstream.ConnectAsync(endpoint.Address,endpoint.Port);
                    if(await Task.WhenAny(dial,Task.Delay(9000))!=dial) throw new TimeoutException();
                    await dial;
                    upstream.ReceiveTimeout=10000;
                    Stream remote=upstream.GetStream();
                    if(tls) {
                        var secure=new System.Net.Security.SslStream(remote,false);
                        secure.AuthenticateAsClient(endpoint.Address.ToString());
                        remote=secure;
                    }
                    Send(remote,"CONNECT "+authority+" HTTP/1.1\r\nHost: "+authority+"\r\n"+auth+"\r\n");
                    string[] response=FirstLine(remote).Split(' ');
                    int status=int.Parse(response[1]);
                    LastStatus=status;
                    if(status<200 || status>=300) throw new IOException();
                    client.ReceiveTimeout=upstream.ReceiveTimeout=0;
                    Send(local,"HTTP/1.1 200 Connection Established\r\n\r\n");
                    opened=true;
                    Interlocked.Increment(ref Tunnels);
                    var outbound=local.CopyToAsync(remote);
                    var inbound=remote.CopyToAsync(local);
                    await Task.WhenAny(outbound,inbound);
                    upstream.Close();
                    client.Close();
                    await Task.WhenAll(outbound,inbound);
                }
            } catch (Exception error) {
                if (!opened && LastStatus == 0) {
                    if (error is System.Security.Authentication.AuthenticationException) LastStatus=-1;
                    else if (error is TimeoutException) LastStatus=-2;
                    else if (error is SocketException) LastStatus=-3;
                }
                if(!opened) try { Send(client.GetStream(),"HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\n\r\n"); } catch {}
            } finally { client.Close(); slots.Release(); }
        }
    }
}
