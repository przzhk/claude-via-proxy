"""Exercise split headers and coalesced data via loopback, without sending anything outside."""
import socket
import subprocess
from pathlib import Path
from time import sleep

root=Path(__file__).resolve().parents[1]
ps=r"""
$ErrorActionPreference='Stop'
Add-Type -Path .\src\Bridge.cs
$b=[ViaProxy.Bridge]::new('127.0.0.1',PORT,'','',0,'http',$false)
Write-Output $b.Port
$null=[Console]::ReadLine()
$b.Dispose()
"""

def receive_until(s,end):
    data=b''
    while not data.endswith(end):
        part=s.recv(16384)
        assert part
        data+=part
    return data

with socket.socket() as srv:
    srv.bind(('127.0.0.1',0))
    srv.listen()
    srv.settimeout(4)
    cmd=ps.replace("PORT",str(srv.getsockname()[1]))
    proc=subprocess.Popen(["powershell.exe","-NoProfile","-Command",cmd],
                          cwd=root,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    try:
        port=int(proc.stdout.readline())
        for n in [1,2048,4095,15000]:
            with socket.create_connection(('127.0.0.1',port),timeout=4) as client:
                client.sendall(b'CONNECT demo.invalid:443 HTTP/1.1\r\nX: '+b'a'*n+b'\r\n\r')
                sleep(.01)
                client.sendall(b'\nPING')
                peer,_=srv.accept()
                with peer:
                    peer.settimeout(4)
                    header=receive_until(peer,b'\r\n\r\n')
                    assert header.startswith(b'CONNECT demo.invalid:443 HTTP/1.1')
                    peer.sendall(b'HTTP/1.1 200 OK\r\n\r\nHELLO')
                    assert receive_until(peer,b'PING')==b'PING'
                    peer.sendall(b'PONG')
                    assert receive_until(client,b'PONG').endswith(b'\r\n\r\nHELLOPONG')
        print('4 HTTP CONNECT cases passed')
    finally:
        proc.communicate('\n',timeout=5)
