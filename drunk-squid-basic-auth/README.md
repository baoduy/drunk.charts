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

## 2.1.1: compatibility with drunk-app 2.2

The proxy corrects `odSecurityContext` to `podSecurityContext`, sets pod user/group/fsGroup
to `0`, and disables pod-level `runAsNonRoot` so the entrypoint can prepare Squid's files.
The compatible `RuntimeDefault` seccomp profile and `OnRootMismatch` volume policy remain.
`proxy.securityContext` retains writable files, privilege escalation, and root
execution. Capabilities drop `ALL`, then add only `CHOWN`, `SETUID`, and `SETGID`.
The entrypoint needs `CHOWN` to set file ownership; Squid needs `SETUID`/`SETGID`
to drop to its service user. `privileged` remains `false`.
`proxy.defaultNetworkPolicy.enabled: false` preserves the proxy's existing ingress
and egress behavior. Set it to `true` and configure allowed gateway namespaces
before adopting the app chart's new gateway-only policy.
Host network, PID, IPC and host ports remain unavailable.
