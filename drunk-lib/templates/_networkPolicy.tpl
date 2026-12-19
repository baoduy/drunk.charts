# Template: _networkPolicy.tpl
# Author: Duy Bao (baoduy)
# Repository: https://github.com/baoduy/drunk.charts
# Description: Helm template library for NetworkPolicy resources
# Created: 2025-11-08

{{- define "drunk-lib.networkPolicies" -}}
{{- $root := . }}

{{- /* Custom policies take precedence because Kubernetes policies are additive. */ -}}
{{- if not (or .Values.networkPolicy .Values.networkPolicies) }}
{{- $policy := dict "enabled" true "gatewayNamespaces" (list "nginx-gateway") "allowSameNamespace" false "strict" false "egress" list }}
{{- range $key, $value := (.Values.defaultNetworkPolicy | default dict) }}
{{- if not (kindIs "invalid" $value) }}
{{- $_ := set $policy $key $value }}
{{- end }}
{{- end }}
{{- range $key := list "enabled" "allowSameNamespace" "strict" }}
{{- if not (kindIs "bool" (get $policy $key)) }}
{{- fail (printf "defaultNetworkPolicy.%s must be a boolean (true or false)" $key) }}
{{- end }}
{{- end }}
{{- if $policy.enabled }}
{{- if not (kindIs "slice" $policy.gatewayNamespaces) }}
{{- fail "defaultNetworkPolicy.gatewayNamespaces must be a list of namespace names" }}
{{- end }}
{{- $sources := list }}
{{- range $namespace := $policy.gatewayNamespaces }}
{{- if not (kindIs "string" $namespace) }}
{{- fail "defaultNetworkPolicy.gatewayNamespaces entries must be non-empty namespace names" }}
{{- end }}
{{- if eq (trim $namespace) "" }}
{{- fail "defaultNetworkPolicy.gatewayNamespaces entries must be non-empty namespace names" }}
{{- end }}
{{- $sources = append $sources (dict "namespaceSelector" (dict "matchLabels" (dict "kubernetes.io/metadata.name" $namespace))) }}
{{- end }}
{{- if $policy.allowSameNamespace }}
{{- $sources = append $sources (dict "podSelector" dict) }}
{{- end }}
{{- $ports := list }}
{{- range $workload := list (.Values.deployment | default dict) (.Values.statefulset | default dict) }}
{{- if $workload.enabled }}
{{- range $port := $workload.ports }}
{{- $ports = append $ports (dict "protocol" "TCP" "port" (int $port)) }}
{{- end }}
{{- end }}
{{- end }}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ include "app.fullname" . }}-default
  labels:
    {{- include "app.labels" . | nindent 4 }}
spec:
  podSelector:
    matchLabels:
      {{- include "app.selectorLabels" . | nindent 6 }}
  policyTypes:
    - Ingress
    {{- if $policy.strict }}
    - Egress
    {{- end }}
  {{- /* An empty from/ports list would allow everything. Emit no rules instead. */}}
  {{- if and $sources $ports }}
  ingress:
    - from:
        {{- toYaml ($sources | uniq) | nindent 8 }}
      ports:
        {{- toYaml ($ports | uniq) | nindent 8 }}
  {{- else }}
  ingress: []
  {{- end }}
  {{- if $policy.strict }}
  {{- if not (kindIs "slice" $policy.egress) }}
  {{- fail "defaultNetworkPolicy.egress must be a list of egress rules" }}
  {{- end }}
  egress:
    - ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    {{- with $policy.egress }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  {{- end }}
{{- end }}
{{- end }}

{{- /* Support legacy single networkPolicy configuration */ -}}
{{- if and .Values.networkPolicy (not .Values.networkPolicies) }}
---
# NetworkPolicy resource (legacy single policy configuration)
# Creates a NetworkPolicy when .Values.networkPolicy is defined
# Controls network access to pods using labels, namespaces, and CIDR blocks
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ include "app.fullname" . }}{{ .Values.networkPolicy.nameSuffix | default "" }}
  labels:
    {{- include "app.labels" . | nindent 4 }}
spec:
  podSelector:
    {{- if .Values.networkPolicy.podSelector }}
    matchLabels:
      {{- toYaml .Values.networkPolicy.podSelector | nindent 6 }}
    {{- else }}
    matchLabels:
      {{- include "app.selectorLabels" . | nindent 6 }}
    {{- end }}
  policyTypes:
    {{- toYaml .Values.networkPolicy.policyTypes | nindent 4 }}
  {{- if .Values.networkPolicy.ingress }}
  ingress:
    {{- toYaml .Values.networkPolicy.ingress | nindent 4 }}
  {{- end }}
  {{- if .Values.networkPolicy.egress }}
  egress:
    {{- toYaml .Values.networkPolicy.egress | nindent 4 }}
  {{- end }}
{{- end }}

{{- /* Support new multiple networkPolicies configuration */ -}}
{{- if .Values.networkPolicies }}
{{- range $policy := .Values.networkPolicies }}
{{- if or (not (hasKey $policy "enabled")) $policy.enabled }}
---
# NetworkPolicy resource (multi-policy configuration)
# Creates a NetworkPolicy for each entry in .Values.networkPolicies
# Each policy controls network access to pods using labels, namespaces, and CIDR blocks
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ include "app.fullname" $root }}{{ $policy.nameSuffix | default (printf "-%s" $policy.name) }}
  labels:
    {{- include "app.labels" $root | nindent 4 }}
    {{- with $policy.labels }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
spec:
  podSelector:
    {{- if $policy.podSelector }}
    matchLabels:
      {{- toYaml $policy.podSelector | nindent 6 }}
    {{- else }}
    matchLabels:
      {{- include "app.selectorLabels" $root | nindent 6 }}
    {{- end }}
  policyTypes:
    {{- toYaml $policy.policyTypes | nindent 4 }}
  {{- if $policy.ingress }}
  ingress:
    {{- toYaml $policy.ingress | nindent 4 }}
  {{- end }}
  {{- if $policy.egress }}
  egress:
    {{- toYaml $policy.egress | nindent 4 }}
  {{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
