# Building Claude via Proxy

The release number lives in `VERSION`. Never build from a user's installation directory. The build inputs are the checked-in source, templates and artwork only.

## Windows

Run `python build.py` from the repository root with Python 3.9+. The build produces `install.ps1` and the matching `run.ps1` with SHA-256 pinned. The launcher embeds the relay and must keep its literal here-string boundary compatible with earlier updaters. Run the PowerShell tests under Windows PowerShell 5.1, then `python tests/http_tunnel.py` and `python tests/socks5.py`. To verify an actual signed package, set `CVP_TEST_MSIX` to an existing Claude MSIX for the test machine. Tests never install the vendor app.

## macOS

With Go 1.23+ on PATH and Python 3.9+, run `python build_macos.py`. The release build uses Go 1.27.5, no external modules, CGO disabled, trimmed paths and no VCS metadata. Both Mach-O files are placed under `dist/`. Publish the generated launcher script and both binaries together. Changing the toolchain can change the hashes.

Run `go test ./...` and `go vet ./...` under `macos/`. On macOS run `go test -race ./...` as well. `CVP_TEST_ZIP` optionally points to a real Claude universal archive. Set `CVP_TEST_LOOPBACK_PORT` only for a controlled local HTTP proxy when intentionally running a live test against Cloudflare and Anthropic.

Before promoting the Mac beta, test a clean install and upgrade on both architectures, verify the Keychain prompt, run a live proxy check and launch, exercise Quit and a Claude update, test unavailable proxies and country mismatch, check the downloaded app signature, and remove the profile. There is no Mac system traffic filter.

## Publishing

Check the Bash syntax, both README commands and all SHA-256 values. Keep `mac-desktop.sh` in LF. Release assets must include `install.ps1`, `mac-desktop.sh`, `cvp-darwin-amd64` and `cvp-darwin-arm64`. Publish the versioned assets before promoting the matching main branch. Test the download URLs against the public release.
