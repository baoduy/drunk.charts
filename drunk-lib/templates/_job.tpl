# Template: _job.tpl
# Author: Duy Bao (baoduy)
# Repository: https://github.com/baoduy/drunk.charts
# Description: Helm template library for drunk.charts
# Created: 2025-09-10

# Generate Job resources for one-time task execution
# Creates Job resources for each job defined in .Values.jobs array
# Each job requires a 'name' field and supports:
# - .image (defaults to .Values.global.image:tag)
# - .imagePullPolicy (defaults to .Values.global.imagePullPolicy or "Always")
# - .command and .args for container execution
# - .restartPolicy (defaults to "OnFailure")
# Jobs inherit environment variables, secrets, configmaps, and volumes from global values
{{- define "drunk-lib.jobs" -}}
{{- $root := . }}
{{- range .Values.jobs }}
{{- if ne (toString .enabled) "false" }}
---
apiVersion: batch/v1
kind: Job
metadata:
  # Job name includes random suffix to avoid conflicts on reruns
  name: {{ include "app.name" $root }}-{{ .name }}-{{ randAlphaNum 5 | lower }}
  labels:
    {{- include "app.labels" $root | nindent 4 }}
spec:
  # Job execution settings
  backoffLimit: 4
  # TTL set for 1 week after job completion (cleanup old jobs automatically)
  ttlSecondsAfterFinished: 604800
  template:
    {{- with (include "drunk-lib.jobPodMetadata" .) }}
    {{- . | nindent 4 }}
    {{- end }}
    spec:
      {{- include "drunk-lib.hostIsolation" $root | nindent 6 }}
      # Security: API token mounting requires explicit opt-in
      automountServiceAccountToken: {{ include "drunk-lib.automountServiceAccountToken" $root }}
      {{- with (include "drunk-lib.jobScheduling" (dict "root" $root "job" .)) }}
      {{- . | nindent 6 }}
      {{- end }}
      # Image pull secrets for private registries
      {{- if $.Values.global.imagePullSecret }}
      imagePullSecrets:
      - name: {{ $.Values.global.imagePullSecret }}
      {{- end }}
      # Service account configuration from .Values.serviceAccount
      {{- if and $.Values.serviceAccount $.Values.serviceAccount.enabled }}
      serviceAccountName: {{ include "app.serviceAccountName" $root }}
      {{- end }}
      # Pod security context from .Values.podSecurityContext
      securityContext:
      {{- include "drunk-lib.podSecurityContext" $root | nindent 10 }}
      # Job restart policy
      restartPolicy: {{ .restartPolicy | default "OnFailure" }}
      containers:
      - name: {{ .name }}
        # Container security context from .Values.securityContext
        securityContext:
        {{- include "drunk-lib.securityContext" $root | nindent 12 }}
        # Container image: job-specific or global image
        image: "{{ .image | default (printf "%s:%s" $.Values.global.image ($.Values.global.tag | default $.Chart.AppVersion)) }}"
        imagePullPolicy: "{{ .imagePullPolicy | default ($.Values.global.imagePullPolicy | default "Always") }}"
        # Job-specific command override
        {{- if .command }}
        command: {{- toYaml .command | nindent 10 }}
        {{- end }}
        # Job-specific arguments
        {{- if .args }}
        args: {{- toYaml .args | nindent 10 }}
        {{- end }}
        # Environment variables from .Values.env
        {{- if $.Values.env }}
        env:
        {{- range $k,$v := $.Values.env }}
        - name: {{ $k }}
          {{- include "drunk-lib.envValue" $v | nindent 10 }}
        {{- end }}
        {{- end }}
        # Environment from external sources
        envFrom:
        # ConfigMap created from .Values.configMap
        {{- if $.Values.configMap }}
        - configMapRef:
            name: {{ include "app.name" $root }}-config
        {{- end }}
        # External ConfigMaps from .Values.configFrom array
        {{- range $c := $.Values.configFrom }}
        - configMapRef:
            name: {{ $c }}
        {{- end }}
        # Secret created from .Values.secrets
        {{- if $.Values.secrets }}
        - secretRef:
            name: {{ include "app.name" $root }}-secret
        {{- end }}
        # External Secrets from .Values.secretFrom array
        {{- range $s := $.Values.secretFrom }}
        - secretRef:
            name: {{ $s }}
        {{- end }}
        # SecretProvider volume - Azure Key Vault, AWS Secrets Manager, etc.
        {{- with $.Values.secretProvider }}
        {{- if .enabled }}
        - secretRef:
            name: {{ include "app.secretProviderName" $root }}
        {{- end }}
        {{- end }}
        # Resource limits and requests from .Values.resources
        resources:
        {{- $resources := $.Values.resources }}
        {{- if hasKey . "resources" }}{{- $resources = .resources }}{{- end }}
        {{- toYaml $resources | nindent 14 }}
        
        # Volume mounts for persistent storage and secrets
        {{- if or $.Values.volumes (and $.Values.secretProvider $.Values.secretProvider.enabled) }}
        volumeMounts:
        # Persistent and emptyDir volumes from .Values.volumes
        {{- if $.Values.volumes }}
        {{- range $k,$v := $.Values.volumes }}
        - name: {{ $k }}
          readOnly: {{ $v.readOnly | default false }}
          mountPath: {{ $v.mountPath }}
          {{- if $v.subPath }}
          subPath: {{ $v.subPath }}
          {{- end }}
        {{- end }}
        {{- end }}
        # SecretProvider volume mount for external secret management
        {{- with $.Values.secretProvider }}
        {{- if .enabled }}
        - name: {{ include "app.secretProviderVolumeName" $root }}
          mountPath: "/mnt/secrets-store"
          readOnly: true
        {{- end }}
        {{- end }}
        {{- end }}

      # Volume definitions
      volumes:
      # Volumes from .Values.volumes - PVCs or emptyDir
      {{- if $.Values.volumes }}
      {{- range $k,$v := $.Values.volumes }}
      - name: {{ $k }}
        {{- include "drunk-lib.volumeSource" (dict "root" $root "name" $k "volume" $v) | nindent 8 }}
      {{- end }}
      {{- end }}
      # SecretProvider volume for external secret management systems
      {{- with $.Values.secretProvider }}
      {{- if .enabled }}
      - name: {{ include "app.secretProviderVolumeName" $root }}
        csi:
          driver: secrets-store.csi.k8s.io
          readOnly: true
          volumeAttributes:
            secretProviderClass: {{ include "app.secretProviderClassName" $root }}
      {{- end }}
      {{- end }}
{{- end }}
{{- end }}
{{- end }}
