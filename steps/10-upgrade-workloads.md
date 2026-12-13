# Step 10: Upgrade Workloads

Upgrade one component at a time. Back up first. Test one site after each change.

This step records the upgrade done on 2026-12-13 and the commands that worked.

## Versions

| Workload | Before | After | State |
| --- | --- | --- | --- |
| Traefik (`ingress/traefik` DaemonSet) | `docker.io/traefik:v3.7.16` | `docker.io/traefik:v3.8.1` | applied |
| nginx (`web/webgames`) | `nginx:1.30-alpine`, running 1.30.6 | `nginx:1.30.9-alpine` | applied |
| Immich server and machine-learning | `v3.3.5` | `v3.4.2` | applied |
| Immich chart | `0.13.4` | `0.13.4` | unchanged |
| Immich PostgreSQL | `14-vectorchord0.4.3-pgvectors0.2.0` | same | unchanged |
| Gitea (`git/gitea`) | `gitea/gitea:1.22.6` | `gitea/gitea:28.4.0` | applied 2026-12-13, after the queue lock fix |
| cert-manager | `v1.21.3` | `v1.21.3` | unchanged |
| busybox SMB test pods | `busybox:1.36` | `busybox:1.38.0` | manifest only |

`trentontelge.com:latest` is built locally, so it has no upstream version. `apps/trentontelge.com/DOCKERFILE` keeps the floating base tag `nginx:1.30-alpine`; the next build takes the current 1.30.x.

## Methods that worked

### 1. Record the running state

```bash
microk8s kubectl get pods -A -o custom-columns='NS:.metadata.namespace,POD:.metadata.name,IMAGE:.spec.containers[*].image'
microk8s kubectl -n ingress get ds traefik -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
microk8s kubectl -n git get deploy gitea -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
```

For a floating tag, read the real version inside the pod:

```bash
microk8s kubectl -n web exec deploy/webgames -- nginx -v
```

### 2. Back up before any change

```bash
microk8s kubectl -n git exec deploy/gitea -- tar czf - -C /data . > ~/gitea-data-$(date +%F).tgz
microk8s kubectl -n photos exec statefulset/immich-postgres -- pg_dump -U immich immich > ~/immich-$(date +%F).sql
ls -lh ~/gitea-data-*.tgz ~/immich-*.sql
```

On 2026-12-13 the Gitea archive was 1.6 GB and the Immich dump was 352 MB. The NAS-backed library is not part of either backup.

### 3. Pre-pull images with `ctr`

`ctr` does not add `library/` to a single-name official image. Without it, the pull fails:

```text
ctr: failed to resolve image: pull access denied, repository does not exist
or may require authorization: server message: insufficient_scope: authorization failed
```

Use the full Docker Hub path:

```bash
sudo microk8s ctr image pull docker.io/library/traefik:v3.8.1
sudo microk8s ctr image pull docker.io/library/nginx:1.30.9-alpine
sudo microk8s ctr image pull docker.io/gitea/gitea:28.4.0
```

Official images need `library/`: `traefik`, `nginx`, `busybox`. Two-part images such as `gitea/gitea` do not. A 61 MB pull took 27 s.

### 4. Copy manifests with `scp`

Run in PowerShell on Windows, in the repository root:

```powershell
cd C:\Users\trent\OneDrive\Documents\aurora-borealis
scp kubernetes/traefik-patch.yaml ttelge@aurora:/tmp/traefik-patch.yaml
scp kubernetes/webgames.trentontelge.com.yaml ttelge@aurora:/tmp/webgames.trentontelge.com.yaml
scp kubernetes/immich/values.yaml ttelge@aurora:/tmp/immich-values.yaml
scp kubernetes/gitea.trentontelge.com.yaml ttelge@aurora:/tmp/gitea.trentontelge.com.yaml
```

Check the copies before you apply them:

```bash
ls -l /tmp/traefik-patch.yaml /tmp/webgames.trentontelge.com.yaml /tmp/immich-values.yaml /tmp/gitea.trentontelge.com.yaml
grep -n "image:" /tmp/traefik-patch.yaml /tmp/webgames.trentontelge.com.yaml /tmp/gitea.trentontelge.com.yaml
grep -n "tag:" /tmp/immich-values.yaml
```

`kubectl apply -f /tmp/<file>` fails with `the path ... does not exist` when a copy is missing. That happened to the Gitea manifest on 2026-12-13, so Gitea was left on 1.22.6.

