"""Build both macOS launchers with a static Go toolchain, then pin the downloads."""
import hashlib
import os
from pathlib import Path
import subprocess
import struct

root=Path(__file__).resolve().parent
mac=root/'macos'
version=(root/'VERSION').read_text().strip()
out=root/'dist'
out.mkdir(exist_ok=True)
script=(mac/'install.sh.in').read_text(encoding='utf8').replace('__VERSION__',version)
def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()

for arch,field,machine in [('arm64','__ARM_SHA__',0x100000c),('amd64','__INTEL_SHA__',0x1000007)]:
    name=out/('cvp-darwin-'+arch)
    env=dict(os.environ,GOOS='darwin',GOARCH=arch,CGO_ENABLED='0',GOTOOLCHAIN='local')
    subprocess.run([os.environ.get('GO_EXE','go'),'build','-buildvcs=false','-trimpath',
                    '-ldflags=-s -w -X main.version='+version,'-o',str(name),'.'],
                   cwd=mac,env=env,check=True)
    with name.open('rb') as file:
        if struct.unpack('<II',file.read(8))!=(0xfeedfacf,machine):
            raise ValueError('wrong Mach-O architecture')
    script=script.replace(field,digest(name))
    print(name.name,digest(name))
script=script.replace('__ICON_SHA__',digest(root/'assets/claude-3d-v2.png'))
(root/'mac-desktop.sh').write_bytes(script.encode('utf8'))
