{{/* Parent charts do not inherit library values. Explicit contexts replace the fallback. */}}
{{- define "drunk-lib.podSecurityContext" -}}
{{- if hasKey .Values "podSecurityContext" -}}
{{- toYaml (.Values.podSecurityContext | default dict) -}}
{{- else -}}
runAsNonRoot: true
runAsUser: 10000
runAsGroup: 10000
fsGroup: 10000
fsGroupChangePolicy: OnRootMismatch
seccompProfile:
  type: RuntimeDefault
{{- end -}}
{{- end -}}

{{- define "drunk-lib.securityContext" -}}
{{- if hasKey .Values "securityContext" -}}
{{- toYaml (.Values.securityContext | default dict) -}}
{{- else -}}
privileged: false
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
runAsNonRoot: true
capabilities:
  drop: [ALL]
{{- end -}}
{{- end -}}

{{/* Host namespaces are deliberately unavailable as values. Ports never emit hostPort. */}}
{{- define "drunk-lib.hostIsolation" -}}
hostNetwork: false
hostPID: false
hostIPC: false
{{- end -}}
