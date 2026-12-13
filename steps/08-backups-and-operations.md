# Step 8: Backups and Operations

## Backups and recovery

A NAS mount is not a backup by itself. Maintain at least two copies on different failure domains when the data matters.

Back up:

- `/var/snap/microk8s/common/credentials`, MicroK8s configuration, and cluster certificates
- Kubernetes manifests and Helm values, excluding secrets
- encrypted copies of Kubernetes secrets or the chosen secrets-manager data
- MySQL logical dumps
- Immich PostgreSQL dumps (`kubectl -n photos exec statefulset/immich-postgres -- pg_dump -U immich immich`) and configuration
- Home Assistant `/config` backup and recorder data
- Gitea repositories, database, attachments, and configuration
- Plex metadata and configuration
- the NAS data itself using Synology snapshots plus a second backup target

Create a written restore sequence and test it quarterly:

1. Reinstall Ubuntu on the MiniPC.
2. Reinstall MicroK8s, enable its required add-ons, and reinstall the SMB CSI driver.
3. Recreate credentials and storage claims.
4. Restore databases before starting dependent applications.
5. Restore media and site mounts.
6. Deploy applications and validate DNS, ingress, and authentication.

## Operational checks

Useful daily checks:

```bash
microk8s status
microk8s kubectl get nodes
microk8s kubectl get pods --all-namespaces
microk8s kubectl get pvc --all-namespaces
snap services microk8s
sudo df -h
sudo journalctl -u snap.microk8s.daemon-kubelite -p warning..alert --since today
```

Before upgrades:

1. Confirm recent database dumps and a tested NAS backup.
2. Record the current MicroK8s channel, snap revision, chart, and application versions.
3. Read release notes, especially for Immich and Plex.
4. Upgrade one component at a time.
5. Check pods, PVCs, ingress, and application logs after each change.

The recorded upgrade sequence, the commands that worked, and the rollback for each workload are in [10-upgrade-workloads.md](10-upgrade-workloads.md). Keep that file current when you change a version.

Keep this repository free of passwords, SMB secrets, kubeconfigs, private keys, DynURLs, and database dumps. Add a `.gitignore` before committing deployment files.
