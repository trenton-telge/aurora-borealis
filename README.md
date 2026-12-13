# Ubuntu MiniPC MicroK8s Homelab

Step-by-step setup guide for the `aurora` MicroK8s homelab with `EISENGATE` Synology SMB storage.

Complete the steps in order:

1. [Plan the network and storage](steps/01-plan-network-and-storage.md)
2. [Install and secure Ubuntu](steps/02-install-and-secure-ubuntu.md)
3. [Prepare the Synology NAS](steps/03-prepare-synology.md)
4. [Install MicroK8s and remote kubectl](steps/04-install-microk8s.md)
5. [Install SMB storage](steps/05-install-smb-storage.md)
6. [Configure ingress, DNS, DDNS, and TLS](steps/06-ingress-dns-tls.md)
7. [Deploy workloads](steps/07-deploy-workloads.md)
8. [Back up and operate the cluster](steps/08-backups-and-operations.md)
9. [Review the repository and first-day checklist](steps/09-checklist.md)
10. [Upgrade workloads](steps/10-upgrade-workloads.md)

The Kubernetes SMB PV/PVC manifest is maintained separately at [kubernetes/synology-pv-pvc.yaml](kubernetes/synology-pv-pvc.yaml). Host-level scripts are in [scripts/](scripts/) and systemd units are in [systemd/](systemd/). Keep kubeconfigs, DynURLs, passwords, private keys, certificates, and database dumps out of Git.
