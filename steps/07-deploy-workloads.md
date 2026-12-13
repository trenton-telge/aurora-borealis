# Step 7: Deploy Workloads

Create separate namespaces rather than putting everything in `default`:

```bash
kubectl create namespace media
kubectl create namespace photos
kubectl create namespace databases
kubectl create namespace git
kubectl create namespace web
kubectl create namespace home-automation
```

Use Helm charts where an application has a maintained chart, pin chart and image versions, and keep values files in Git. Store passwords, tokens, and private keys in Kubernetes Secrets created separately or through a secrets manager. Do not commit rendered secrets.

## Static site: trentontelge.com

The nginx image definition is at [apps/trentontelge.com/DOCKERFILE](../apps/trentontelge.com/DOCKERFILE), and the site content is under `apps/trentontelge.com/site/`. Build the image from the repository root:

```powershell
docker build -f apps/trentontelge.com/DOCKERFILE -t trentontelge.com:latest apps/trentontelge.com
docker save trentontelge.com:latest -o .\trentontelge.com.tar
```

Copy the archive to `aurora`, then import it from an interactive SSH session. Using a temporary file avoids sending the archive through stdin, which would prevent `sudo` from prompting for a password if the `microk8s` group membership is not active yet:

```powershell
scp .\trentontelge.com.tar ttelge@aurora:/tmp/trentontelge.com.tar
ssh -t ttelge@aurora "sudo microk8s ctr image import /tmp/trentontelge.com.tar; rm -f /tmp/trentontelge.com.tar"
Remove-Item .\trentontelge.com.tar
```

If `aurora` does not resolve, use `192.168.1.150` in both SSH commands. After logging out and back in on Ubuntu, add `ttelge` to the MicroK8s group if needed and verify with `id`:

```bash
sudo usermod -a -G microk8s ttelge
id
```

The new group membership takes effect only in a new login session. Once `microk8s ctr images ls` works without `sudo`, future imports can use the non-interactive pipe form.

Install cert-manager and issuers (next section) before applying the site Ingress, or HTTPS will stay pending. The manifest at [kubernetes/trentontelge.com.yaml](../kubernetes/trentontelge.com.yaml) creates the `web` namespace, nginx Deployment, ClusterIP Service, and Ingress. The public A record must point at the WAN address, and the router must forward TCP 80 and 443 to `aurora`.

## TLS with cert-manager HTTP-01

Use the tracked overlay at [kubernetes/cert-manager](../kubernetes/cert-manager), not `microk8s enable cert-manager`. The overlay pins cert-manager v1.21.3 and sets `hostAliases` so the controller checks `trentontelge.com` at `192.168.1.150` (the BGW320 cannot hairpin the WAN IP). ClouDNS DynURL stays on the free plan; do not buy the ClouDNS HTTP API.

From Windows, with `$env:KUBECONFIG` set and the SSH API tunnel up:

```powershell
ssh ttelge@aurora "microk8s disable cert-manager"
kubectl apply -k kubernetes/cert-manager
kubectl -n cert-manager rollout status deploy/cert-manager
kubectl -n cert-manager rollout status deploy/cert-manager-webhook
kubectl wait --for=condition=Established crd/challenges.acme.cert-manager.io --timeout=120s
kubectl apply -f kubernetes/letsencrypt-issuers.yaml
kubectl wait --for=condition=Ready clusterissuer/letsencrypt-prod --timeout=120s
```

Skip the `disable` line if the MicroK8s addon was never enabled. Re-apply `-k kubernetes/cert-manager` to upgrade; hostAliases stay in the overlay.

The Ingress is annotated for `letsencrypt-prod`. Apply the site and wait for the Secret:

```powershell
kubectl apply -f kubernetes/trentontelge.com.yaml
kubectl -n web rollout status deployment/trentontelge-com
kubectl -n web wait --for=condition=Ready certificate/trentontelge-com-tls --timeout=300s
kubectl -n web get secret trentontelge-com-tls
```

`trentontelge-com-tls` must be type `kubernetes.io/tls`. cert-manager renews it in place. If this Secret was issued by a leftover `letsencrypt-staging` issuer, delete the Certificate so production is issued:

```powershell
kubectl delete clusterissuer letsencrypt-staging --ignore-not-found
kubectl -n web delete certificate trentontelge-com-tls --ignore-not-found
kubectl -n web wait --for=condition=Ready certificate/trentontelge-com-tls --timeout=300s
```

From a network that is not the home LAN (cellular data):

```powershell
curl.exe -I http://trentontelge.com
curl.exe -I https://trentontelge.com
```

LAN clients may fail the public name because the BGW320 has no hairpin NAT; that is DNS routing, not a bad certificate. If a Certificate stays `Ready=False`, `kubectl -n web describe certificate trentontelge-com-tls` is the next log to read.

## MySQL

