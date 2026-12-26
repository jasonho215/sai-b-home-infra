# Home Orca VM

Ubuntu VM on the Windows 10 Hyper-V host. It runs the Orca server. SSH is reached only through Cloudflare Access. The VM's WARP profile can open Mattermost and Hermes. Other outbound traffic uses ProtonVPN.

```mermaid
flowchart LR
  laptop["Enrolled laptop"]
  access["Access home-desktop-agent-vm.cowzaap.dev"]
  tunnel["Tunnel home-desktop-agent-vm"]
  sshd["sshd 127.0.0.1:22"]
  orca["orca-ide serve 127.0.0.1:6768"]
  warp["WARP include"]
  proton["ProtonVPN default route"]
  mm["mattermost.cowzaap.dev"]
  hermes["agent-hermes-jasonho.cowzaap.dev"]

  laptop --> access --> tunnel --> sshd
  sshd -->|"LocalForward 6768"| orca
  warp --> mm
  warp --> hermes
  proton --> tunnel
```

`sshd` listens on loopback. cloudflared on the VM dials it. Nothing on the Windows host should forward port 22 or port 6768. Hyper-V's default switch is NAT; leave it that way and do not add an external switch that gives the VM a public address.

## Cloudflare

`cloudflare/orca.tf` adds:

| Piece | What it does |
| --- | --- |
| Tunnel `home-desktop-agent-vm` | Runs on the VM. Ingress is `ssh://localhost:22` for `home-desktop-agent-vm.cowzaap.dev`. |
| Access app `home-desktop-agent-vm` | Enrolled devices only. The VM identity is excluded. |
| Service token `home-desktop-agent-vm` | Enrolls the VM as `non_identity@cowzaap.cloudflareaccess.com`. |
| Device profile `home-desktop-agent-vm` | Include mode. WARP carries `mattermost.cowzaap.dev`, `agent-hermes-jasonho.cowzaap.dev`, and `cowzaap.cloudflareaccess.com`. |
| Gateway | That identity cannot reach `10.0.0.0/8` or any other `cowzaap.dev` site. |
| Access excludes | The same identity is removed from the Kubernetes API, the inbox, and SSH. |

Mattermost and Hermes keep the enrolled-device allow. The VM matches that allow, and the profile stops it from sending anything else into WARP.

Apply from this repo, then encrypt the new token files:

```sh
make -C cloudflare plan
make -C cloudflare apply
make -C cloudflare encrypt-all
```

`cloudflare/generated/orca_tunnel_token` is the cloudflared token. `cloudflare/generated/orca_service_token` is `client_id` and `client_secret`. Copy both to the VM from the Hyper-V console. Do not commit the plaintext files.

## VM bootstrap

Use the Hyper-V console until SSH answers. Create user `dev`, install the packages, then lock SSH to loopback.

```sh
sudo apt-get update
sudo apt-get install -y curl gnupg
curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg | sudo tee /usr/share/keyrings/cloudflare-main.gpg >/dev/null
echo "deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main" | sudo tee /etc/apt/sources.list.d/cloudflared.list
curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg | sudo gpg --yes --dearmor --output /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/cloudflare-client.list
sudo apt-get update
sudo apt-get install -y cloudflared cloudflare-mesh
```

`cloudflare-mesh` is the daemon and `warp-cli` without a desktop. Ubuntu 26.04 is a published suite.

Install the tunnel, then the loopback SSH settings from this directory:

```sh
sudo cloudflared service install "$(cat orca_tunnel_token)"
sudo install -m 0644 ssh/99-orca-dev.conf /etc/ssh/sshd_config.d/99-orca-dev.conf
sudo install -D -m 0644 systemd/ssh.socket.d/listen-local.conf /etc/systemd/system/ssh.socket.d/listen-local.conf
sudo systemctl daemon-reload
sudo systemctl restart ssh.socket ssh
```

Put your public key in `/home/dev/.ssh/authorized_keys`.

