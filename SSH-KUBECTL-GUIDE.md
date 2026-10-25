# Local kubectl Connection Guide (SSH Tunnel)

To run `kubectl` commands directly from your local Windows PowerShell terminal against the MicroK8s cluster on `aurora`, follow these steps:

---

## 1. Start the SSH Tunnel

Open a dedicated PowerShell window and start the port-forwarding tunnel (keep this window running in the background):

```powershell
ssh -N -L 16443:127.0.0.1:16443 ttelge@aurora
```

*(Optional: Fail immediately if local port 16443 is already occupied)*:
```powershell
ssh -o ExitOnForwardFailure=yes -N -L 16443:127.0.0.1:16443 ttelge@aurora
```

---

## 2. Fetch and Configure Local Kubeconfig (One-Time Setup)

In a second PowerShell window, fetch the cluster configuration from `aurora` and route its server endpoint through `127.0.0.1:16443`:

```powershell
# Create local .kube folder
New-Item -ItemType Directory -Force "$env:USERPROFILE\.kube"

# Fetch config from aurora
ssh ttelge@aurora "microk8s config" | Out-File -Encoding ascii "$env:USERPROFILE\.kube\aurora-config"

# Update server address to route via local tunnel
(Get-Content "$env:USERPROFILE\.kube\aurora-config" -Raw) -replace 'https://[^\s]+:16443', 'https://127.0.0.1:16443' | Set-Content -Encoding ascii "$env:USERPROFILE\.kube\aurora-config"
```

---

## 3. Set `$env:KUBECONFIG` & Run `kubectl`

In your active PowerShell session, set `$env:KUBECONFIG` to point to `aurora-config`:

```powershell
$env:KUBECONFIG = "$env:USERPROFILE\.kube\aurora-config"
```

Now you can run any `kubectl` commands directly from Windows:

```powershell
# Verify connection
kubectl get nodes

# Deploy Immich Traefik Middleware and resources
kubectl apply -k kubernetes/immich

# Upgrade Immich Helm release on aurora
scp kubernetes/immich/values.yaml ttelge@aurora:/tmp/immich-values.yaml
ssh ttelge@aurora "microk8s helm3 upgrade --install immich oci://ghcr.io/immich-app/immich-charts/immich --version 0.13.4 -n photos -f /tmp/immich-values.yaml; rm -f /tmp/immich-values.yaml"
```

---

## Quick Reference for New PowerShell Sessions

Whenever you open a new PowerShell terminal:

```powershell
$env:KUBECONFIG = "$env:USERPROFILE\.kube\aurora-config"
```
*(Ensure the SSH tunnel from Step 1 remains active in the background).*