Deploy MySQL with a StatefulSet or a maintained Helm chart using a `microk8s-hostpath` PVC. Schedule it to the MiniPC's local storage. Set resource requests and limits, and enable regular logical dumps to the NAS:

```bash
kubectl -n databases exec statefulset/mysql -- mysqldump -uroot -p'<password>' --all-databases > mysql-$(date +%F).sql
```

Do not put the live MySQL datadir on the SMB PVC. Test restoring a dump into a separate MySQL instance before relying on it.

## Immich

Immich runs in `photos` at `photos.trentontelge.com`. PostgreSQL and Valkey use `microk8s-hostpath`. The library is `microk8s-data/immich-library` on the NAS. The tracked chart pin is Immich chart `0.13.4` / app `v3.4.2`; bump both together after reading Immich release notes.

Prerequisites: ClouDNS CNAME `photos.trentontelge.com` → `trentontelge.com`, NAS directory `immich-library/` already created, TCP 80/443 still forwarded to `aurora`.

```powershell
kubectl apply -k kubernetes/cert-manager
kubectl -n cert-manager rollout status deploy/cert-manager
```

Create the database password in-cluster. Do not commit it.

```powershell
kubectl apply -f kubernetes/immich/namespace.yaml
$plain = Read-Host -AsSecureString "Immich POSTGRES_PASSWORD"
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($plain)
$password = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
kubectl -n photos create secret generic immich-db --from-literal=POSTGRES_PASSWORD=$password
[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
Remove-Variable plain, password, bstr
```

Apply Postgres and the library PVC, then the chart with `microk8s helm3` on `aurora` (the Windows `helm` client is not required):

```powershell
kubectl apply -k kubernetes/immich
kubectl -n photos rollout status statefulset/immich-postgres
scp kubernetes/immich/values.yaml ttelge@aurora:/tmp/immich-values.yaml
ssh ttelge@aurora "microk8s helm3 upgrade --install immich oci://ghcr.io/immich-app/immich-charts/immich --version 0.13.4 -n photos -f /tmp/immich-values.yaml; rm -f /tmp/immich-values.yaml"
kubectl -n photos wait --for=condition=Ready certificate --all --timeout=300s
kubectl -n photos get pods,ingress,secret,pvc
```

Create the Immich admin user at `https://photos.trentontelge.com` from outside the LAN (or via `photos.home.arpa`). Do not Ingress PostgreSQL or Valkey.

```powershell
kubectl -n photos exec statefulset/immich-postgres -- pg_dump -U immich immich
```

## Home Assistant

Deploy Home Assistant as a StatefulSet or with a maintained Helm chart, using a `microk8s-hostpath` PVC for `/config`. Keep the Home Assistant configuration and recorder database on the MiniPC's local SSD; back up `/config` to the NAS on a schedule rather than mounting the live directory over SMB.

Expose it through the ingress controller at `ha.trentontelge.com`, with authentication and TLS enabled. For LAN-only access, an internal DNS record such as `ha.home.arpa` may point to the same ingress address. Home Assistant integrations that require local network discovery may need host networking, multicast support, or additional service configuration. Start with the least-privileged network mode that works for the integrations you use.

If you use a USB Zigbee, Z-Wave, Bluetooth, or other radio adapter, attach it to the MiniPC and configure the pod's device access. Pin Home Assistant to the node with node affinity or a node selector, and verify the device path remains stable after reboots. Do not expose the Home Assistant management interface directly to the Internet; use a VPN or a carefully configured authenticated remote-access service.

## Plex

Run only one authoritative Plex server during migration. First back up the existing Plex database and configuration from the NAS. Then deploy the MiniPC instance with:

- media mounted read-only from the SMB PVC where possible
- Plex configuration on local SSD or a dedicated NAS directory after testing
- transcode directory on local SSD or `emptyDir` with a size limit
- hardware device access configured only after confirming the MiniPC's GPU and supported drivers

Test direct play and transcoding from inside the LAN before changing DNS. Keep the existing NAS Plex instance available until the new instance has been verified.

## nginx sites

For static sites, the most reproducible pattern is to build a small nginx image from a Git checkout and deploy it with a rolling update. If the site must be edited directly on the NAS, mount the site directory read-only into nginx and trigger a rollout after changes. Use separate Deployments and Ingress hosts for unrelated sites.

Example container shape:

```yaml
containers:
  - name: nginx
    image: nginx:1.30.9-alpine
    ports:
      - name: http
        containerPort: 80
    volumeMounts:
      - name: site
        mountPath: /usr/share/nginx/html
        readOnly: true
```

## Git service

Use Gitea for a self-hosted Git web service rather than writing a Git server from scratch. Keep repositories and the service database on local SSD, expose it through the ingress controller at `git.trentontelge.com`, and back up repositories, database dumps, attachments, and configuration to the NAS. Disable public registration unless it is intentionally needed.
