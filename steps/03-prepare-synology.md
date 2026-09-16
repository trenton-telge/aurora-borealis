# Step 3: Prepare the Synology NAS

In DSM:

1. Give `EISENGATE` a DHCP reservation or static address.
2. Create a dedicated shared folder, for example `microk8s-data`.
3. Use the dedicated NAS account `trenton.telge` and grant it only the permissions needed for this share.
4. Do not use an administrator account in Kubernetes credentials.
5. Enable SMB 3, and disable SMB1.
6. Enable NAS snapshots and a separate backup target if available.

Create separate directories so applications do not share writable paths accidentally:

```text
microk8s-data/
  plex-media/
  plex-config-backup/
  immich-library/
  nginx-sites/
  gitea-backup/
  cluster-backups/
```

The exact share and directory names are examples. Confirm the NAS account can read and write the intended directories from a normal client before adding Kubernetes.
