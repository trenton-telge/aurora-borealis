# Step 4: Install MicroK8s and Remote kubectl

MicroK8s is installed and managed as an Ubuntu snap. Its single-node control plane uses the MicroK8s datastore and can be expanded later into a cluster. Install the current supported stable channel:

```bash
sudo snap install microk8s --classic --channel=latest/stable
sudo usermod -a -G microk8s $USER
mkdir -p ~/.kube
microk8s status --wait-ready
```

Log out and back in so the group membership takes effect, then configure kubectl access:

```bash
microk8s config > ~/.kube/config
chmod 600 ~/.kube/config
alias kubectl='microk8s kubectl'
microk8s kubectl get nodes -o wide
```

Make the kubectl alias persistent in your shell profile, or use `microk8s kubectl` explicitly. Enable the built-in add-ons needed by this guide:

```bash
microk8s enable dns hostpath-storage helm3
microk8s status
microk8s kubectl get nodes
microk8s kubectl get pods --all-namespaces
microk8s kubectl get storageclass
```

## Connect to MicroK8s from your Windows PC

Keep the Kubernetes API private and use SSH port forwarding. This lets your PC use `kubectl` without opening port 16443 in UFW or the router.

Install the Windows kubectl client from an elevated PowerShell prompt:

```powershell
winget install -e --id Kubernetes.kubectl
```

Create a local kubeconfig directory and copy the MicroK8s configuration over SSH. The kubeconfig contains cluster credentials; keep it outside this Git repository:

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\.kube"
ssh ttelge@aurora "microk8s config" | Out-File -Encoding ascii "$env:USERPROFILE\.kube\aurora-config"
(Get-Content "$env:USERPROFILE\.kube\aurora-config" -Raw) -replace 'https://[^\s]+:16443', 'https://127.0.0.1:16443' | Set-Content -Encoding ascii "$env:USERPROFILE\.kube\aurora-config"
```

Open a dedicated PowerShell window and keep this SSH tunnel running:

```powershell
ssh -N -L 16443:127.0.0.1:16443 ttelge@aurora
```

In a second PowerShell window, point kubectl at the copied configuration. MicroK8s may generate a server address using `aurora` or `192.168.1.150`; the replacement above changes it to `https://127.0.0.1:16443`, which intentionally travels through the local tunnel:

```powershell
$env:KUBECONFIG = "$env:USERPROFILE\.kube\aurora-config"
kubectl get nodes -o wide
kubectl get pods --all-namespaces
```

The tunnel window must remain open while kubectl is in use. Use `ssh -o ExitOnForwardFailure=yes -N -L 16443:127.0.0.1:16443 ttelge@aurora` to fail immediately if the local port is already occupied. Do not commit `aurora-config` or copy its contents into this repository.

Direct LAN access is possible by changing the kubeconfig server to `https://aurora:16443` and allowing TCP 16443 only from the management subnet, but the SSH tunnel is preferred. Direct access can also require regenerating MicroK8s certificates if `aurora` is not included as a certificate name.

## Kubelet certificate troubleshooting

If remote `kubectl logs` or `kubectl exec` fails with an x509 error for port 10250, the API server is reaching the kubelet but the kubelet serving certificate does not contain the node address selected by Kubernetes. Confirm the node addresses and inspect the kubelet certificate on `aurora`:

```bash
microk8s kubectl get node aurora -o wide
grep -E 'address|node-ip|tls' /var/snap/microk8s/current/args/kubelet
sudo journalctl -u snap.microk8s.daemon-kubelite --since "10 minutes ago" --no-pager
sudo openssl s_client -connect 192.168.1.150:10250 -servername aurora -showcerts </dev/null 2>/dev/null | sudo openssl x509 -noout -subject -issuer -dates -ext subjectAltName
microk8s kubectl get csr
```

If the certificate includes `DNS:aurora` but not `IP Address:192.168.1.150`, configure the API server to prefer the node hostname. On `aurora`, inspect `/var/snap/microk8s/current/args/kube-apiserver` and add or replace this argument:

```text
--kubelet-preferred-address-types=Hostname,InternalIP,ExternalIP
```

Then restart the MicroK8s control-plane service:

```bash
getent hosts aurora
sudo snap restart microk8s.daemon-kubelite
microk8s kubectl get node aurora -o wide
```

After the service is ready, retry remote logs. The API server should select `aurora` instead of `192.168.1.150`, allowing the existing `DNS:aurora` certificate name to validate:

```powershell
kubectl -n apps logs smb-write-test
```

For temporary troubleshooting only, bypass backend certificate verification for the individual request:

```powershell
kubectl -n apps logs smb-write-test --insecure-skip-tls-verify-backend
```

Do not disable kubelet TLS verification globally. Correct the MicroK8s kubelet serving certificate or its advertised node address before relying on remote logs, exec, port-forwarding, or metrics.

## Local storage and additional nodes

MicroK8s `hostpath-storage` provides the `microk8s-hostpath` StorageClass. Use it for local SSD workloads such as MySQL, Immich PostgreSQL, Home Assistant, and Gitea. Treat `/var/snap/microk8s/common/default-storage` as important data and back it up. Hostpath volumes are tied to this node, so they are not suitable for workloads that must move automatically to another node.

If you later add another MicroK8s node, generate a join command on the existing node:

```bash
microk8s add-node
```

Run the printed `microk8s join ...` command on the new Ubuntu node. Keep join commands private and use `microk8s status` to confirm the cluster after joining.
