# Step 2: Install and Secure Ubuntu

## Install Ubuntu Server on the MiniPC

Install Ubuntu Server 24.04 LTS from the official installer. During installation:

1. Give the machine the hostname `aurora`.
2. Connect it to the wired LAN if possible.
3. Create a non-root administrator account.
4. Enable **OpenSSH server** when offered.
5. Install to the MiniPC SSD using the whole disk unless you have a specific partitioning plan.
6. Do not expose SSH directly to the Internet.

From your workstation, connect:

```bash
ssh your-admin-user@aurora
```

Verify the connection before continuing:

```bash
hostnamectl
ip -br address
lsblk
```

If SSH was not installed during setup, use the local console once:

```bash
sudo apt update
sudo apt install -y openssh-server
sudo systemctl enable --now ssh
```

## Harden and update Ubuntu

Run these commands over SSH:

```bash
sudo apt update
sudo apt full-upgrade -y
sudo apt install -y curl ca-certificates git vim qemu-guest-agent unattended-upgrades cifs-utils nfs-common jq
sudo hostnamectl set-hostname aurora
sudo systemctl enable --now unattended-upgrades
```

Use SSH keys from your workstation. On a Linux/macOS workstation, generate a key if needed and install it with:

```bash
ssh-keygen -t ed25519
ssh-copy-id your-admin-user@aurora
```

If `~/.ssh` does not exist on the MiniPC, create it while logged in as the target administrator:

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh
touch ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

On Windows, use the OpenSSH client in PowerShell to append your public key to `~/.ssh/authorized_keys` on `aurora`:

```powershell
Get-Content -Raw "$env:USERPROFILE\.ssh\id_ed25519.pub" |
  ssh ttelge@aurora "umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys; chmod 700 ~/.ssh; chmod 600 ~/.ssh/authorized_keys"
```

Test a second SSH session using the key before disabling password login.

After key login works, apply basic SSH restrictions:

```bash
sudoedit /etc/ssh/sshd_config.d/10-homelab.conf
```

Use:

```text
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
```

Validate and reload:

```bash
sudo sshd -t
sudo systemctl reload ssh
```

Keep your current SSH session open while testing a new one. If you lock yourself out, use the local console.

Install a firewall, allowing SSH only from your LAN or management subnet:

```bash
sudo apt install -y ufw
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from 192.168.1.0/24 to any port 22 proto tcp
sudo ufw enable
sudo ufw status verbose
```

Adjust the subnet to match your network. MicroK8s and NodePort traffic will be handled later; do not broadly expose ports before deciding how ingress will work.
