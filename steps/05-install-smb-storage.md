# Step 5: Install SMB Storage

MicroK8s needs an SMB CSI driver to mount SMB shares into pods. Install the pinned upstream Helm chart. The `linux.kubelet` setting is required because MicroK8s stores kubelet data under `/var/snap/microk8s/common/var/lib/kubelet` rather than the default `/var/lib/kubelet`.

At the time this guide was written, `1.20.3` was the latest upstream chart release. Check the available versions and update the pin deliberately rather than installing an unreviewed latest version:

```bash
microk8s helm3 repo add csi-driver-smb https://kubernetes-csi.github.io/csi-driver-smb
microk8s helm3 repo update
microk8s helm3 search repo csi-driver-smb --versions
microk8s helm3 install csi-driver-smb csi-driver-smb/csi-driver-smb \
  --namespace kube-system \
  --version 1.20.3 \
  --set linux.kubelet=/var/snap/microk8s/common/var/lib/kubelet \
  --set controller.runOnControlPlane=true \
  --set controller.replicas=1 \
  --wait
```

On MicroK8s, the node may have `node.kubernetes.io/microk8s-controlplane` instead of the conventional `node-role.kubernetes.io/control-plane` label expected by the chart when `controller.runOnControlPlane=true`. Add the conventional label once before waiting for the controller:

```bash
microk8s kubectl label node aurora node-role.kubernetes.io/control-plane=true --overwrite
microk8s kubectl delete pod -n kube-system -l app=csi-smb-controller
microk8s kubectl get pods -n kube-system -l app=csi-smb-controller -w
```

The label is harmless on a single-node MicroK8s cluster and lets the controller's required node affinity match `aurora`.

For a later release, replace `1.20.3` only after checking the upstream compatibility notes. If the Helm release already exists, use `microk8s helm3 upgrade` with the same values instead of running `install` again.

After installation, verify the driver:

```bash
microk8s kubectl -n kube-system get pods -l app=csi-smb-controller -o wide
microk8s kubectl -n kube-system get pods -l app=csi-smb-node -o wide
microk8s kubectl get csidriver
```

The controller and node pods should be `Running` and ready. If they are not, inspect events and logs before creating the SMB PVC:

```bash
microk8s kubectl -n kube-system describe pod -l app=csi-smb-controller
microk8s kubectl -n kube-system logs -l app=csi-smb-controller --all-containers --tail=100
```

## Create the SMB credential Secret

The values below are placeholders; use a password manager and do not commit this file or secret to Git:

```bash
microk8s kubectl create namespace apps
read -rsp 'EISENGATE SMB password: ' SMB_PASSWORD
echo
printf %s "$SMB_PASSWORD" | microk8s kubectl -n apps create secret generic synology-smb \
  --from-literal=username='trenton.telge' \
  --from-file=password=/dev/stdin
unset SMB_PASSWORD
```

The password is read without echo and passed through standard input, so it can contain both single and double quotes without shell escaping. Do not replace it with the real password in this document or in a Git-tracked manifest. Kubernetes Secrets are base64-encoded rather than automatically encrypted, so restrict cluster access and configure encryption at rest if the cluster will hold sensitive production credentials.

## Apply the PV and PVC

The SMB PersistentVolume and PersistentVolumeClaim are stored locally at [kubernetes/synology-pv-pvc.yaml](../kubernetes/synology-pv-pvc.yaml). Apply them and check the binding:

```bash
microk8s kubectl apply -f kubernetes/synology-pv-pvc.yaml
microk8s kubectl -n apps get pv,pvc
```

Create a temporary test pod before deploying applications. The manifest is stored locally at [kubernetes/smb-write-test.yaml](../kubernetes/smb-write-test.yaml). Apply and inspect it:

```bash
microk8s kubectl apply -f kubernetes/smb-write-test.yaml
microk8s kubectl -n apps logs smb-write-test
microk8s kubectl -n apps delete pod smb-write-test
```

Confirm the `healthcheck` file exists on the NAS, then remove it. This test disconfirms the most common storage assumption before any application depends on the share.
