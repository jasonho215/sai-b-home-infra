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
| Tunnel `home-desktop-agent-vm` | Runs on the VM. Ingress is `ssh://127.0.0.1:22` for `home-desktop-agent-vm.cowzaap.dev`. |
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

`cloudflare/generated/orca_tunnel_token` is the cloudflared token. `cloudflare/generated/orca_service_token` is `client_id` and `client_secret`. Copy both plaintext files to the VM. Do not copy the `.enc` files, and do not decrypt on the VM.

## Preliminary checks

Run these on the Hyper-V console before `install`. The guest is Ubuntu 26.04 (`resolute`). `sshd_config.d` does not exist until `openssh-server` is installed, and `ssh.socket.d` does not exist until it is created. The script creates both, after the `dev` key is in place.

`scripts/install-orca-vm check` fails until all of these are true:

| Check | Why it blocks install |
| --- | --- |
| Ubuntu 26, `x86_64` or `aarch64` | The WARP apt suite is the Ubuntu codename. cloudflared uses the `any` suite. |
| Console session run with sudo | Install locks SSH to loopback. An SSH session would drop. |
| Whole `home-vm/` directory is on the guest | The config files are not already under `/etc`. |
| Plaintext tunnel token, one line starting with `eyJ` | `cloudflared service install` rejects a path, a `.enc` file, or a pasted fragment. |
| Plaintext service token with `client_id=` and `client_secret=` | WARP enrollment reads `/var/lib/cloudflare-warp/mdm.xml`. |
| IPv4 default route is the Hyper-V NIC | Proton, WARP, and WireGuard must be down so the bypass can save that gateway. |
| TCP 443 to `pkg.cloudflare.com`, `pkg.cloudflareclient.com`, and `github.com` | Packages, the `dev` key, and the Orca tarball come from those hosts. |

The key for `dev` is imported with `ssh-import-id gh:jasonho215` when `/home/dev/.ssh/authorized_keys` is empty. That is the same key as `~/.ssh/id_ed25519.pub` on the Mac. The script does not wait on stdin, so a Hyper-V paste cannot leave `tee` hanging.

Copy `home-vm/` to the guest, plus the two plaintext token files, then:

```sh
sudo ./scripts/install-orca-vm check \
  --tunnel-token /path/orca_tunnel_token \
  --service-token /path/orca_service_token
sudo ./scripts/install-orca-vm install \
  --tunnel-token /path/orca_tunnel_token \
  --service-token /path/orca_service_token
```

`check` changes nothing. `install` adds the apt sources, creates `dev`, imports the key, installs the tunnel, then writes the loopback SSH drop-ins. It enrolls WARP, saves the physical gateway, and installs Orca. `cloudflare-mesh` is the daemon and `warp-cli` without a desktop.

The registration email is `non_identity@cowzaap.cloudflareaccess.com`. The device profile at precedence 100 matches that email. Confirm the client is in Include mode and that `mattermost.cowzaap.dev` is on the include list. Profile changes can take about ten minutes.

`warp-cli registration show` without `--accept-tos` reports a missing registration on a new install. After `mdm.xml` is in place:

```sh
sudo systemctl restart warp-svc
sudo warp-cli --accept-tos registration show
sudo warp-cli --accept-tos status
```

`registration show` should list `non_identity@cowzaap.cloudflareaccess.com`, and `status` should report `Connected`. A missing registration after the restart means `mdm.xml` was absent when `warp-svc` started, or the Service Auth enrollment policy is not attached.

## ProtonVPN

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

`install` puts the headless server on loopback. The pairing address is `127.0.0.1`, and `--refuse-public` rejects any other client. Pair from the console after the script finishes:

```sh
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

## Orca Mobile

`home-desktop-agent-vm-orca.cowzaap.dev` is a private hostname on the same tunnel. It has no public DNS record. The phone resolves it only while the Cloudflare One app is connected to the `cowzaap` team. Gateway asks `cloudflared` on the VM to resolve that name, and the answer must be the VM's own IPv4 address. `127.0.0.1` is refused, which is the "did not answer in 25 seconds" failure and WebSocket close code 1006.

The path is `ws://home-desktop-agent-vm-orca.cowzaap.dev:6768`. WARP encrypts the phone's traffic to Cloudflare, and the tunnel encrypts the rest. Orca speaks plain WebSocket, so this is not `wss://`.

On the VM, point the name at the current address and listen on every interface. `--refuse-public` still rejects a public source address.

```sh
ip=$(ip -4 route get 1.1.1.1 | awk '{ for (i = 1; i <= NF; i++) if ($i == "src") print $(i + 1) }')
sudo sed -i '/home-desktop-agent-vm-orca\.cowzaap\.dev$/d' /etc/hosts
printf '%s home-desktop-agent-vm-orca.cowzaap.dev\n' "$ip" | sudo tee -a /etc/hosts >/dev/null
sudo sed -i 's/--bind 127.0.0.1/--bind 0.0.0.0/' /etc/systemd/system/orca-serve.service
sudo systemctl daemon-reload
sudo systemctl restart orca-serve
sudo -u dev /opt/orca-server/bin/orca-ide pair --mobile --address ws://home-desktop-agent-vm-orca.cowzaap.dev:6768
```

Open Orca Mobile, choose **Pair**, and scan the QR code. Run the `ip=` lines again if the Hyper-V address changes.
