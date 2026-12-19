# Drunk App Helm Chart

[![Artifact Hub](https://img.shields.io/endpoint?url=https://artifacthub.io/badge/repository/drunk-app)](https://artifacthub.io/packages/search?repo=drunk-app)

The **drunk-app** Helm chart provides a production-ready framework for deploying applications on Kubernetes. It is a thin wrapper over the [`drunk-lib`](../drunk-lib) library chart — every template in [`templates/`](../drunk-app/templates/) is a single-line include of a `drunk-lib.<name>` named template.

## Table of Contents

- [Overview](#overview)
- [Installation](#installation)
- [Configuration Reference](#configuration-reference)
  - [nameOverride](#nameoverride)
  - [imageCredentials](#imagecredentials)
  - [global](#global)
  - [env](#env)
    - [valueFrom](#valuefrom)
  - [configMap & configFrom](#configmap--configfrom)
  - [secrets & secretFrom](#secrets--secretfrom)
  - [secretProvider](#secretprovider)
  - [tlsSecrets](#tlssecrets)
  - [deployment](#deployment)
    - [Object metadata and priority](#object-metadata-and-priority)
  - [statefulset](#statefulset)
  - [cronJobs](#cronjobs)
  - [jobs](#jobs)
    - [Job and CronJob pod options](#job-and-cronjob-pod-options)
  - [volumes](#volumes)
    - [ConfigMap, Secret, projected and CSI volumes](#configmap-secret-projected-and-csi-volumes)
  - [serviceAccount](#serviceaccount)
    - [General AKS workload identity](#general-aks-workload-identity)
  - [Pod Settings](#pod-settings)
    - [Host namespaces and ports](#host-namespaces-and-ports)
  - [service](#service)
  - [httpRoute](#httproute)
    - [Response headers](#response-headers)
  - [backendTlsPolicy](#backendtlspolicy)
  - [nginxUpstreamSettingsPolicy](#nginxupstreamsettingspolicy)
  - [nginxClientSettingsPolicy](#nginxclientsettingspolicy)
  - [gateway](#gateway)
  - [ingress](#ingress)
  - [resources](#resources)
  - [autoscaling](#autoscaling)
    - [behavior and metrics](#behavior-and-metrics)
  - [Node Scheduling](#node-scheduling)
  - [podDisruptionBudget](#poddisruptionbudget)
  - [defaultNetworkPolicy](#defaultnetworkpolicy)
  - [networkPolicies](#networkpolicies)
- [Usage Examples](#usage-examples)
  - [Zero-downtime Deployment](#zero-downtime-deployment)
- [Upgrade Notes](#upgrade-notes)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)

---

## Overview

### Architecture

`drunk-app` is an **application chart** — a thin wrapper over [`drunk-lib`](../drunk-lib). Each template in `templates/` delegates all rendering to a `drunk-lib.<name>` named template. This means all logic lives in `drunk-lib`, and upgrading `drunk-lib` automatically improves all dependent apps.

```yaml
# Chart.yaml (excerpt)
dependencies:
  - name: drunk-lib
    version: 2.*.*
    repository: "file://../drunk-lib"
```

After pulling a new `drunk-lib` version, run:

```bash
helm dependency update ./drunk-app
```

### How values become a workload

![Consumer values reach drunk-lib through includes; enabled workloads render probes and lifecycle, while invalid shutdown settings stop Helm rendering.](diagrams/workload-render.svg)

`drunk-app` supplies defaults and resource wrappers. The shared helpers render probes, lifecycle and scheduling into an enabled Deployment or StatefulSet.
Review the [upgrade guide](upgrade-guide.md) before changing an existing release's chart pin.

### Key Features

- 🚀 **Deployment & StatefulSet** — choose the right workload type for your app
- ⚙️ **CronJobs & Jobs** — scheduled and one-time batch tasks
- 🔑 **Secrets Management** — inline secrets, external refs, CSI Secrets Store (Azure/AWS/GCP)
- 🔒 **TLS** — inline base64, file-based, or CA-only certificate modes
- 🌐 **Ingress & Gateway API** — classic Ingress or modern HTTPRoute
- 📈 **HPA** — CPU, memory and additional metric specs with optional scaling behavior
- 🛡️ **Network Policies** — a default gateway-only ingress policy, or named, multiple policies with fine-grained rules
- 🔐 **Security** — restricted-profile security contexts, host namespaces always off, no API token and no RBAC by default
- 💾 **Storage** — PVC map and emptyDir volumes

---

## Installation

### Prerequisites

- Check the Kubernetes APIs used by your configuration. Native preStop sleep requires 1.30+; the PDB unhealthy-pod policy is stable in 1.31+.
- Helm 3.0+

### Add Repository

```bash
helm repo add drunk-charts https://baoduy.github.io/drunk.charts/drunk-app
helm repo update
```

### Install

```bash
# Basic install
helm install my-app drunk-charts/drunk-app

# Install with custom values
helm install my-app drunk-charts/drunk-app -f my-values.yaml

# Upgrade
helm upgrade my-app drunk-charts/drunk-app -f my-values.yaml

# Preview rendered manifests
helm template my-app drunk-charts/drunk-app -f my-values.yaml
```

---

## Configuration Reference

All parameters are documented below in the same order they appear in [`values.example.yaml`](../drunk-app/values.example.yaml), which is the canonical reference covering every feature.

---

### nameOverride

Overrides the chart name used in resource labels and naming.

> **Note:** Do not use `fullnameOverride` — update the chart name directly instead.

| Parameter | Type | Default | Required |
|-----------|------|---------|----------|
| `nameOverride` | string | `""` | ❌ |

```yaml
nameOverride: "my-app"
```

---

### imageCredentials

Creates a `kubernetes.io/dockerconfigjson` pull secret for private container registries.

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `imageCredentials.name` | string | `""` | ✅ (if set) | Pull secret resource name |
| `imageCredentials.registry` | string | `""` | ✅ (if set) | Registry URL |
| `imageCredentials.username` | string | `""` | ✅ (if set) | Registry username |
| `imageCredentials.password` | string | `""` | ✅ (if set) | Registry password |

```yaml
imageCredentials:
  name: "my-registry-secret"
  registry: "myregistry.example.com"
  username: "ci-user"
  password: "ci-token"
```

> Set `global.imagePullSecret` to the same value as `imageCredentials.name` to wire the secret to your pods.

---

### global

Settings that apply to all containers in the deployment.

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `global.image` | string | `""` | ✅ | Container image repository |
| `global.tag` | string | `"latest"` | ❌ | Image tag |
| `global.imagePullPolicy` | string | `"IfNotPresent"` | ❌ | `Always`, `IfNotPresent`, or `Never` |
| `global.storageClassName` | string | `""` | ❌ | Default storage class for PVCs |
| `global.imagePullSecret` | string | `""` | ❌ | Pull secret name (must exist in namespace) |

#### Init Container

Runs before the main container starts. Useful for migrations, config generation, or dependency checks.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `global.initContainer.image` | string | `""` | Init container image |
| `global.initContainer.command` | string[] | `[]` | Command to run |

```yaml
global:
  image: "myregistry/myapp"
  tag: "v1.2.3"
  imagePullPolicy: "IfNotPresent"
  storageClassName: "fast-ssd"
  imagePullSecret: "my-registry-secret"
  initContainer:
    image: "myregistry/init-tool"
    command: ["sh", "-c", "echo Init complete;"]
```

---

### env

Environment variables supplied directly to containers. Plain values render as quoted strings; use `configMap` to create a ConfigMap instead.

```yaml
env:
  NODE_ENV: "production"
  PORT: "8080"
  LOG_LEVEL: "info"
```

#### valueFrom

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `env.<name>` | scalar or object | — (omitted) | A literal value, or an object containing `valueFrom` |
| `env.<name>.valueFrom` | object | — (omitted) | Complete Kubernetes environment source; replaces literal `value` |
| `env.<name>.valueFrom.fieldRef` | object | — (omitted) | Pod field, such as `metadata.name` or `metadata.namespace` |
| `env.<name>.valueFrom.secretKeyRef` | object | — (omitted) | Key in an existing Secret |
| `env.<name>.valueFrom.configMapKeyRef` | object | — (omitted) | Key in an existing ConfigMap |
| `env.<name>.valueFrom.resourceFieldRef` | object | — (omitted) | Container resource quantity, with optional divisor |

Sources apply to Deployment and StatefulSet main and init containers, plus Job and CronJob containers.
The chart passes the source map through without validating its contents. An object without a `valueFrom` key retains literal string rendering.

```yaml
env:
  LOG_LEVEL: info
  POD_NAME:
    valueFrom:
      fieldRef: {fieldPath: metadata.name}
  POD_NAMESPACE:
    valueFrom:
      fieldRef: {fieldPath: metadata.namespace}
  DB_PASSWORD:
    valueFrom:
      secretKeyRef: {name: database-access, key: password}
  APP_MODE:
    valueFrom:
      configMapKeyRef: {name: runtime-settings, key: mode}
  MEMORY_LIMIT:
    valueFrom:
      resourceFieldRef: {resource: limits.memory, divisor: 1Mi}
```

Create referenced Secrets and ConfigMaps separately. See the [library source reference](../drunk-lib/README.md#environment-sources-and-volume-types).

---

### configMap & configFrom

#### configMap

Key-value entries stored in a Kubernetes ConfigMap and injected as environment variables.

```yaml
configMap:
  APP_TIMEOUT: "30"
  FEATURE_FLAG: "enabled"
```

#### configFrom

Reference existing ConfigMaps by name to inject all their keys as environment variables into the container.

```yaml
configFrom:
  - "shared-config"
  - "environment-config"
```

---

### secrets & secretFrom

#### secrets

Inline secrets stored in a Kubernetes Secret (base64-encoded at rest in etcd).

> ⚠️ Do not commit plaintext secrets to source control. Use `secretProvider` for production workloads.

```yaml
secrets:
  DATABASE_PASSWORD: "my-password"
  API_KEY: "my-api-key"
```

#### secretFrom

Reference existing Secrets by name to inject all their keys as environment variables.

```yaml
secretFrom:
  - "database-credentials"
  - "external-api-keys"
```

---

### secretProvider

Wires the [CSI Secrets Store](https://secrets-store-csi-driver.sigs.k8s.io/) driver to fetch secrets from an external vault. Renders a `SecretProviderClass` resource. Auto-generates `secretObjects` from `objects[]` if not provided.

#### Top-level

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `secretProvider.enabled` | bool | `false` | ❌ | Render the `SecretProviderClass` |
| `secretProvider.name` | string | `<app>-spc` | ❌ | Override the resource name |

#### provider

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `secretProvider.provider.name` | string | `"azure"` | ✅ | Cloud provider: `azure`, `aws`, or `gcp` |
| `secretProvider.provider.tenantId` | string | `""` | ❌ | Azure tenant ID |
| `secretProvider.provider.vaultName` | string | `""` | ✅ | Vault or secrets store name |
| `secretProvider.provider.userAssignedIdentityID` | string | `""` | ❌ | Azure user-assigned managed identity |
| `secretProvider.provider.clientID` | string | — | ❌ | Client id of the workload identity used to read the vault. Written as the `clientID` parameter only when set; never taken from `userAssignedIdentityID` |
| `secretProvider.provider.useVMManagedIdentity` | bool | `true` | ❌ | Use the node's VM managed identity. Set `false` for workload identity |
| `secretProvider.provider.usePodIdentity` | bool | `false` | ❌ | Use AAD Pod Identity (Azure, legacy) |
| `secretProvider.provider.useWorkloadIdentity` | bool | `false` | ❌ | Use Workload Identity (recommended) |

#### objects[]

Each entry maps to one secret or certificate in the vault.

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `objectName` | string | ✅ | Secret name in the vault |
| `objectType` | string | ✅ | `secret`, `cert`, or `key` |
| `objectFormat` | string | ❌ | `pem` or `pfx` (for certs) |
| `objectEncoding` | string | ❌ | `base64` or `utf-8` |

```yaml
secretProvider:
  enabled: true
  name: "my-secret-class"
  provider:
    name: aws
    vaultName: "my-secrets-store"
    useWorkloadIdentity: true
  objects:
    - objectName: db-password
      objectType: secret
    - objectName: tls-cert
      objectType: cert
      objectFormat: pfx
      objectEncoding: base64
```

#### Workload identity

To read Azure Key Vault with [workload identity](https://learn.microsoft.com/azure/aks/workload-identity-overview), the pod needs the `azure.workload.identity/use` label, its service account needs the identity's client id annotation, and the `SecretProviderClass` needs the same client id with VM managed identity turned off:

```yaml
nameOverride: notification-api

global:
  image: ghcr.io/baoduy/notification-api
  tag: latest

serviceAccount:
  enabled: true
  annotations:
    azure.workload.identity/client-id: "11111111-2222-3333-4444-555555555555"

deployment:
  enabled: true
  ports:
    http: 8080
  podLabels:
    azure.workload.identity/use: "true"

secretProvider:
  enabled: true
  provider:
    tenantId: "99999999-8888-7777-6666-555555555555"
    vaultName: drunk-kv
    clientID: "11111111-2222-3333-4444-555555555555"
    useVMManagedIdentity: false
  objects:
    - ConnectionStrings--Default
```

---

### tlsSecrets

Creates `kubernetes.io/tls` Kubernetes Secrets for TLS termination. Supports three modes per named entry.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `tlsSecrets.<name>.enabled` | bool | `false` | Create this Secret |
| `tlsSecrets.<name>.crt` | string | `""` | Base64-encoded certificate |
| `tlsSecrets.<name>.key` | string | `""` | Base64-encoded private key |
| `tlsSecrets.<name>.crtFile` | string | `""` | Path to cert file (read at render time) |
| `tlsSecrets.<name>.keyFile` | string | `""` | Path to key file (read at render time) |
| `tlsSecrets.<name>.caFile` | string | `""` | Path to CA file (optional, file mode) |
| `tlsSecrets.<name>.ca` | string | `""` | Base64-encoded CA certificate (CA-only mode) |

#### Mode 1: Inline base64

```yaml
tlsSecrets:
  cloudflare:
    enabled: true
    crt: "<base64-encoded-certificate>"
    key: "<base64-encoded-private-key>"
```

#### Mode 2: File-based (reads bundled chart files at `helm template`/`install` time)

```yaml
tlsSecrets:
  my-cert:
    enabled: true
    crtFile: "certs/my.crt"
    keyFile: "certs/my.key"
    caFile: "certs/my-ca.crt"   # optional
```

These paths must exist inside the consumer chart package; `.Files.Get` does not read arbitrary files from the shell working directory.

#### Mode 3: CA-only (disabled by default)

> ⚠️ CA-only entries are not valid for `kubernetes.io/tls`, which requires both `tls.crt` and `tls.key`. Set `enabled: false` unless you provide `crt`+`key` as well.

```yaml
tlsSecrets:
  dev-ca:
    enabled: false
    ca: "<base64-encoded-ca-certificate>"
```

---

### deployment

Controls the main `Deployment` resource.

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `deployment.enabled` | bool | `true` | ❌ | Render the Deployment. Set `false` for cron-only apps |
| `deployment.replicaCount` | int | `1` | ❌ | Desired number of replicas |
| `deployment.ports.http` | int | `8080` | ❌ | HTTP container port |
| `deployment.ports.tcp` | int | — | ❌ | Additional TCP container port |
| `deployment.liveness` | string or object | — (omitted) | ❌ | HTTP path shorthand or raw Kubernetes probe map |
| `deployment.readiness` | string or object | — (omitted) | ❌ | HTTP path shorthand or raw Kubernetes probe map |
| `deployment.startup` | string or object | — (omitted) | ❌ | Startup path shorthand or raw probe map |
| `deployment.terminationGracePeriodSeconds` | int | — (Kubernetes default) | ❌ | Pod termination budget in seconds |
| `deployment.preStopSleepSeconds` | int | — (omitted) | ❌ | Native preStop sleep; requires Kubernetes 1.30+ |
| `deployment.lifecycle` | object | — (omitted) | ❌ | Raw main-container lifecycle; overrides convenience sleep, including when empty |
| `deployment.minReadySeconds` | int | — (omitted) | ❌ | Minimum ready interval; explicit `0` is retained |
| `deployment.progressDeadlineSeconds` | int | — (omitted) | ❌ | Deployment progress deadline; explicit values are retained |
| `deployment.revisionHistoryLimit` | int | — (omitted) | ❌ | Retained old ReplicaSets; explicit `0` is retained |
| `deployment.command` | string[] | `[]` | ❌ | Override container entrypoint |
| `deployment.args` | string[] | `[]` | ❌ | Container arguments |
| `deployment.podAnnotations` | object | `{}` | ❌ | Annotations added to each pod |
| `deployment.podLabels` | object | `{}` | ❌ | Labels added to each pod (values are rendered as text). `app.kubernetes.io/name` and `app.kubernetes.io/instance` are refused |
| `deployment.labels` | object | — (omitted) | ❌ | Extra Deployment object labels; standard label keys are refused |
| `deployment.annotations` | object | — (omitted) | ❌ | Deployment object annotations |
| `deployment.priorityClassName` | string | — (omitted) | ❌ | PriorityClass name on the pod spec |

#### Object metadata and priority

`labels` and `annotations` belong to the Deployment or StatefulSet object. They do not populate pod metadata; use the workload's `podLabels` and `podAnnotations` for that.
Values in both object metadata maps render as strings. Object labels cannot replace keys supplied by `app.labels`: `helm.sh/chart`, `app.kubernetes.io/name`, `app.kubernetes.io/instance`, `app.kubernetes.io/managed-by`, and `app.kubernetes.io/version` when the chart has an app version.
`priorityClassName` is emitted only when non-empty, on Deployment and StatefulSet pods. Configure the named PriorityClass in the cluster separately.

```yaml
deployment:
  labels: {team: payments}
  annotations: {reloader.stakater.com/auto: "true"}
  priorityClassName: app-critical
```

Use the same three keys under `statefulset` for that workload. See [library metadata and priority](../drunk-lib/README.md#workload-object-metadata-and-priority).

#### Probes and graceful shutdown

These keys configure the main container only. Init containers, Jobs and CronJobs do not use them.
A non-empty probe map passes through unchanged: use `httpGet` (including HTTPS), `tcpSocket`, `exec` or `grpc`, plus Kubernetes probe timing fields.
An empty string or map emits no probe. String shorthand uses the named `http` port; define that container port.
Liveness shorthand keeps `initialDelaySeconds: 60` and `periodSeconds: 300`; readiness shorthand adds only `httpGet`.
Startup shorthand uses `periodSeconds: 5` and `failureThreshold: 30`.

```yaml
deployment:
  ports: {http: 8080}
  liveness: "/healthz"
  readiness:
    httpGet: {path: /healthz/ready, port: http}
    periodSeconds: 5
    failureThreshold: 3
  startup: "/healthz"
  terminationGracePeriodSeconds: 45
  preStopSleepSeconds: 10
```

`preStopSleepSeconds` emits native `preStop.sleep.seconds`, so no shell or sleep binary is needed in the image.
Use Kubernetes **1.30+** with the `PodLifecycleSleepAction` feature gate enabled (beta and enabled by default in 1.30).
See the [Kubernetes lifecycle update](https://kubernetes.io/blog/2025/05/14/kubernetes-v1-33-updates-to-container-lifecycle/).
Set an explicit grace period that leaves time for the app to finish after the sleep.
When both convenience values are present, sleep greater than or equal to the grace period fails rendering, even if `lifecycle` overrides the sleep.
Without an explicit grace period, the chart performs no comparison; Kubernetes supplies its pod default.

A raw `lifecycle` key, including `{}`, takes precedence over convenience sleep. For an HTTP shutdown hook instead:

```yaml
deployment:
  terminationGracePeriodSeconds: 45
  lifecycle:
    preStop:
      httpGet: {path: /shutdown, port: 8080}
```

#### Rolling Update Strategy

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `deployment.strategy.type` | string | `"RollingUpdate"` | `RollingUpdate` or `Recreate` |
| `deployment.strategy.maxSurge` | int or percentage string | `1` | Max extra pods; explicit `0` is retained |
| `deployment.strategy.maxUnavailable` | int or percentage string | `0` | Max unavailable pods; explicit `0` is retained |

> `maxSurge` and `maxUnavailable` are ignored when `strategy.type: Recreate`; no `rollingUpdate` block is emitted. For RollingUpdate, both cannot be zero (`0` or `"0%"`): Helm fails rendering. The defaults are `1` / `0` when absent. `minReadySeconds`, `progressDeadlineSeconds` and `revisionHistoryLimit` render only when supplied. Use Kubernetes-valid values; the chart preserves them without range validation.

```yaml
deployment:
  enabled: true
  replicaCount: 2
  ports:
    http: 8080
    tcp: 9090
  liveness: "/healthz"
  readiness: "/healthz/ready"
  args:
    - "--config"
    - "/app/config.yaml"
  podAnnotations:
    prometheus.io/scrape: "true"
  strategy:
    type: "RollingUpdate"
    maxSurge: "1"
    maxUnavailable: "0"
```

---

### statefulset

Controls a `StatefulSet` resource. Use for workloads requiring stable network identity or ordered pod management (databases, queues).

The [probe and shutdown rules](#probes-and-graceful-shutdown) also apply under `statefulset`. `statefulset.minReadySeconds` renders only when present, including `0`. Deployment progress deadlines and revision-history controls do not apply to StatefulSets.

> Enable either `deployment` or `statefulset`, not both simultaneously.

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `statefulset.enabled` | bool | `false` | ❌ | Render the StatefulSet |
| `statefulset.replicaCount` | int | `1` | ❌ | Number of replicas |
| `statefulset.ports.http` | int | — (omitted) | ❌ | HTTP container port |
| `statefulset.ports.tcp` | int | — | ❌ | Additional TCP container port |
| `statefulset.liveness` | string or object | — (omitted) | ❌ | HTTP path shorthand or raw Kubernetes probe map |
| `statefulset.readiness` | string or object | — (omitted) | ❌ | HTTP path shorthand or raw Kubernetes probe map |
| `statefulset.startup` | string or object | — (omitted) | ❌ | Startup path shorthand or raw probe map |
| `statefulset.terminationGracePeriodSeconds` | int | — (Kubernetes default) | ❌ | Pod termination budget in seconds |
| `statefulset.preStopSleepSeconds` | int | — (omitted) | ❌ | Native preStop sleep; requires Kubernetes 1.30+ |
| `statefulset.lifecycle` | object | — (omitted) | ❌ | Raw main-container lifecycle; overrides convenience sleep, including when empty |
| `statefulset.minReadySeconds` | int | — (omitted) | ❌ | Minimum ready interval; explicit `0` is retained |
| `statefulset.command` | string[] | `[]` | ❌ | Override container entrypoint |
| `statefulset.args` | string[] | `[]` | ❌ | Container arguments |
| `statefulset.podAnnotations` | object | `{}` | ❌ | Annotations added to each pod |
| `statefulset.podLabels` | object | `{}` | ❌ | Labels added to each pod (values are rendered as text). `app.kubernetes.io/name` and `app.kubernetes.io/instance` are refused |
| `statefulset.labels` | object | — (omitted) | ❌ | Extra StatefulSet object labels; standard label keys are refused |
| `statefulset.annotations` | object | — (omitted) | ❌ | StatefulSet object annotations |
| `statefulset.priorityClassName` | string | — (omitted) | ❌ | PriorityClass name on the pod spec |

The [object metadata and priority rules](#object-metadata-and-priority) apply here too.

```yaml
deployment:
  enabled: false
statefulset:
  enabled: true
  replicaCount: 3
  ports:
    http: 8080
  liveness: "/healthz"
  podAnnotations:
    app.kubernetes.io/component: "database"
```

---

### cronJobs

A list of `CronJob` resources. Each uses the global image unless overridden at the job level.

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `cronJobs[].name` | string | ✅ | Job name — must be unique within the chart |
| `cronJobs[].schedule` | string | ✅ | Cron schedule expression (e.g. `"0 2 * * *"`) |
| `cronJobs[].command` | string[] | ❌ | Entrypoint command |
| `cronJobs[].args` | string[] | ❌ | Command arguments |
| `cronJobs[].restartPolicy` | string | `"OnFailure"` | `OnFailure`, `Never`, or `Always` |
| `cronJobs[].nodeSelector` | object | ❌ | Inherit app selector when absent; replace it when present; `{}` disables inheritance |
| `cronJobs[].tolerations` | object[] | ❌ | Inherit app tolerations when absent; replace them when present; `[]` disables inheritance |
| `cronJobs[].affinity` | object | ❌ | Inherit only app node affinity; supplied map replaces it; `{}` disables inheritance |
| `cronJobs[].podLabels` | object | ❌ | Labels on this entry's pod template; omitted by default |
| `cronJobs[].podAnnotations` | object | ❌ | Annotations on this entry's pod template; omitted by default |
| `cronJobs[].resources` | object | ❌ | Inherit app resources when absent; replace them when present; `{}` clears them |

See [Job and CronJob pod options](#job-and-cronjob-pod-options) for the shared replacement rules.

```yaml
cronJobs:
  - name: "daily-backup"
    schedule: "0 2 * * *"
    command: ["/app/backup.sh"]
    restartPolicy: OnFailure
  - name: "weekly-cleanup"
    schedule: "0 4 * * 0"
    args:
      - "--purge"
      - "--older-than=30d"
    restartPolicy: OnFailure
```

---

### jobs

A list of one-time `Job` resources. Useful for database migrations or data seeding on deploy.

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `jobs[].name` | string | ✅ | Job name — must be unique within the chart |
| `jobs[].command` | string[] | ❌ | Entrypoint command |
| `jobs[].args` | string[] | ❌ | Command arguments |
| `jobs[].restartPolicy` | string | `"OnFailure"` | `OnFailure` or `Never` |
| `jobs[].nodeSelector` | object | ❌ | Inherit app selector when absent; replace it when present; `{}` disables inheritance |
| `jobs[].tolerations` | object[] | ❌ | Inherit app tolerations when absent; replace them when present; `[]` disables inheritance |
| `jobs[].affinity` | object | ❌ | Inherit only app node affinity; supplied map replaces it; `{}` disables inheritance |
| `jobs[].podLabels` | object | ❌ | Labels on this entry's pod template; omitted by default |
| `jobs[].podAnnotations` | object | ❌ | Annotations on this entry's pod template; omitted by default |
| `jobs[].resources` | object | ❌ | Inherit app resources when absent; replace them when present; `{}` clears them |

```yaml
jobs:
  - name: "db-migrate"
    command: ["/app/migrate.sh"]
    restartPolicy: OnFailure
  - name: "seed-data"
    args: ["--seed", "--env=production"]
```

#### Job and CronJob pod options

Jobs and CronJobs inherit top-level `nodeSelector`, `tolerations` and only `affinity.nodeAffinity` when the corresponding per-entry key is absent.
App `affinity.podAffinity`, `affinity.podAntiAffinity`, `podAntiAffinityPreset` and `topologySpreadConstraints` are never inherited.
A supplied per-entry `affinity` map passes through completely, including explicit pod affinity.
Each supplied scheduling key replaces its entire inherited value independently; maps and lists are not merged.

![Jobs and CronJobs select app node placement when an entry key is absent, replace it when supplied, and omit it for an empty override.](diagrams/job-placement.svg)

```yaml
nodeSelector: {pool: application}
tolerations:
  - key: application
    operator: Exists
    effect: NoSchedule
jobs:
  - name: schema-update
    command: ["/app/migrate"]
    nodeSelector: {pool: batch}
    tolerations: [{key: batch, operator: Exists, effect: NoSchedule}]
    affinity: {}
    podLabels: {task: schema-update}
    podAnnotations: {tracking: schema-update}
    resources:
      requests: {cpu: 250m, memory: 256Mi}
cronJobs:
  - name: nightly-report
    schedule: "0 2 * * *"
    nodeSelector: {}
    tolerations: []
    affinity: {}
    resources: {}
```

The CronJob example disables all three inherited placement keys and clears inherited resources.
Per-entry `resources` replaces the complete app resources map: supplying only `requests` also removes inherited `limits`.
`podLabels` and `podAnnotations` add string values to this entry's pod template, not its Job or CronJob object.
Empty metadata maps produce no pod metadata block. App pod metadata and priority are not inherited by Jobs.
Job names still have a random suffix. Review the [migration hazard](upgrade-guide.md#breaking-changes-and-migration-hazards) and [library batch options](../drunk-lib/README.md#job-and-cronjob-pod-options).

---

### volumes

A **map** of volumes mounted into containers. The map key names the pod volume; PVCs use `<app.name>-<key>`.

#### PVC Volume

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `<name>.size` | string | ✅ | PVC size (e.g. `"2Gi"`) |
| `<name>.accessMode` | string | ✅ | `ReadWriteOnce`, `ReadWriteMany`, or `ReadOnlyMany` |
| `<name>.mountPath` | string | ✅ | Absolute mount path inside the container |
| `<name>.storageClassName` | string | ❌ | Overrides `global.storageClassName` |
| `<name>.subPath` | string | ❌ | Mount only this sub-path within the volume |
| `<name>.readOnly` | bool | `false` | Mount as read-only |

#### EmptyDir Volume

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `<name>.mountPath` | string | ✅ | Absolute mount path inside the container |
| `<name>.emptyDir` | bool or object | ✅ | `true` creates plain emptyDir; a non-empty map supplies its settings |
| `<name>.emptyDir.medium` | string | ❌ | Empty string for node storage, or `Memory` for memory-backed storage |
| `<name>.emptyDir.sizeLimit` | quantity string | ❌ | Optional emptyDir size limit, such as `64Mi` |
| `<name>.readOnly` | bool | `false` | Mount as read-only |

```yaml
volumes:
  app-data:
    size: "10Gi"
    storageClassName: "fast-ssd"
    accessMode: "ReadWriteOnce"
    mountPath: "/app/data"
    subPath: "myapp"
    readOnly: false
  logs:
    size: "2Gi"
    accessMode: "ReadWriteOnce"
    mountPath: "/var/log/app"
  tmp:
    mountPath: "/tmp"
    readOnly: false
    emptyDir: true
```

> **Required when `readOnlyRootFilesystem: true`** (the default): always add a `tmp` emptyDir so the container can write temporary files.

> **Common mistake:** `volumes` is a **map** (key → object), not an array. Do not write `- name: tmp`. Write `tmp:` as a key.

#### ConfigMap, Secret, projected and CSI volumes

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `volumes.<name>.configMap` | object | — (omitted) | Kubernetes ConfigMap volume source |
| `volumes.<name>.secret` | object | — (omitted) | Kubernetes Secret volume source |
| `volumes.<name>.projected` | object | — (omitted) | Kubernetes projected volume, including `sources` |
| `volumes.<name>.csi` | object | — (omitted) | Kubernetes inline CSI volume source |

Choose exactly one source key per entry from `configMap`, `secret`, `projected`, `csi` and `emptyDir`.
Multiple keys fail rendering even when one is empty or false. The four new source maps pass through unchanged and create no PVC.
No source, `emptyDir: false`, or `emptyDir: {}` retains PVC rendering and mounting. Use `emptyDir: true` for an emptyDir without settings.
Sources and mount options work on all four workloads, including Deployment and StatefulSet init-container mounts.

```yaml
volumes:
  app-settings:
    mountPath: /etc/app/settings.yaml
    subPath: settings.yaml
    readOnly: true
    configMap:
      name: runtime-settings
      items: [{key: settings.yaml, path: settings.yaml}]
  app-credentials:
    mountPath: /etc/app/credentials
    readOnly: true
    secret: {secretName: database-access}
  app-projection:
    mountPath: /etc/app/projected
    readOnly: true
    projected:
      sources:
        - configMap: {name: runtime-settings}
        - secret: {name: database-access}
  app-files:
    mountPath: /mnt/app-files
    readOnly: true
    csi:
      driver: example.csi.k8s.io
      readOnly: true
      volumeAttributes: {bucket: app-files}
  scratch:
    mountPath: /scratch
    emptyDir: {medium: Memory, sizeLimit: 64Mi}
```

Create referenced objects and install the appropriate CSI driver separately; the driver name above is a placeholder.
See [library volume sources](../drunk-lib/README.md#environment-sources-and-volume-types).

---

### serviceAccount

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `serviceAccount.enabled` | bool | `true` | Create a dedicated ServiceAccount and set every pod's `serviceAccountName` |
| `serviceAccount.name` | string | `""` | Override the account name; empty uses the app name |
| `serviceAccount.automountToken` | bool | `false` | Set API token mounting on both the account and every pod |
| `serviceAccount.annotations` | object | `{}` | Annotations (e.g. IRSA, Workload Identity bindings) |

These charts create no Role, ClusterRole, RoleBinding or ClusterRoleBinding; grant required API permissions separately.
API token mounting is off by default. Deployment, StatefulSet, Job and CronJob pods keep it off even with `serviceAccount.enabled: false`, unless `serviceAccount.automountToken: true` is set. Enable it only when the app needs the Kubernetes API.
Disabling token mounting does not revoke RBAC grants or remove credentials supplied another way.
Starting with 2.1, dedicated accounts are enabled by default; set `serviceAccount.enabled: false` to retain the previous account behavior.
Upgrades replace pods and require reconciling any existing unmanaged account with the same name.

#### General AKS workload identity

Use this to reach Azure Storage, Service Bus or another authorized Azure resource through the Azure Identity SDK. It is independent of Key Vault CSI; for Key Vault secrets see [secretProvider workload identity](#workload-identity). The same block is in `values.example.yaml`.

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

- Enable the AKS OIDC issuer and workload identity on the cluster.
- Create a federated credential for the cluster issuer, with subject `system:serviceaccount:<release-namespace>:azure-app` and audience `api://AzureADTokenExchange`.
- Assign the managed identity only the Azure role it needs on the target resource. The client ID above is a placeholder.
- For a StatefulSet use `statefulset.podLabels`; batch pods use each job's `podLabels`.

The AKS webhook projects an Azure audience token separately from the disabled Kubernetes API token. See Microsoft's [workload identity guide](https://learn.microsoft.com/en-us/azure/aks/workload-identity-overview).

---

### Pod Settings

#### podAnnotations

Pod annotations are set per workload with `deployment.podAnnotations` and `statefulset.podAnnotations`. Pod labels work the same way with `deployment.podLabels` and `statefulset.podLabels`.

```yaml
deployment:
  podAnnotations:
    prometheus.io/scrape: "true"
    prometheus.io/port: "8080"
```

Since 2.2 the default contexts are compatible with the Linux [restricted Pod Security Standard](https://kubernetes.io/docs/concepts/security/pod-security-standards/). Deployment, StatefulSet, Job and CronJob pods use the same contexts, and Deployment and StatefulSet init containers share the main container context. These defaults do not enforce admission once you override them.

Helm merges your context maps with the chart's. Override any key on its own; set a key to `null` to remove it. An empty map does not clear the merged defaults.

`drunk-lib` applies the same restricted values as a fallback when a consumer chart gives no context. A direct library consumer gets no merge: an explicit context replaces the fallback exactly. See the [library fallback contract](../drunk-lib/README.md#security-context-fallbacks-22-breaking-defaults).

#### podSecurityContext

Security context applied at the **pod** level.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `podSecurityContext.runAsNonRoot` | bool | `true` | Refuse to run any container as UID 0 |
| `podSecurityContext.runAsUser` | int | `10000` | UID to run the container as |
| `podSecurityContext.runAsGroup` | int | `10000` | GID to run the container as |
| `podSecurityContext.fsGroup` | int | `10000` | File system group for mounted volumes |
| `podSecurityContext.seccompProfile.type` | string | `RuntimeDefault` | Seccomp profile for every container |
| `podSecurityContext.fsGroupChangePolicy` | string | `OnRootMismatch` | Change volume ownership only when the root does not match |

#### securityContext

Security context applied at the **container** level.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `securityContext.privileged` | bool | `false` | Never run the container privileged |
| `securityContext.allowPrivilegeEscalation` | bool | `false` | Prevent privilege escalation |
| `securityContext.readOnlyRootFilesystem` | bool | `true` | Mount the root filesystem read-only |
| `securityContext.runAsNonRoot` | bool | `true` | Refuse to run as UID 0 |
| `securityContext.capabilities.drop` | string[] | `["ALL"]` | Linux capabilities to drop |

The chart defaults, written out:

```yaml
podSecurityContext:
  runAsNonRoot: true
  seccompProfile:
    type: RuntimeDefault
  fsGroupChangePolicy: OnRootMismatch
  fsGroup: 10000
  runAsUser: 10000
  runAsGroup: 10000

securityContext:
  privileged: false
  capabilities:
    drop:
      - ALL
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
  runAsNonRoot: true
```

To change one key, set only that key. This keeps every other default:

```yaml
podSecurityContext:
  fsGroupChangePolicy: Always
```

#### Host namespaces and ports

Every pod always renders `hostNetwork: false`, `hostPID: false` and `hostIPC: false`. No value enables host namespaces or renders `hostPort`. The chart grants no Kubernetes RBAC permissions; existing external credentials or RBAC grants remain the cluster owner's responsibility.

---

### service

A `ClusterIP` Service is always created automatically. Override the type if external access is needed without an Ingress.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `service.type` | string | `"ClusterIP"` | `ClusterIP`, `NodePort`, or `LoadBalancer` |

```yaml
service:
  type: ClusterIP
```

---

### httpRoute

Creates an [HTTPRoute](https://gateway-api.sigs.k8s.io/api-types/httproute/) resource for the Kubernetes Gateway API.

> **Prerequisite:** A Gateway API controller must be installed (e.g. NGINX Gateway Fabric, Cilium, Istio).

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `httpRoute.enabled` | bool | `false` | ❌ | Render the HTTPRoute |
| `httpRoute.parentRefs[]` | object[] | `[]` | ✅ (if enabled) | Gateways to attach to |
| `httpRoute.parentRefs[].name` | string | — | ✅ | Gateway resource name |
| `httpRoute.parentRefs[].namespace` | string | — | ✅ | Gateway namespace |
| `httpRoute.parentRefs[].sectionName` | string | — | ❌ | Listener name on the Gateway |
| `httpRoute.hostnames[]` | string[] | `[]` | ❌ | Hostname matches for routing |
| `httpRoute.tlsValidation.caCertificateRefs[]` | object[] | `[]` | ❌ | CA refs for backend TLS validation |

```yaml
httpRoute:
  enabled: true
  parentRefs:
    - name: my-gateway
      namespace: gateway-system
      sectionName: https
  tlsValidation:
    caCertificateRefs:
      - group: ""
        kind: ConfigMap
        name: cloudflare-origin-ca
  hostnames:
    - "myapp.example.com"
```

#### Response headers

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `httpRoute.rules[].filters[].type` | string | — (required per filter) | Use `ResponseHeaderModifier` for response headers |
| `httpRoute.rules[].filters[].responseHeaderModifier.set` | object[] | — (omitted) | Header name/value pairs to set |
| `httpRoute.rules[].filters[].responseHeaderModifier.add` | object[] | — (omitted) | Header name/value pairs to add |
| `httpRoute.rules[].filters[].responseHeaderModifier.remove` | string[] | — (omitted) | Header names to remove |

Only non-empty lists render; there is no filter by default. Use a Gateway controller supporting this filter.

```yaml
httpRoute:
  enabled: true
  rules:
    - filters:
        - type: ResponseHeaderModifier
          responseHeaderModifier:
            set: [{name: X-Content-Type-Options, value: nosniff}]
            add: [{name: X-App, value: storefront}]
            remove: [Server]
```

See [library response headers](../drunk-lib/README.md#response-headers).

---

### backendTlsPolicy

`httpRoute.enabled: true` together with non-empty `httpRoute.tlsValidation` emits a `gateway.networking.k8s.io/v1` BackendTLSPolicy.
It targets this chart's Service in the release namespace, regardless of `httpRoute.namespace`.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `backendTlsPolicy.sectionName` | string | `https` | Target Service port name; empty also falls back to `https` |
| `backendTlsPolicy.hostname` | string | Validation hostname, then first route hostname | Non-empty override for the backend certificate hostname |
| `backendTlsPolicy.options` | object | `{tls-verify-depth: "1"}` | Entire options map; `{}` removes the default option |
| `httpRoute.tlsValidation.hostname` | string | First route hostname, when available | Used unless the policy supplies a non-empty hostname |
| `httpRoute.tlsValidation.wellKnownCACertificates` | string | — (omitted) | Passed through as an alternative to CA references |

The validation map, including `caCertificateRefs`, passes through; hostname is emitted once.
Supply a hostname explicitly when neither validation nor route provides one. Provide a Service port matching `sectionName` and the required Gateway API CRD/controller support.

```yaml
service:
  ports: {http: 8080, https: 8443}
httpRoute:
  enabled: true
  hostnames: [storefront.example.com]
  tlsValidation:
    caCertificateRefs: [{group: "", kind: ConfigMap, name: backend-trust}]
backendTlsPolicy:
  sectionName: https
  hostname: backend.example.com
  options: {tls-verify-depth: "2"}
```

This policy is also part of `drunk-lib.all`. Check the [namespace migration note](upgrade-guide.md#breaking-changes-and-migration-hazards) and [library TLS settings](../drunk-lib/README.md#backend-tls-validation).

---

### nginxUpstreamSettingsPolicy

An opt-in `gateway.nginx.org/v1alpha1` UpstreamSettingsPolicy named `<app.fullname>-upstream-settings`.
Its `spec.targetRefs` list points to this chart's Service in the release namespace; target and namespace cannot be overridden.
Enable the Service and install the [NGINX Gateway Fabric 2.5.1 policy CRDs](https://github.com/nginx/nginx-gateway-fabric/blob/v2.5.1/deploy/crds.yaml) with a compatible controller.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `nginxUpstreamSettingsPolicy.enabled` | bool | `false` | Render the policy independently of Service rendering |
| `nginxUpstreamSettingsPolicy.keepAlive.connections` | int | — (omitted) | Idle connection count; `0` disables upstream keep-alive |
| `nginxUpstreamSettingsPolicy.keepAlive.requests` | int | — (omitted) | Requests per connection |
| `nginxUpstreamSettingsPolicy.keepAlive.time` | string | — (omitted) | Connection duration |
| `nginxUpstreamSettingsPolicy.keepAlive.timeout` | string | — (omitted) | Idle timeout |
| `nginxUpstreamSettingsPolicy.loadBalancingMethod` | string | — (omitted) | NGF method, such as `least_conn` or `hash consistent` |
| `nginxUpstreamSettingsPolicy.hashMethodKey` | string | — (omitted) | NGINX variable needed by hash methods |
| `nginxUpstreamSettingsPolicy.zoneSize` | string | — (omitted) | Shared upstream zone size |

```yaml
nginxUpstreamSettingsPolicy:
  enabled: true
  keepAlive: {connections: 16, requests: 500, time: "1h", timeout: "45s"}
  loadBalancingMethod: "hash consistent"
  hashMethodKey: "$request_uri"
  zoneSize: "1m"
```

Omitting the block or setting `enabled: false` emits nothing. Non-empty settings pass through; unspecified settings use controller defaults.
See [library NGF policies](../drunk-lib/README.md#nginx-gateway-fabric-policies).

---

### nginxClientSettingsPolicy

An opt-in `gateway.nginx.org/v1alpha1` ClientSettingsPolicy named `<app.fullname>-client-settings`.
Its single `spec.targetRef` points to this chart's HTTPRoute in the release namespace; target and namespace cannot be overridden.
Enable `httpRoute` separately and install the same [NGF policy CRDs](https://github.com/nginx/nginx-gateway-fabric/blob/v2.5.1/deploy/crds.yaml) and compatible controller.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `nginxClientSettingsPolicy.enabled` | bool | `false` | Render independently of HTTPRoute rendering |
| `nginxClientSettingsPolicy.body.maxSize` | string | — (omitted) | Request body size limit; `"0"` disables the limit |
| `nginxClientSettingsPolicy.body.timeout` | string | — (omitted) | Request body read timeout |
| `nginxClientSettingsPolicy.keepAlive.requests` | int | — (omitted) | Requests per connection |
| `nginxClientSettingsPolicy.keepAlive.time` | string | — (omitted) | Connection duration |
| `nginxClientSettingsPolicy.keepAlive.timeout.server` | string | — (omitted) | Idle timeout; `"0"` disables client keep-alive |
| `nginxClientSettingsPolicy.keepAlive.timeout.header` | string | — (omitted) | Timeout advertised in the Keep-Alive response header; requires `server` |

```yaml
httpRoute:
  enabled: true
nginxClientSettingsPolicy:
  enabled: true
  body: {maxSize: "8m", timeout: "20s"}
  keepAlive:
    requests: 500
    time: "1h"
    timeout: {server: "75s", header: "60s"}
```

Absent or disabled policies emit nothing; non-empty `body` and `keepAlive` maps pass through without chart defaults.
See [library NGF policies](../drunk-lib/README.md#nginx-gateway-fabric-policies).

---

### gateway

Creates a `Gateway` resource for the Kubernetes Gateway API. Typically managed at the infrastructure level — use `httpRoute` for application-level routing.

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `gateway.enabled` | bool | `false` | ❌ | Render the Gateway |
| `gateway.gatewayClassName` | string | — | ✅ (if enabled) | GatewayClass to bind to |
| `gateway.listeners[]` | object[] | `[]` | ✅ (if enabled) | Listener specifications |

See [`drunk-app/README.md`](../drunk-app/README.md#gateway-api-gateway--httproute) for the `listeners[]` schema.

---

### ingress

Classic `Ingress` resource for external HTTP/HTTPS routing.

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `ingress.enabled` | bool | `false` | ❌ | Render the Ingress |
| `ingress.className` | string | `""` | ❌ | Ingress class (e.g. `nginx`) |
| `ingress.hosts[]` | object[] | `[]` | ✅ (if enabled) | Host routing rules |
| `ingress.hosts[].host` | string | — | ✅ | Hostname |
| `ingress.hosts[].port` | int | — | ✅ | Backend service port |
| `ingress.tls` | string | `""` | ❌ | TLS Secret name |

```yaml
ingress:
  enabled: true
  className: nginx
  hosts:
    - host: myapp.example.com
      port: 8080
    - host: api.example.com
      port: 9090
  tls: myapp-tls
```

---

### resources

CPU and memory requests and limits for the main container.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `resources.limits.cpu` | string | `"100m"` | CPU limit |
| `resources.limits.memory` | string | `"128Mi"` | Memory limit |
| `resources.requests.cpu` | string | `"100m"` | CPU request |
| `resources.requests.memory` | string | `"128Mi"` | Memory request |

```yaml
resources:
  limits:
    cpu: "500m"
    memory: "512Mi"
  requests:
    cpu: "100m"
    memory: "128Mi"
```

---

### autoscaling

Horizontal Pod Autoscaler (HPA) manages scaling within `minReplicas`/`maxReplicas`. With `autoscaling.omitReplicas: false` (the default), the chart also renders the workload replica count; the omission rules below let HPA own Deployment replicas.

| Parameter | Type | Default | Required | Description |
|-----------|------|---------|----------|-------------|
| `autoscaling.enabled` | bool | `false` | ❌ | Create an HPA resource |
| `autoscaling.omitReplicas` | bool | `false` | ❌ | Omit Deployment `spec.replicas` only when an HPA is enabled and targets Deployment |
| `autoscaling.targetKind` | string | `"Deployment"` | ❌ | HPA target kind; use `StatefulSet` for that workload |
| `autoscaling.minReplicas` | int | — | ✅ (when enabled) | Minimum replica count |
| `autoscaling.maxReplicas` | int | — | ✅ (when enabled) | Maximum replica count |
| `autoscaling.targetCPUUtilizationPercentage` | int | — | ❌ | Target CPU utilisation (%) |
| `autoscaling.targetMemoryUtilizationPercentage` | int | — | ❌ | Target memory utilisation (%) |
| `autoscaling.behavior` | object | — (omitted) | ❌ | Non-empty map passed to HPA `spec.behavior` |
| `autoscaling.metrics` | object[] | — (omitted) | ❌ | Full metric specs appended after CPU and memory entries |

```yaml
autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 10
  targetCPUUtilizationPercentage: 70
  targetMemoryUtilizationPercentage: 80
```

`autoscaling.omitReplicas` leaves StatefulSet replicas and HPA `minReplicas` unchanged.
For an existing release with an HPA, enabling it drops `replicas` once during the first Helm/Argo sync.
Kubernetes can reset replicas to `1` until the HPA scales up again; plan that sync using the [HPA migration note](upgrade-guide.md#hpa-replica-ownership).

#### behavior and metrics

`behavior` supports the Kubernetes `scaleUp` and `scaleDown` maps, including policies, stabilization windows and `selectPolicy`.
Empty or absent behavior adds no field or chart defaults. `metrics` entries remain in supplied order after any CPU and memory utilization entries.
Complete `autoscaling/v2` metric specs can use `Resource`, `ContainerResource`, `Pods`, `Object` or `External`.
The example keeps CPU utilization and adds a per-pod metric:

```yaml
autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 8
  targetCPUUtilizationPercentage: 70
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 0
      selectPolicy: Max
      policies: [{type: Percent, value: 100, periodSeconds: 60}]
    scaleDown:
      stabilizationWindowSeconds: 300
      selectPolicy: Min
      policies: [{type: Pods, value: 1, periodSeconds: 60}]
  metrics:
    - type: Pods
      pods:
        metric: {name: requests_per_second}
        target: {type: AverageValue, averageValue: "50"}
```

For additional metrics alone, omit both utilization target keys and supply `metrics`.
Absent or empty `metrics` adds no entries; without any metric source, the existing bare `metrics:` renders unchanged.
Disabled autoscaling emits no HPA, even when either new key is supplied. The chart does not validate raw behavior or metric maps.
`Pods` and `Object` need a custom metrics API, and `External` needs an external metrics API; configure the appropriate adapter separately.
See [Kubernetes HPA guidance](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/) and [library HPA options](../drunk-lib/README.md#optional-hpa-behavior-and-metrics).

---

### Node Scheduling

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `nodeSelector` | object | `{}` | Node label selector |
| `tolerations` | object[] | `[]` | Pod tolerations |
| `affinity` | object | `{}` | Pod/node affinity rules |
| `podAntiAffinityPreset` | string | `""` | `""`, `soft` or `hard`; unknown values fail rendering |
| `topologySpreadConstraints` | object[] | — (omitted) | Raw constraints; omitted `labelSelector` receives this chart's selector labels |

```yaml
nodeSelector:
  kubernetes.io/arch: "amd64"

tolerations:
  - key: "dedicated"
    operator: "Equal"
    value: "app"
    effect: "NoSchedule"

affinity:
  podAntiAffinity:
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 100
        podAffinityTerm:
          labelSelector:
            matchExpressions:
              - key: app
                operator: In
                values:
                  - my-app
          topologyKey: kubernetes.io/hostname
```

#### Spreading replicas

The new spreading keys apply to Deployment and StatefulSet pods only.
`soft` adds preferred anti-affinity with weight `100`; `hard` adds required anti-affinity.
Both use `kubernetes.io/hostname` and the current chart's selector labels.
Other affinity, such as `nodeAffinity`, is preserved. Explicit `affinity.podAntiAffinity` wins, including `{}`.
Hard anti-affinity can leave pods Pending when there are too few eligible nodes.

```yaml
podAntiAffinityPreset: soft
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: topology.kubernetes.io/zone
    whenUnsatisfiable: ScheduleAnyway
```

Each spread constraint gets `app.selectorLabels` only when `labelSelector` is absent; an explicit selector is unchanged.
With aliased sub-charts, injected selectors use each alias's own name and release instance.

---

### podDisruptionBudget

Creates a `policy/v1` budget for an enabled Deployment or StatefulSet, using the same selector labels as its pods.
No workload means no budget, even when enabled.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `podDisruptionBudget.enabled` | bool | `false` | Render the budget |
| `podDisruptionBudget.minAvailable` | int or percentage string | — | Minimum available pods; choose exactly one availability key |
| `podDisruptionBudget.maxUnavailable` | int or percentage string | — | Maximum unavailable pods; choose exactly one availability key |
| `podDisruptionBudget.unhealthyPodEvictionPolicy` | string | `AlwaysAllow` (when enabled) | `AlwaysAllow` or `IfHealthyBudget`; stable in Kubernetes 1.31+ |

```yaml
deployment:
  replicaCount: 3
podDisruptionBudget:
  enabled: true
  minAvailable: 1
  unhealthyPodEvictionPolicy: AlwaysAllow
```

Both availability keys, or neither, fail rendering.
With autoscaling disabled, an integer `minAvailable` greater than or equal to the effective replica count also fails: every node drain would be blocked.
This guard does not check strings or HPA-enabled workloads; review the actual budget against the minimum replica count.
The template always emits `unhealthyPodEvictionPolicy` when the PDB is enabled. Use Kubernetes **1.31+** for its stable API.
See the [Kubernetes PDB guidance](https://kubernetes.io/docs/tasks/run-application/configure-pdb/#unhealthy-pod-eviction-policy).
A PDB limits voluntary evictions; the Deployment strategy controls rolling-update availability.

---

### defaultNetworkPolicy

Since 2.2 the chart renders a default ingress NetworkPolicy. It admits only pods from the `nginx-gateway` namespace, on the app's declared container ports. Same-namespace callers and other gateways are dropped until you add them. This is the main upgrade break; see the [upgrade guide](upgrade-guide.md#22-gateway-only-ingress-and-restricted-pods).

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `defaultNetworkPolicy.enabled` | bool | `true` | Render the default policy |
| `defaultNetworkPolicy.gatewayNamespaces` | string[] | `[nginx-gateway]` | Namespace names matched by `kubernetes.io/metadata.name`; a list replaces the default |
| `defaultNetworkPolicy.allowSameNamespace` | bool | `false` | Also admit pods in the release namespace, on the same declared ports |
| `defaultNetworkPolicy.strict` | bool | `false` | Add Egress isolation, permitting UDP/TCP port 53 and the extra rules |
| `defaultNetworkPolicy.egress` | object[] | `[]` | Extra Kubernetes egress rules appended in strict mode; otherwise unused |

How the policy is built:

- It selects this release's app labels.
- It collects TCP container ports from enabled Deployment and StatefulSet workloads and removes duplicates. It never uses the Service's exposed port instead.
- No sources or no ports means all ingress is denied.
- Jobs and CronJobs have no declared listening ports or app selector labels by default.
- Missing or null settings use the defaults above.

**Custom policies suppress the default.** A non-empty `networkPolicy` or `networkPolicies` turns the default off, even when every entry in `networkPolicies` is disabled. An empty custom map or list keeps the default. Set `defaultNetworkPolicy.enabled: false` to remove it explicitly.

**Egress stays open unless strict mode is on.** Strict mode isolates egress and allows only port 53 (UDP and TCP, to any destination, for cluster DNS) plus the rules in `defaultNetworkPolicy.egress`. It does not inspect the DNS protocol. Add rules for databases, Azure identity endpoints and resource APIs before you enable it.

[NetworkPolicy enforcement](https://kubernetes.io/docs/concepts/services-networking/network-policies/) needs a supporting CNI. Other policies that select the same pods add their allowed traffic.

Admit a second gateway and same-namespace callers:

```yaml
defaultNetworkPolicy:
  gatewayNamespaces: [nginx-gateway, traefik-system]
  allowSameNamespace: true
```

Isolate egress, allowing DNS plus one database subnet:

```yaml
defaultNetworkPolicy:
  strict: true
  egress:
    - to:
        - ipBlock:
            cidr: 10.20.0.0/24
      ports:
        - protocol: TCP
          port: 5432
```

---

### networkPolicies

Controls pod-level network access. Any non-empty custom policy suppresses the [default policy](#defaultnetworkpolicy); a non-empty `networkPolicies` list takes precedence over `networkPolicy`. Requires a CNI plugin that supports NetworkPolicy (Calico, Cilium, Weave Net).

#### Multiple Policies — Recommended

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `networkPolicies[].name` | string | ✅ | Policy name (used in resource naming) |
| `networkPolicies[].enabled` | bool | `true` | Enable/disable this individual policy |
| `networkPolicies[].policyTypes` | string[] | ✅ | `["Ingress"]`, `["Egress"]`, or `["Ingress","Egress"]` |
| `networkPolicies[].podSelector` | object | App labels | Custom pod selector |
| `networkPolicies[].ingress` | object[] | `[]` | Ingress rules |
| `networkPolicies[].egress` | object[] | `[]` | Egress rules |
| `networkPolicies[].labels` | object | `{}` | Additional labels on the resource |
| `networkPolicies[].nameSuffix` | string | `-<name>` | Custom name suffix |

```yaml
networkPolicies:
  - name: allow-all-ingress-restrict-egress
    enabled: true
    policyTypes:
      - Ingress
      - Egress
    ingress:
      - {}   # Allow all ingress
    egress:
      - to:
          - ipBlock:
              cidr: 192.168.253.253/32
      # Always include DNS when restricting egress
      - to:
          - namespaceSelector:
              matchLabels:
                kubernetes.io/metadata.name: kube-system
        ports:
          - protocol: UDP
            port: 53
```

#### Legacy Single Policy (backward-compatible)

Prefer `networkPolicies[]` for new deployments.

```yaml
networkPolicy:
  policyTypes:
    - Ingress
    - Egress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app: allowed-app
  egress:
    - to:
        - namespaceSelector: {}
```

---

## Usage Examples

### Zero-downtime Deployment

This example matches the [library README](../drunk-lib/README.md#example--zero-downtime-deployment).
Use Kubernetes 1.31+ and an application exposing HTTP `/healthz` on `8080` plus HTTPS health endpoints on `8443`.
Adjust the endpoints and timings to the application. The settings support availability; chart rendering alone cannot prove zero downtime.

```yaml
global:
  image: example/app
  tag: "1.0.0"
podAntiAffinityPreset: soft
affinity:
  nodeAffinity:
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 50
        preference:
          matchExpressions:
            - key: pool
              operator: In
              values: [apps]
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: topology.kubernetes.io/zone
    whenUnsatisfiable: ScheduleAnyway
podDisruptionBudget:
  enabled: true
  minAvailable: 1
  unhealthyPodEvictionPolicy: AlwaysAllow
deployment:
  enabled: true
  replicaCount: 3
  ports: {http: 8080, https: 8443}
  liveness:
    httpGet: {path: /healthz, port: https, scheme: HTTPS}
    periodSeconds: 10
    failureThreshold: 3
  readiness:
    httpGet: {path: /healthz/ready, port: https, scheme: HTTPS}
    periodSeconds: 5
    failureThreshold: 3
  startup: "/healthz"
  terminationGracePeriodSeconds: 45
  preStopSleepSeconds: 10
  minReadySeconds: 10
  progressDeadlineSeconds: 600
  revisionHistoryLimit: 5
  strategy: {type: RollingUpdate, maxSurge: 0, maxUnavailable: 1}
autoscaling:
  enabled: true
  omitReplicas: true
  minReplicas: 3
  maxReplicas: 10
  targetCPUUtilizationPercentage: 80
```

Readiness must reflect the ability to serve traffic. Allow enough shutdown time for in-flight requests.
CPU-based HPA scaling also needs a metrics API and CPU requests; `drunk-app` defaults provide the requests.
Keep `autoscaling.omitReplicas: false` through the initial version upgrade, then enable it in a planned sync.

### Simple Web Application

```yaml
nameOverride: "my-web-app"

global:
  image: "nginx"
  tag: "1.25"

deployment:
  ports:
    http: 80
  liveness: "/"

ingress:
  enabled: true
  className: nginx
  hosts:
    - host: "www.example.com"
      port: 80

volumes:
  tmp:
    mountPath: "/tmp"
    emptyDir: true

resources:
  limits:
    cpu: "200m"
    memory: "256Mi"
  requests:
    cpu: "50m"
    memory: "64Mi"
```

### Microservice with Secrets and Autoscaling

```yaml
nameOverride: "payment-api"

global:
  image: "myregistry/payment-api"
  tag: "v2.1.0"
  imagePullSecret: "my-registry-secret"

imageCredentials:
  name: "my-registry-secret"
  registry: "myregistry.example.com"
  username: "ci-user"
  password: "ci-token"

env:
  NODE_ENV: "production"
  PORT: "8080"

secrets:
  STRIPE_SECRET_KEY: "sk_live_..."
  DATABASE_URL: "postgresql://..."

deployment:
  ports:
    http: 8080
  liveness: "/health"
  readiness: "/ready"
  strategy:
    type: "RollingUpdate"
    maxSurge: "1"
    maxUnavailable: "0"

autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 20
  targetMemoryUtilizationPercentage: 80

volumes:
  tmp:
    mountPath: "/tmp"
    emptyDir: true

resources:
  limits:
    cpu: "500m"
    memory: "512Mi"
  requests:
    cpu: "100m"
    memory: "128Mi"
```

### Cron-Only / Batch Application

```yaml
nameOverride: "data-processor"

global:
  image: "myregistry/processor"
  tag: "latest"

deployment:
  enabled: false

cronJobs:
  - name: "daily-etl"
    schedule: "0 1 * * *"
    command: ["/app/etl.sh"]
    restartPolicy: OnFailure
  - name: "weekly-report"
    schedule: "0 8 * * 1"
    args: ["--report", "--email=team@example.com"]
    restartPolicy: OnFailure

volumes:
  workspace:
    size: "20Gi"
    accessMode: "ReadWriteOnce"
    mountPath: "/workspace"
  tmp:
    mountPath: "/tmp"
    emptyDir: true
```

### StatefulSet with Persistent Storage

```yaml
nameOverride: "postgres"

global:
  image: "postgres"
  tag: "15"

deployment:
  enabled: false

statefulset:
  enabled: true
  replicaCount: 1
  ports:
    tcp: 5432

secrets:
  POSTGRES_PASSWORD: "mypassword"
  POSTGRES_DB: "appdb"

volumes:
  pgdata:
    size: "50Gi"
    storageClassName: "fast-ssd"
    accessMode: "ReadWriteOnce"
    mountPath: "/var/lib/postgresql/data"
    subPath: "pgdata"
  tmp:
    mountPath: "/tmp"
    emptyDir: true

networkPolicies:
  - name: allow-app-only
    enabled: true
    policyTypes:
      - Ingress
    ingress:
      - from:
          - podSelector:
              matchLabels:
                app.kubernetes.io/name: payment-api
        ports:
          - protocol: TCP
            port: 5432
```

---

## Upgrade Notes

Use the [upgrade guide](upgrade-guide.md) for verified breaking changes, value renames and rollout-safety adoption.

### 2.2

Ingress now admits only pods from `nginx-gateway`, and pods use restricted-profile security contexts. See the [2.2 migration notes](upgrade-guide.md#22-gateway-only-ingress-and-restricted-pods) and [how to restore 2.1 behaviour](upgrade-guide.md#restore-21-behaviour).

### 2.1

Each app gets a dedicated ServiceAccount by default. See the [2.1 migration notes](upgrade-guide.md#21-dedicated-serviceaccount).

### 2.0.4

See the [2.0.4 migration notes](upgrade-guide.md#204): `useVMManagedIdentity: false` now renders `"false"`; set `true` if VM identity is required.

---

## Troubleshooting

### Pod Not Starting

```bash
kubectl describe pod <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --previous
```

**Common causes:**

- Wrong image name or tag → check `global.image` and `global.tag`
- Image pull failure → verify `imageCredentials` and `global.imagePullSecret` match
- Read-only root filesystem error → add a `tmp` emptyDir volume
- Missing PVC → ensure `storageClassName` is valid and the StorageClass exists

### ConfigMap / Secret Not Injected

```bash
kubectl get configmap -l app.kubernetes.io/name=<app-name>
kubectl exec <pod-name> -- env | grep MY_VAR
```

### Ingress Not Routing

```bash
kubectl describe ingress -l app.kubernetes.io/name=<app-name>
kubectl get events --sort-by=.metadata.creationTimestamp
```

### NetworkPolicy Blocking Traffic

Since 2.2 the [default policy](#defaultnetworkpolicy) admits only pods from `nginx-gateway`. Add the caller's namespace to `defaultNetworkPolicy.gatewayNamespaces` or set `defaultNetworkPolicy.allowSameNamespace: true`.

```bash
# List active policies
kubectl get networkpolicy -n <namespace>
# Test DNS from pod (breaks first when egress is restricted)
kubectl exec <pod-name> -- nslookup kubernetes.default
```

### Debug Commands

```bash
# All resources for this app
kubectl get all -l app.kubernetes.io/name=<app-name>

# Live pod logs
kubectl logs -f deployment/<app-name>

# Preview rendered manifests without installing
helm template my-app drunk-charts/drunk-app -f my-values.yaml
```

---

## Contributing

Contributions are welcome! For questions or issues, open a [GitHub issue](https://github.com/baoduy/drunk.charts/issues).

If you need an unsupported resource type, prefer adding a named template to `drunk-lib` (so all consumers benefit) rather than inlining it in `drunk-app`.

## License

MIT License — [Steven Hoang](https://drunkcoding.net)