`kubectl rollout status` still reports `successfully rolled out` when the Deployment did not change. Always read the image back after an apply.

### 5. Apply one workload at a time

```bash
microk8s kubectl apply -f /tmp/traefik-patch.yaml
microk8s kubectl -n ingress rollout status ds/traefik --timeout=180s
microk8s kubectl -n ingress logs ds/traefik --tail=40
```

Traefik runs as one pod on one node, so its restart is a full ingress outage until the new pod is ready. Pre-pull the image to keep that pause short.

Confirm each site from outside the LAN:

```powershell
curl.exe -I https://trentontelge.com
curl.exe -I https://webgames.trentontelge.com
curl.exe -I https://photos.trentontelge.com
curl.exe -I https://git.trentontelge.com
```

### 6. Traefik v3.8 flags

`kubernetes/traefik-patch.yaml` changed for v3.8:

- Removed `--providers.kubernetesgateway` and its two `statusaddress` flags. This cluster has no Gateway API resources or CRDs, so the provider only logged `Cannot list or watch ... install the Gateway API CRDs v1.7.0 or later` in a loop. Add the flags back only after installing Gateway API CRDs v1.7.0 or later.
- Added `--providers.kubernetescrd.safeNaming=false`. The new safe naming scheme changes generated names. The Immich annotation `photos-immich-transport@kubernetescrd` needs the legacy form. To switch to safe naming later, change that annotation to `photos_immich-transport@kubernetescrd` first.
- Added `--entryPoints.<name>.http.aliasHeadersStrategy=delete` on `web`, `websecure`, `metrics`, and `traefik`. This stops a client from spoofing a header such as `X-Auth-User` by sending `X_Auth_User` to a backend that reads names that way.

Traefik v3.8 also generates one TLS option per Ingress host, so settings on a `default` TLSOption no longer apply to Ingress hosts. This cluster has no TLSOption.

### 7. Helm upgrade for Immich

```bash
microk8s helm3 upgrade --install immich oci://ghcr.io/immich-app/immich-charts/immich \
  --version 0.13.4 -n photos -f /tmp/immich-values.yaml
microk8s kubectl -n photos rollout status deploy/immich-server --timeout=600s
microk8s kubectl -n photos logs deploy/immich-server --tail=60
```

One `image.tag` value in `kubernetes/immich/values.yaml` moves both the server and machine-learning pods. Confirm both:

```bash
microk8s kubectl -n photos get pods -o custom-columns='POD:.metadata.name,IMAGE:.spec.containers[*].image'
```

The server runs database migrations at start, then imports map geodata. Expect `Finished running migrations` in the log. Postgres stays at `14-vectorchord0.4.3-pgvectors0.2.0`; Immich v3.4.x supports Postgres 14 to 19 with VectorChord 0.3 to 2.0.

Immich v3.4 runs FUTO Backups and logs `Generating a new master encryption key ... Backups written with a previous key cannot be decrypted with this one`. This is expected on the first start of that component.

### 8. Clean up

```bash
rm -f /tmp/traefik-patch.yaml /tmp/webgames.trentontelge.com.yaml /tmp/immich-values.yaml /tmp/gitea.trentontelge.com.yaml
```

## Open items

- **Gitea: done.** 1.22.6 to 28.4.0 succeeded on 2026-12-13. The fix was to set `strategy: Recreate`, stop both pods, and let the 28.4.0 pod start alone so it could take the LevelDB queue lock. Check the running image, then test one clone and one push:

  ```bash
  microk8s kubectl -n git get pods -o custom-columns='POD:.metadata.name,IMAGE:.spec.containers[*].image'
  ```

  The database is SQLite (`DB_TYPE = sqlite3`), `ROOT_URL` is set, and `DISABLE_REGISTRATION = true`. Gitea 28 does not read `[server] DOMAIN`; it takes the host from `ROOT_URL`. Rollback needs the `/data` archive, because the 28 schema does not run on 1.22.

- **Traefik logs one remaining warning** about encoded characters in the request path: `entryPoints.<name>.http.encodedCharacters`. Decide per backend whether to set these options to `false`. See <https://doc.traefik.io/traefik/v3.8/migrate/v3/#encoded-characters-configuration-default-values>.

- **Kernel:** `aurora` installed `7.0.0-48-generic` and rebooted on 2026-12-13. Confirm with `uname -r`.

## After a reboot

Three things broke after the 2026-12-13 reboot. Check them in this order.

