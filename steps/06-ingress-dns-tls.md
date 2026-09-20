# Step 6: Configure Ingress, DNS, DDNS, and TLS

Enable the MicroK8s ingress add-on, which provides nginx Ingress for this layout. Expose ports 80 and 443 through the router only if you need access from outside the LAN:

```bash
microk8s enable ingress
microk8s kubectl get pods -n ingress
```

Apply the tracked Traefik patch at [kubernetes/traefik-patch.yaml](../kubernetes/traefik-patch.yaml) to configure entrypoint transport timeouts (`readTimeout=0s`). Without this patch, Traefik enforces a default 60-second client read timeout on `web` and `websecure` entrypoints, causing large file uploads to fail with `502 Bad Gateway`:

```powershell
kubectl apply -f kubernetes/traefik-patch.yaml
kubectl -n ingress rollout status ds/traefik
```

Create local DNS records in your router or DNS server, for example:

```text
plex.home.arpa     -> 192.168.1.150
photos.home.arpa   -> 192.168.1.150
git.home.arpa      -> 192.168.1.150
site.home.arpa     -> 192.168.1.150
ha.home.arpa       -> 192.168.1.150
```

## ClouDNS dynamic DNS

Use the primary domain `trentontelge.com` for the dynamic DNS connection. In ClouDNS:

1. Add an `A` record for `trentontelge.com`.
2. Enable ClouDNS Dynamic DNS for that record and copy the generated update URL or API credentials.
3. The router has no built-in DDNS client, so use the host-level updater below.
4. If you later use separate A or AAAA records, add each record's DynURL to the same updater. ClouDNS provides each DynURL and example scripts from the double-arrows Dynamic DNS control for the A or AAAA record.
5. Verify that the record resolves to the current public address before requesting certificates.

Create CNAME records in ClouDNS for the services you intentionally expose, pointing them directly to `trentontelge.com`:

```text
plex.trentontelge.com       CNAME trentontelge.com
photos.trentontelge.com     CNAME trentontelge.com
git.trentontelge.com        CNAME trentontelge.com
ha.trentontelge.com         CNAME trentontelge.com
site.trentontelge.com       CNAME trentontelge.com
```

For the apex site itself, the `trentontelge.com` A/ALIAS record must point to the current home public address or to a DNS provider feature that follows it. It must not continue pointing to the old hosting provider. A CNAME such as `www.trentontelge.com -> trentontelge.com` does not redirect the apex record. Verify the public result before testing certificates:

```powershell
Resolve-DnsName trentontelge.com -Type A
curl.exe -I http://trentontelge.com
```

The HTTP response should come from the MicroK8s ingress, not an old Apache or shared-hosting server. If it still resolves to an old provider address, update the apex record in ClouDNS and wait for its TTL.

If you create separate A or AAAA records, add each record's DynURL to `/etc/cloudns/dynurls`, one URL per line. At minimum, include the DynURL for `trentontelge.com`.

### Nokia BGW320-505 limitation

The AT&T Nokia BGW320-505 on firmware 6.35.8 does not expose a documented NAT loopback, hairpin NAT, or NAT reflection switch. Its **Firewall -> NAT/Gaming** page controls inbound forwarding, but it does not control whether LAN clients can reach the gateway's public WAN address and return to an internal host. Do not enable DMZ or broad UPnP as a substitute.

Use one of these alternatives:

1. Add split-DNS records in a local DNS service so `trentontelge.com` resolves to `192.168.1.150` inside the LAN while public ClouDNS resolves it to the WAN address.
2. Run Pi-hole, AdGuard Home, or another local DNS service and configure the BGW320 DHCP settings to advertise it as the LAN DNS server.
3. Put a router/firewall that supports hairpin NAT behind the BGW320 using IP Passthrough, and create the port forwards on that downstream router.

For this single site, a local DNS override is usually simpler than replacing the gateway. Keep the public A record pointed at the WAN address; only internal DNS should return `192.168.1.150`.

Treat DDNS URLs, API keys, and tokens as secrets; do not put them in Git, Kubernetes manifests, shell history, or public documentation.

## Host-level multi-DynURL updater

