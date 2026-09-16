# Host Scripts

These scripts run on `aurora`, outside Kubernetes.

- `cloudns-ddns`: updates every non-empty, non-comment DynURL in `/etc/cloudns/dynurls`.
- `deploy-trentontelge-cert.sh`: optional; load a certificate file by hand into `web/trentontelge-com-tls`. Unused when cert-manager manages that Secret.

Install with root-only permissions. Do not store DynURLs, API credentials, certificates, or private keys in this repository.