**1. SMB mounts.** Every pod on a NAS PVC stays `Pending` with

```text
mount error: could not resolve address for EISENGATE: Unknown error
```

The PVs name the NAS by hostname (`//EISENGATE/microk8s-data`), and the name stopped resolving after the boot. The mount runs inside the `csi-smb-node` pod, which resolves through the cluster DNS, so a `/etc/hosts` entry on `aurora` alone may not reach it. Check from the cluster:

```bash
microk8s kubectl run dnstest --rm -it --image=busybox:1.38.0 --restart=Never -- nslookup EISENGATE
```

A `hosts` block in the CoreDNS Corefile fixes it for every pod. The address in this guide is `192.168.1.100`.

**2. CoreDNS.** A bad Corefile edit leaves the running pods on the old config and crash-loops every new pod, so the cluster still answers DNS while the mistake is hidden:

```bash
microk8s kubectl -n kube-system logs deploy/coredns --previous --tail=20
```

Read the error line, fix the Corefile, and roll the Deployment again. Do not restart CoreDNS and change the Corefile in the same step.

**3. Immich.** When the whole `photos` namespace restarts at once, the server often loses the race with PostgreSQL and exits:

```text
Error: connect ECONNREFUSED 10.152.183.185:5432
```

Immich does not wait for the database. It recovers on the next restart, which is usually one backoff later. To retry at once:

```bash
microk8s kubectl -n photos delete pod -l app.kubernetes.io/name=immich-server
```

## Gitea 28 startup blockers

The Deployment now uses `strategy: Recreate` and a `startupProbe` with a 5-minute budget. Two reasons:

- SQLite allows one writer. A rolling update starts the 28 pod while the 1.22 pod still holds the database file, and the old pod keeps serving during the migration.
- A migration on a large database takes longer than the old liveness probe allowed (15 s delay, 15 s period, 3 failures). The kubelet killed the container mid-migration and the rollout never finished. The startup probe now holds the liveness probe back until the first start finishes.

Observed on 2026-12-13, with `rollingUpdate` still in place: both pods ran, and the 28.4.0 pod exited after about 10 seconds with

```text
Failed to create queue "notification-service": unable to lock level db at
/data/gitea/queues/common: resource temporarily unavailable
Unable to create notification-service queue
```

Gitea keeps its queues in a LevelDB directory, and LevelDB allows one process. The 1.22.6 pod still held the lock. Migrations had already finished before the queue error, so that database was already at the 28 schema and the 1.22.6 image could not use it again.

Check these before you apply 28.4.0. The second one is the most common cause of a restart loop on 28:

```bash
microk8s kubectl -n git exec deploy/gitea -- grep -nE 'BLOCKED_DOMAINS|ALLOWED_DOMAINS|ALLOW_LOCALNETWORKS|ALLOWED_HOST_LIST|BLOCKED_HOST_LIST|EGRESS_MODE' /data/gitea/conf/app.ini
microk8s kubectl -n git logs -l app.kubernetes.io/name=gitea --tail=80
microk8s kubectl -n git get pods
```

- A wildcard entry in `[migrations] BLOCKED_DOMAINS`, such as `192.168.1.*`, is valid on 1.22 but stops 28 from starting. Remove it before the upgrade, or replace it with the new `ALLOWED_HOST_LIST`/`BLOCKED_HOST_LIST` keys plus `EGRESS_MODE`.
- A direct jump across major versions is supported. 1.25.5 to 28.3.0 in one step is a published test case, so 1.22.6 to 28.4.0 needs no stop at 1.27.3.
- Migrations are one-way. If 28 writes the database, 1.22 no longer reads it, and the error is `Your database (migration version: N) is for a newer Gitea`. Restore the `/data` archive to go back.
- A SQLite database in WAL mode can fail a migration with `disk I/O error: permission denied`. This is a volume permission problem on the `microk8s-hostpath` directory, not a Gitea bug.

## Rollback

| Workload | Command |
| --- | --- |
| Traefik | `microk8s kubectl -n ingress rollout undo ds/traefik` |
| nginx | `microk8s kubectl -n web rollout undo deploy/webgames` |
| Immich | `microk8s helm3 rollback immich -n photos`, then restore `~/immich-<date>.sql` if the schema is involved |
| Gitea | Scale to 0, restore `~/gitea-data-<date>.tgz` into `gitea-data-pvc`, set the image back to `gitea/gitea:1.22.6` |

Immich migrations are forward-only. Gitea migrations across a major series are forward-only too.
