# Step 1: Plan Network and Storage

Use a reserved DHCP address for both machines. Manage reservations from the router at [http://192.168.1.254/](http://192.168.1.254/). Record these values before starting:

```text
MiniPC hostname: aurora
MiniPC address: 192.168.1.150
NAS hostname: EISENGATE
NAS address: 192.168.1.100
LAN domain: home.arpa
```

Use your real addresses instead of these examples. In the router interface, open the DHCP clients, LAN, or address-reservation page, identify `aurora` and `EISENGATE` by their MAC addresses, and reserve their current addresses. Configure the reservation in the router, not only with a static address inside Ubuntu. After saving, renew the DHCP lease or reboot each device and verify the address before continuing.

A DHCP reservation does not guarantee that the router publishes the hostname in local DNS. If `ssh ttelge@aurora` stops resolving after the reservation, first test the fixed address:

```powershell
ssh ttelge@192.168.1.150
nslookup aurora
nslookup aurora.home.arpa
```

Run those as separate commands at the normal PowerShell prompt (`PS C:\>`). If you start interactive `nslookup` by entering only `nslookup`, the prompt changes to `>`. At that prompt, type `aurora` or `aurora.home.arpa` directly; do not type `nslookup aurora` again. Leave interactive mode with `exit`.

If the IP connection works but `nslookup` fails, enable the router's local DNS or hostname-registration option and use the router's advertised LAN domain. Try `ssh ttelge@aurora.home.arpa` after the DNS record appears. On Windows, clear a stale resolver cache with:

```powershell
ipconfig /flushdns
```

Your router may support DHCP reservations without supporting custom LAN DNS records. In that case, `nslookup aurora` will continue to return `Non-existent domain` even though the reservation is correct. Check the router's LAN/DHCP page for a setting named **local DNS**, **hostname registration**, **DNS host mapping**, or **static host**. A DHCP reservation alone is not a DNS record. Verify the actual assignment independently:

```powershell
Test-NetConnection 192.168.1.150 -Port 22
Resolve-DnsName aurora -ErrorAction SilentlyContinue
```

If hostname registration worked before creating the reservation, the router may have retained the old dynamic lease separately from the new reserved lease. In the router UI, remove the old `aurora` client/lease entry, temporarily remove and recreate the reservation for the MiniPC's MAC address, then reboot `aurora` so it requests a fresh lease. Do not change the reserved address. On `aurora`, confirm the hostname and renew DHCP. Rebooting the MiniPC after removing the old lease is the most reliable option. If `dhclient` is installed, you can renew without a reboot:

```bash
hostnamectl --static
sudo hostnamectl set-hostname aurora
command -v dhclient && sudo dhclient -r && sudo dhclient
ip -br address
```

The router should show the MiniPC's MAC address, hostname `aurora`, and reserved address `192.168.1.150` as one client entry. If the router has a separate **Register DHCP hostnames in local DNS** or **DNS host mapping** switch, enable it. Then from Windows clear the resolver cache and query the router again:

```powershell
ipconfig /flushdns
nslookup aurora 192.168.1.254
```

If the router's port-forwarding page requires a discovered hostname, make Ubuntu send `aurora` as its DHCP hostname. On `aurora`, inspect the active network backend first:

```bash
hostnamectl --static
nmcli general status 2>/dev/null || true
networkctl status --no-pager 2>/dev/null | head -30
```

If `nmcli` shows an active connection, set the DHCP hostname on that connection. Replace `WIRED_CONNECTION` with the name shown by `nmcli connection show --active`:

```bash
nmcli connection show --active
sudo nmcli connection modify "WIRED_CONNECTION" ipv4.dhcp-hostname aurora ipv6.dhcp-hostname aurora
sudo nmcli connection up "WIRED_CONNECTION"
```

If `nmcli` is unavailable and Ubuntu is using netplan with systemd-networkd, edit the existing wired interface in `/etc/netplan/*.yaml` and add these DHCP overrides under that interface. Preserve the existing renderer, interface name, and indentation:

```yaml
network:
	version: 2
	renderer: networkd
	ethernets:
		eno1:                    # Replace eno1 with the name from `ip -br link`.
			dhcp4: true
			dhcp6: true
			dhcp4-overrides:
				send-hostname: true
				hostname: aurora
			dhcp6-overrides:
				send-hostname: true
				hostname: aurora
```

Do not add a second `network:` block if the file already has one. In that case, keep the existing `network`, `version`, `renderer`, and `ethernets` keys, find the wired interface, and place only the `dhcp4-overrides` and `dhcp6-overrides` blocks beneath that interface alongside `dhcp4: true` and `dhcp6: true`. Find the interface name with:

```bash
ip -br link
ls -1 /etc/netplan/
```

Validate and apply the change from the local console or with an existing SSH session ready for recovery:

```bash
sudo netplan try
sudo netplan apply
```

The connection may briefly drop while it renews DHCP. If you are connected over SSH, rebooting `aurora` after saving the setting is safer:

```bash
sudo reboot
```

After `aurora` is back, remove its old entry from the router's connected-device/DHCP list, wait for the fresh lease, and confirm the new entry shows hostname `aurora`, MAC address, and `192.168.1.150`. Then open the router's port-forwarding page and select that discovered `aurora` entry. Do not create a second reservation or forward ports to the old entry.

If the router still does not show a hostname, use its **Add device manually**, **Custom service**, or equivalent option and enter the reserved IP `192.168.1.150` directly. If the router has no manual-IP option, this is a router limitation; keep using the hosts-file entry for workstation access, and consider running port forwarding on a separate router/firewall that supports explicit IP targets.

As a temporary workstation-only fallback, add this line to `C:\Windows\System32\drivers\etc\hosts` using an elevated editor:

```text
192.168.1.150 aurora
```

The hosts-file entry bypasses DNS and does not configure other devices. Prefer fixing the router's local DNS or creating an internal DNS record for `aurora.home.arpa` before relying on hostname-based connections across the LAN.

## Termius host entry

Termius may retain a literal address in the saved host entry instead of resolving the hostname again. Edit the `aurora` host in Termius and set its address to `aurora` or directly to `192.168.1.150`; remove any saved `192.168.1.139` address. If Termius still uses the old address, delete and recreate the host entry, then reconnect. Confirm the target in the connection details before trusting the session.

## Recommended storage split

SMB is convenient shared storage, but it is not a good backing store for every database workload. Use this split:

| Data | Recommended location | Reason |
| --- | --- | --- |
| MySQL data directory | MiniPC local SSD | Database locking, fsync, and latency are safer on local Linux storage |
| Immich PostgreSQL data | MiniPC local SSD | Immich's database is latency-sensitive |
| Immich photo library | Synology SMB | Large shared media collection |
| Plex media | Synology SMB | Existing media already lives on the NAS |
| Plex metadata/transcode | Local SSD where possible | Metadata databases benefit from local storage; transcodes are temporary |
| nginx site content | Synology SMB or Git checkout on local disk | Choose SMB for shared editing, Git checkout for reproducible deploys |
| Gitea repositories and attachments | MiniPC local SSD, backed up to NAS | Git operations should not depend on SMB latency |
| Home Assistant configuration and database | MiniPC local SSD, backed up to NAS | Frequent state writes and recorder history should stay on local storage |
| Backups and exports | Synology SMB | Centralized recovery target |

Do not put MySQL or PostgreSQL data directories directly on an SMB mount unless you have tested the workload and accepted the recovery risk. Persistent storage means durable data, not necessarily remote storage for every byte.