Install the tracked files [scripts/cloudns-ddns](../scripts/cloudns-ddns), [systemd/cloudns-ddns.service](../systemd/cloudns-ddns.service), and [systemd/cloudns-ddns.timer](../systemd/cloudns-ddns.timer) on `aurora`. Store one DynURL per line in `/etc/cloudns/dynurls`; keep that file root-only and out of Git:

```bash
sudo install -D -m 700 scripts/cloudns-ddns /usr/local/sbin/cloudns-ddns
sudo install -D -m 600 /dev/null /etc/cloudns/dynurls
sudo install -m 644 systemd/cloudns-ddns.service /etc/systemd/system/cloudns-ddns.service
sudo install -m 644 systemd/cloudns-ddns.timer /etc/systemd/system/cloudns-ddns.timer
sudoedit /etc/cloudns/dynurls
sudo systemctl daemon-reload
sudo systemctl enable --now cloudns-ddns.timer
sudo systemctl start cloudns-ddns.service
sudo systemctl status cloudns-ddns.timer --no-pager
sudo journalctl -u cloudns-ddns.service -n 20 --no-pager
```

## Router port forwarding and public exposure

Configure port forwarding at [http://192.168.1.254/](http://192.168.1.254/) only after the ingress controller is running and the `aurora` DHCP reservation is confirmed.

Create exactly these initial forwarding rules:

| Rule | Protocol | WAN port | LAN host | LAN port | Purpose |
| --- | --- | ---: | --- | ---: | --- |
| HTTP ingress | TCP | 80 | `aurora` (`192.168.1.150`) | 80 | Optional HTTP-to-HTTPS redirects |
| HTTPS ingress | TCP | 443 | `aurora` (`192.168.1.150`) | 443 | Public TLS traffic to the nginx ingress controller |

Use the router's **Port Forwarding**, **NAT**, or **Virtual Server** page. Select TCP, not a broad `TCP/UDP` preset, unless the router cannot separate protocols. Do not use DMZ host mode, automatic port mapping/UPnP, or a broad port range. The MiniPC must keep its reserved address so these rules do not follow another device after a DHCP change.

Do not create forwarding rules for:

- SSH, TCP 22
- Kubernetes API, TCP 16443
- Kubelet, TCP 10250
- SMB, TCP 445 or 139 and NetBIOS ports
- MySQL, TCP 3306
- Synology administration, DSM, or any NAS management port
- MicroK8s, Gitea, Plex, Immich, or Home Assistant service ports directly

Those services should be reached through the nginx Ingress over 443, or through a VPN. Never publish a NodePort directly when an Ingress host can provide the required routing and TLS boundary.

Only create public Ingress resources for services that genuinely need Internet access. A reasonable default is to keep `git.trentontelge.com` and `ha.trentontelge.com` private, and expose them through WireGuard or Tailscale instead. If Plex or Immich must be reachable publicly, require strong application authentication, keep the applications updated, and expose only their intended HTTPS hostname through Ingress. Do not assume that a TLS certificate or reverse proxy replaces application authentication.

Use a VPN for SSH, the Kubernetes dashboard/API, Gitea administration, Home Assistant, NAS administration, and other operator-only interfaces. WireGuard can run on the router or MiniPC; Tailscale can run on the MiniPC or as a Kubernetes workload. Keep at least one management path that does not depend on the Kubernetes workloads, such as SSH to Ubuntu or a router-hosted VPN.

After saving the rules, verify from a device outside the home network, such as a phone using cellular data:

```bash
curl -I http://site.trentontelge.com
curl -I https://site.trentontelge.com
```

Confirm that HTTP reaches the ingress controller and redirects, and that HTTPS presents the expected certificate. From inside the LAN, testing the public name may fail if the router lacks NAT loopback/hairpin support; test the internal DNS name separately or use an external connection. Review the router's connection logs and remove any forwarding rule that is not required.

## TLS certificate management

Do not buy ClouDNS HTTP API access. Issue certificates with cert-manager HTTP-01, installed from [kubernetes/cert-manager](../kubernetes/cert-manager) (not the MicroK8s addon). Let's Encrypt reaches TCP 80 on the public hostname; overlay `hostAliases` make the in-cluster self-check use `192.168.1.150` so the BGW320 hairpin gap does not matter. Add each new public hostname to that overlay before requesting its certificate.

Follow the apply order in [steps/07-deploy-workloads.md](07-deploy-workloads.md).

Never expose the Kubernetes API or the Synology SMB service to the Internet.
