# Drunk App Helm Chart

[![Artifact Hub](https://img.shields.io/endpoint?url=https://artifacthub.io/badge/repository/drunk-app)](https://artifacthub.io/packages/search?repo=drunk-app)

The **drunk-app** Helm chart is a production-ready framework for deploying applications on Kubernetes. Built as a thin wrapper over [`drunk-lib`](../drunk-lib), it handles Deployments, StatefulSets, CronJobs, Jobs, Ingress, Gateway API, TLS, Secrets, Volumes, and HPA from a single `values.yaml`.

## Prerequisites

- Kubernetes 1.19+
- Helm 3.0+

## Installation

```bash
helm repo add drunk-charts https://baoduy.github.io/drunk.charts/drunk-app
helm repo update
helm install my-app drunk-charts/drunk-app -f my-values.yaml
```

## Minimal Configuration

```yaml
global:
  image: "myregistry/myapp"
  tag: "v1.0.0"

deployment:
  ports:
    http: 8080
  liveness: "/healthz"

volumes:
  tmp:
    mountPath: "/tmp"
    emptyDir: true
```

## Key Features

- **Deployment & StatefulSet** — choose the right workload type
- **CronJobs & Jobs** — scheduled and one-time batch tasks
- **Environment & Config** — env vars, ConfigMaps, external ConfigMap references
- **Secrets** — inline secrets, external references, CSI Secrets Store (Azure/AWS/GCP)
- **TLS** — inline base64, file-based, or CA-only certificate modes
- **Ingress & Gateway API** — classic Ingress or HTTPRoute with parentRef
- **HPA** — CPU and memory-based autoscaling
- **Network Policies** — multiple named policies with fine-grained ingress/egress rules
- **Storage** — PVC map and emptyDir volumes
- **Security** — non-root, read-only root filesystem, capability drops by default

## Built on drunk-lib

Every template in [`templates/`](templates/) is a one-line include of a `drunk-lib.<name>` named template. All rendering logic lives in `drunk-lib`.

```bash
# Refresh drunk-lib after a version bump
helm dependency update ./drunk-app
```

## ServiceAccount security (2.1 breaking default)

Starting with 2.1, `serviceAccount.enabled` defaults to `true`. Each app uses a
dedicated ServiceAccount named after the app, or `serviceAccount.name` when set.
Upgrades replace pods using the namespace's default account. An existing unmanaged
ServiceAccount with the same name must be reconciled before upgrading.
Set `serviceAccount.enabled: false` to retain the previous account behavior.

| Parameter | Description | Default |
|-----------|-------------|---------|
| `serviceAccount.enabled` | Create an account and set every pod's `serviceAccountName` | `true` |
| `serviceAccount.name` | Override the account name; empty uses the app name | `""` |
| `serviceAccount.automountToken` | Mount the API token on the account and every pod | `false` |
| `serviceAccount.annotations` | Account annotations, including workload identity | `{}` |

Deployment, StatefulSet, Job and CronJob pods keep token mounting disabled even
when account creation is disabled. Set `serviceAccount.automountToken: true` only
when the app needs API access. These charts create no Role, ClusterRole,
RoleBinding or ClusterRoleBinding; grant the required permissions separately.
Disabling mounting does not revoke RBAC or remove explicitly supplied credentials.

## Security and network isolation (2.2 breaking defaults)

Version 2.2 adds pod settings compatible with the Linux
[restricted Pod Security Standard](https://kubernetes.io/docs/concepts/security/pod-security-standards/).
Deployment, StatefulSet, Job and CronJob pods use the same contexts.
Deployment and StatefulSet init containers share the main container context.
These defaults do not enforce admission after users override them.

| Parameter | Default |
|-----------|---------|
| `podSecurityContext.runAsNonRoot` | `true` |
| `podSecurityContext.runAsUser`, `podSecurityContext.runAsGroup`, `podSecurityContext.fsGroup` | `10000` |
| `podSecurityContext.seccompProfile.type` | `RuntimeDefault` |
| `podSecurityContext.fsGroupChangePolicy` | `OnRootMismatch` |
| `securityContext.privileged` | `false` |
| `securityContext.allowPrivilegeEscalation` | `false` |
| `securityContext.readOnlyRootFilesystem` | `true` |
| `securityContext.runAsNonRoot` | `true` |
| `securityContext.capabilities.drop` | `[ALL]` |

Helm merges the app's context maps. Override any key independently; set a key to
`null` to remove it. An empty map does not clear the app's merged defaults.
For direct library consumers, see the [fallback contract](../drunk-lib/README.md#security-context-fallbacks-22-breaking-defaults).
Every pod always renders `hostNetwork: false`, `hostPID: false`, and `hostIPC: false`.
No value enables host namespaces or renders `hostPort`.
API token mounting remains off, and the chart grants no Kubernetes RBAC permissions.
Existing external credentials or RBAC grants remain the cluster owner's responsibility.

### Default NetworkPolicy

**Main upgrade break:** ingress now admits only pods from `nginx-gateway` on
declared container ports. Same-namespace callers and other gateways must be added.
The policy selects this release's app labels. It collects TCP container ports from
enabled Deployment and StatefulSet workloads, removes duplicates, and never uses
the Service's exposed port as a substitute. Empty source or port lists deny ingress.
Jobs and CronJobs have no declared listening ports or app selector labels by default.

| Parameter | Description | Default |
|-----------|-------------|---------|
| `defaultNetworkPolicy.enabled` | Render the default policy | `true` |
| `defaultNetworkPolicy.gatewayNamespaces` | Namespace names matched by `kubernetes.io/metadata.name`; a list replaces the default | `[nginx-gateway]` |
| `defaultNetworkPolicy.allowSameNamespace` | Also admit pods in the release namespace, on the same declared ports | `false` |
| `defaultNetworkPolicy.strict` | Add Egress isolation, permitting UDP/TCP port 53 and explicit extra rules | `false` |
| `defaultNetworkPolicy.egress` | Extra Kubernetes egress rules appended in strict mode; otherwise unused | `[]` |
| `networkPolicy` | Existing single custom policy; suppresses the default when non-empty | unset |
| `networkPolicies` | Existing custom policy list; suppresses the default when non-empty, even if all entries are disabled | unset |

Custom policies retain their previous rendering and precedence: a non-empty
`networkPolicies` list takes precedence over `networkPolicy`.
An empty custom map/list keeps the default enabled. Set `defaultNetworkPolicy.enabled: false`
to explicitly remove it. Missing/null default settings use the defaults above.
Egress stays open unless strict mode is enabled. Strict mode allows port 53 to any
destination for cluster DNS compatibility; it does not inspect the DNS protocol.
Add rules for databases, Azure identity endpoints, and resource APIs before enabling it.
[NetworkPolicy enforcement](https://kubernetes.io/docs/concepts/services-networking/network-policies/)
requires a supporting CNI; other policies selecting the same pods add their allowed traffic.

```yaml
defaultNetworkPolicy:
  gatewayNamespaces: [nginx-gateway, traefik-system]
  allowSameNamespace: true
```

To restore the 2.1 app contexts and absence of a default policy:

```yaml
podSecurityContext:
  runAsNonRoot: null
  seccompProfile: null
  fsGroupChangePolicy: null
securityContext:
  privileged: null
defaultNetworkPolicy:
  enabled: false
```

User/group/fsGroup 10000 and the previous container restrictions remain in this
compatibility example. Removing the new seccomp default can fail restricted admission.
Host namespace fields stay explicitly false, matching their earlier implicit behavior.
Squid's chart applies its own root/writable-files exception and disables the default policy.

### General AKS workload identity

Use the managed identity for Azure Storage, Service Bus, or another authorized
Azure resource through the Azure Identity SDK. This is independent of Key Vault CSI.
The following block is also included in `values.example.yaml`:

```yaml
serviceAccount:
  enabled: true
  name: azure-app
  automountToken: false
  annotations:
    azure.workload.identity/client-id: "11111111-2222-3333-4444-555555555555"
deployment:
  podLabels:
    azure.workload.identity/use: "true"
```

Enable the AKS OIDC issuer and workload identity. Create a federated credential
for the cluster issuer, subject `system:serviceaccount:<release-namespace>:azure-app`,
and audience `api://AzureADTokenExchange`. Assign the managed identity only the
Azure role needed on the target resource. The client ID above is a placeholder.
For StatefulSets use `statefulset.podLabels`; batch pods use each job's `podLabels`.
The AKS webhook projects an Azure audience token separately from the disabled
Kubernetes API token. See Microsoft's
[workload identity guide](https://learn.microsoft.com/en-us/azure/aks/workload-identity-overview).

## Gateway API (Gateway + HTTPRoute)

| Parameter | Description | Default |
|-----------|-------------|---------|
| `gateway.enabled` | Render the `Gateway` resource | `false` |
| `gateway.gatewayClassName` | GatewayClass to bind to | — |
| `gateway.listeners[]` | Listener specifications | `[]` |
| `httpRoute.enabled` | Render the `HTTPRoute` resource | `false` |
| `httpRoute.parentRefs[]` | Gateways to attach to | `[]` |
| `httpRoute.hostnames[]` | Hostname matches | `[]` |

## Full Documentation

See **[docs/drunk-app.md](../docs/drunk-app.md)** for the complete configuration reference — all parameters, types, defaults, and usage examples.

## Claude Code Plugin

Install the AI assistant for drunk-app to get help configuring `values.yaml`:

```bash
plugin marketplace add baoduy/drunk.charts
plugin install drunk-app
```

Then use `/drunk-app` in any Claude Code session.

## Contributing

Contributions welcome. Open a [GitHub issue](https://github.com/baoduy/drunk.charts/issues) for questions or bugs.

## License

MIT — [Steven Hoang](https://drunkcoding.net)
