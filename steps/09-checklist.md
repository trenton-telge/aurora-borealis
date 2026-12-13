# Step 9: Repository and First-Day Checklist

## Suggested repository layout

```text
.
  README.md
  .gitignore
  kubernetes/
    synology-pv-pvc.yaml
    smb-write-test.yaml
    trentontelge.com.yaml
    letsencrypt-issuers.yaml
    cert-manager/
      kustomization.yaml
      hostaliases-patch.yaml
    immich/
      kustomization.yaml
      namespace.yaml
      library-pv-pvc.yaml
      postgres.yaml
      values.yaml
  scripts/
    cloudns-ddns
    deploy-trentontelge-cert.sh
  systemd/
    cloudns-ddns.service
    cloudns-ddns.timer
  steps/
    01-plan-network-and-storage.md
    02-install-and-secure-ubuntu.md
    03-prepare-synology.md
    04-install-microk8s.md
    05-install-smb-storage.md
    06-ingress-dns-tls.md
    07-deploy-workloads.md
    08-backups-and-operations.md
    09-checklist.md
    10-upgrade-workloads.md
```

Commit declarative configuration and documentation. Keep secret values in an external secret manager or create them manually during deployment.

## First-day completion checklist

- [ ] Ubuntu installed and reachable by SSH key
- [ ] Hostname, DHCP reservation, updates, firewall, and unattended upgrades configured
- [ ] Synology SMB share and least-privilege account created
- [ ] MicroK8s installed and node is `Ready`
- [ ] SMB CSI driver installed
- [ ] SMB PVC mounted and write-tested
- [ ] MicroK8s `microk8s-hostpath` storage confirmed for database PVCs
- [ ] Ingress, ClouDNS DDNS, and internal/public DNS configured
- [ ] Router forwards only TCP 80 and 443 to the MiniPC
- [ ] Let's Encrypt production certificate issued and HTTPS verified from outside the LAN
- [ ] Home Assistant deployed with local configuration storage and tested integrations
- [ ] MySQL and Immich database backups tested
- [ ] Home Assistant configuration backup tested
- [ ] Existing Plex and static site left untouched until migration tests pass
- [ ] Git service and site deployments use versioned configuration
- [ ] No secrets committed to Git
- [ ] Restore procedure documented and at least one restore tested
