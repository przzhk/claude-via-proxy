"""Windows loopback integration test, no credentials or Internet required."""
from pathlib import Path
import socket
import subprocess
import time

root = Path(__file__).resolve().parents[1]
ps = r"""
$ErrorActionPreference='Stop'
Add-Type -Path .\src\Bridge.cs
$a=[ViaProxy.Bridge]::new('127.0.0.1',PORT,'','',0,'socks5',$false)
$b=[ViaProxy.Bridge]::new('127.0.0.1',PORT,'alice','p@ss',0,'socks5',$false)
Write-Output "$($a.Port) $($b.Port)"
$null=[Console]::ReadLine()
$a.Dispose()
$b.Dispose()
"""

def read(s, n):
    buf = b''
    while len(buf) < n:
        chunk = s.recv(n - len(buf))
        if not chunk:
            raise EOFError
        buf += chunk
    return buf

def exercise(server, local, auth, host, addr, reply, failure=None):
    with socket.create_connection(('127.0.0.1',local),timeout=5) as client:
        client.sendall(f'CONNECT {host}:443 HTTP/1.1\r\nHost: {host}\r\n\r\n'.encode())
        peer,_ = server.accept()
        with peer:
            peer.settimeout(5)
            method = 2 if auth else 0
            assert read(peer,3) == bytes([5,1,method])
            peer.sendall(bytes([5,255 if failure=='method' else method]))
            if auth and failure!='method':
                assert read(peer,12)==b'\x01\x05alice\x04p@ss'
                peer.sendall(bytes([1,int(failure=='password')]))
            if failure not in ('method','password'):
                expected=b'\x05\x01\x00'+addr+b'\x01\xbb'
                assert read(peer,len(expected))==expected
                packet=bytes([5,2 if failure=='denied' else 0,0])+reply+b'\x00\x00'
                if failure:
                    peer.sendall(packet)
                else:
                    for byte in packet:
                        peer.sendall(bytes([byte]))
                        time.sleep(.001)
            header=b''
            while not header.endswith(b'\r\n\r\n'):
                header+=read(client,1)
            assert header.startswith(b'HTTP/1.1 502' if failure else b'HTTP/1.1 200'),header
            if not failure:
                client.sendall(b'hello')
                assert read(peer,5)==b'hello'
                peer.sendall(b'world')
                assert read(client,5)==b'world'

with socket.socket() as listener:
    listener.bind(('127.0.0.1',0))
    listener.listen()
    listener.settimeout(5)
    script=ps.replace('PORT',str(listener.getsockname()[1]))
    process=subprocess.Popen(['powershell.exe','-NoProfile','-Command',script],cwd=root,
                             stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    try:
        a,b=map(int,process.stdout.readline().split())
        host='demo.invalid'
        name=bytes([3,len(host)])+host.encode()
        ipv4=b'\x01\x7f\x00\x00\x01'
        ipv6=b'\x04'+b'\x00'*15+b'\x01'
        exercise(listener,a,False,host,name,ipv4)
        exercise(listener,b,True,host,name,name)
        exercise(listener,b,True,'[::1]',ipv6,ipv6)
        exercise(listener,a,False,'127.0.0.1',ipv4,name)
        for failure in ('method','password','denied'):
            exercise(listener,b,True,host,name,ipv4,failure)
        print('7 SOCKS5 tunnel cases passed')
    finally:
        process.communicate('\n',timeout=5)
