# Squid Basic Auth proxy chart

This chart wraps drunk-app as the `proxy` subchart.

## 2.1 breaking default: dedicated ServiceAccount

The proxy now creates and uses a dedicated ServiceAccount named `proxy` by default.
API token mounting is disabled on both the account and proxy pods.
Upgrades replace pods; reconcile an existing unmanaged account with the same name first.

Set `proxy.serviceAccount.enabled: false` to retain the previous account behavior.
Set `proxy.serviceAccount.name` to override the account name.
An app needing the Kubernetes API can set `proxy.serviceAccount.automountToken: true`.
The proxy chart creates no RBAC; grant required permissions separately.
The optional upstream ingress-nginx controller keeps its own API access and RBAC.
