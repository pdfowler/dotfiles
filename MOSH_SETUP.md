# Mosh (Mobile Shell) setup (VPN-first)

This repo installs `mosh` via the dotfiles bootstrap (see `install.sh` → `config/shell/software.sh`).

Mosh is best used **over a VPN** (e.g., Tailscale/WireGuard). That lets you keep UDP ports closed to the public internet while still getting Mosh’s resilience (survives sleep, IP changes, spotty networks).

## 1) Install on the host(s)

Run the dotfiles installer on any machine you want to *accept* Mosh connections:

```bash
cd ~/Development/dotfiles
./install.sh
```

Or install just Mosh directly:

```bash
brew install mosh
```

Verify:

```bash
mosh --version
mosh-server --version
```

## 2) Make sure your VPN connectivity works

- Confirm your phone and the host are on the same VPN (e.g., Tailscale shows both devices connected).
- Use the host’s **VPN IP** (often `100.x.y.z` for Tailscale), not the LAN IP, when you’re away from home.

## 3) (Recommended) Use SSH keys, not passwords

If you use Moshi’s “Easy Pair” flow, treat it like “install this device’s SSH public key into `~/.ssh/authorized_keys` on the host”.

If you prefer doing it manually:

1. Generate a key on your client device (phone/app) or your laptop
2. Add the public key to the host:
   - `~/.ssh/authorized_keys`

## 4) Connect from iOS (Moshi app)

In Moshi, create a connection:

- **Host:** the host’s VPN IP (e.g., Tailscale `100.x.x.x`)
- **Port:** `22` (SSH)
- **Auth:** Key File (preferred) or password
- **Connection Type:** `Auto` (uses Mosh if available) or `Mosh`

Notes:

- First connection typically bootstraps over SSH, then switches to Mosh/UDP.
- Because you’re on VPN, you generally do **not** need to open any UDP ports on your router/firewall to the public internet.

## 5) Troubleshooting

If SSH works but Mosh fails:

- Ensure `mosh-server` exists on the host: `which mosh-server`
- Check that UDP is allowed **on the VPN interface** (Tailscale ACLs / firewall rules)
- Try running Mosh from a laptop first to isolate “app vs network”:

```bash
mosh user@100.x.y.z
```