Enroll WARP with the service token. Write `/var/lib/cloudflare-warp/mdm.xml` before the first registration:

```xml
<dict>
  <key>organization</key>
  <string>cowzaap</string>
  <key>auth_client_id</key>
  <string>CLIENT_ID</string>
  <key>auth_client_secret</key>
  <string>CLIENT_SECRET</string>
  <key>service_mode</key>
  <string>warp</string>
  <key>onboarding</key>
  <false/>
  <key>auto_connect</key>
  <integer>1</integer>
</dict>
```

```sh
sudo install -d -m 0700 /var/lib/cloudflare-warp
sudo install -m 0600 mdm.xml /var/lib/cloudflare-warp/mdm.xml
sudo systemctl enable --now warp-svc
warp-cli registration show
```

The registration email is `non_identity@cowzaap.cloudflareaccess.com`. The device profile at precedence 100 matches that email. Confirm the client is in Include mode and that `mattermost.cowzaap.dev` is on the include list. Profile changes can take about ten minutes.

Save the physical gateway while ProtonVPN is disconnected, then install the bypass:

```sh
sudo install -m 0755 scripts/orca-warp-bypass /usr/local/sbin/orca-warp-bypass
sudo orca-warp-bypass save
sudo install -m 0644 systemd/orca-warp-bypass.service /etc/systemd/system/orca-warp-bypass.service
sudo systemctl enable --now orca-warp-bypass
```

Install the official Proton VPN package for Ubuntu, not the Flatpak. Sign in, leave the kill switch off, and connect. Linux split tunneling cannot exclude a domain, and the kill switch cannot run beside it. The bypass sends `warp-svc` out the physical gateway. Proton keeps the default route, so cloudflared, Orca, and everything else leave through Proton. After each Proton connect:

```sh
sudo orca-warp-bypass apply
```

Check the split:

```sh
warp-cli settings | head
getent hosts mattermost.cowzaap.dev
curl -fsS -o /dev/null -w '%{http_code}\n' https://mattermost.cowzaap.dev
curl -fsS -o /dev/null -w '%{http_code}\n' https://inbox.cowzaap.dev
```

Mattermost should pass Access. The inbox should be denied. `curl -4 https://ifconfig.me` should show a Proton address.

## Orca

Install the headless server and run it on loopback. The pairing address is `127.0.0.1`, and `--refuse-public` rejects any other client.

```sh
arch=$(uname -m | sed 's/x86_64/x64/; s/aarch64/arm64/')
base=https://github.com/stablyai/orca/releases/latest/download
curl -fsSLO "$base/orca-server-linux-$arch.tar.gz" -O "$base/orca-server-sha256sums.txt"
sha256sum --check --ignore-missing orca-server-sha256sums.txt
sudo mkdir -p /opt/orca-server
sudo tar -xzf "orca-server-linux-$arch.tar.gz" -C /opt/orca-server --strip-components=1
sudo install -m 0644 systemd/orca-serve.service /etc/systemd/system/orca-serve.service
sudo systemctl enable --now orca-serve
sudo -u dev /opt/orca-server/bin/orca-ide pair --address 127.0.0.1
```

On the laptop, `~/.ssh/config`:

```
Host orca-dev
  HostName home-desktop-agent-vm.cowzaap.dev
  User dev
  ProxyCommand cloudflared access ssh --hostname %h
  ServerAliveInterval 30

Host orca-serve
  HostName home-desktop-agent-vm.cowzaap.dev
  User dev
  ProxyCommand cloudflared access ssh --hostname %h
  LocalForward 6768 127.0.0.1:6768
  ExitOnForwardFailure yes
  SessionType none
  ServerAliveInterval 30
```

`ssh orca-dev` is the shell. `ssh -N orca-serve` is the Orca port. Paste the pairing URL into Settings, Remote Orca Servers, Add server while that forward is up. Orca SSH worktrees use the `orca-dev` host. Sign Codex, Claude, and git in on the VM. A login on the laptop does not carry over.
