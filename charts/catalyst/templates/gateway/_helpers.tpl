{{/*
Common labels for gateway controlplane
*/}}
{{- define "gateway.controlplane.labels" -}}
{{- include "common.labels" . }}
app.kubernetes.io/component: gateway-controlplane
{{- end }}

{{/*
Common labels for gateway envoy
*/}}
{{- define "gateway.envoy.labels" -}}
{{- include "common.labels" . }}
app.kubernetes.io/component: gateway-envoy
{{- end }}

{{/*
Selector Labels
*/}}
{{- define "common.selectorLabels" -}}
app.kubernetes.io/name: {{ include "common.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "gateway.controlplane.selectorLabels" -}}
{{- include "common.selectorLabels" . }}
app.kubernetes.io/component: gateway-controlplane
{{- end }}

{{/*
Selector labels
*/}}
{{- define "gateway.envoy.selectorLabels" -}}
{{- include "common.selectorLabels" . }}
app.kubernetes.io/component: gateway-envoy
{{- end }}



{{/*
Create the name of the service account to use for the gateway controlplane.
*/}}
{{- define "gateway.controlplane.serviceAccountName" -}}
  {{- if .Values.gateway.controlplane.serviceAccount.name }}
    {{- .Values.gateway.controlplane.serviceAccount.name | trunc 63 | trimSuffix "-" }}
  {{- else }}
    {{- printf "%s-sa" (include "gateway.controlplane.fullname" .) | trunc 63 | trimSuffix "-" }}
  {{- end }}
{{- end }}

{{/*
Create the name of the service account to use for the gateway controlplane.
*/}}
{{- define "gateway.envoy.serviceAccountName" -}}
  {{- if .Values.gateway.envoy.serviceAccount.name }}
    {{- .Values.gateway.envoy.serviceAccount.name | trunc 63 | trimSuffix "-" }}
  {{- else }}
    {{- printf "%s-sa" (include "gateway.envoy.fullname" .) | trunc 63 | trimSuffix "-" }}
  {{- end }}
{{- end }}

{{/*
Get the name of the TLS secret to use
*/}}
{{- define "gateway.tlsSecretName" -}}
{{- if .Values.gateway.tls.existingSecret }}
  {{- .Values.gateway.tls.existingSecret }}
{{- else }}
  {{- .Values.gateway.tls.secretName | default (printf "%s-gateway-tls" .Release.Name) }}
{{- end }}
{{- end }}

{{/*
The key in the TLS secret that holds the CA the agent hands to sidecars.
selfSigned always has one: the chart's own CA, which cert-manager writes as
ca.crt.
*/}}
{{- define "gateway.tlsCAFile" -}}
{{- .Values.gateway.tls.certificates.caFile | default (ternary "ca.crt" "" (eq (include "gateway.tlsSource" .) "selfSigned")) }}
{{- end }}

{{/*
Where the gateway's certificate comes from (the schema limits it to secret,
selfSigned or issuer), checked against the values that only make sense for one
source.
*/}}
{{- define "gateway.tlsSource" -}}
{{- $tls := .Values.gateway.tls -}}
{{- $source := $tls.source | default "secret" -}}
{{- if ne $source "secret" -}}
  {{- if not $tls.enabled -}}
    {{- fail (printf "gateway.tls.source %s needs gateway.tls.enabled: true" $source) -}}
  {{- end -}}
  {{- if or $tls.existingSecret $tls.cert $tls.key -}}
    {{- fail (printf "gateway.tls.source %s has cert-manager write the secret; remove gateway.tls.existingSecret, cert and key, or use source: secret" $source) -}}
  {{- end -}}
  {{- if not $tls.dnsNames -}}
    {{- fail (printf "gateway.tls.source %s needs gateway.tls.dnsNames, such as [\"*.<region domain>\"]" $source) -}}
  {{- end -}}
{{- end -}}
{{- if and (eq $source "issuer") (not ($tls.issuerRef | default dict).name) -}}
  {{- fail "gateway.tls.source issuer needs gateway.tls.issuerRef.name: the cert-manager Issuer or ClusterIssuer to sign with" -}}
{{- end -}}
{{- $source -}}
{{- end }}

{{/*
gateway.clusterLocalCheck fails when gateway.clusterLocal.port is a port the
gateway's pod already listens on: Envoy would refuse the listener, and keep
serving its last config without saying so in anything but its own log.
Renders nothing.
*/}}
{{- define "gateway.clusterLocalCheck" -}}
{{- $gw := .Values.gateway -}}
{{- $port := int $gw.clusterLocal.port -}}
{{- $taken := dict
      "gateway.envoy.service.targetPort" $gw.envoy.service.targetPort
      "the HTTPS listener" 8443
      "gateway.envoy.admin.port" $gw.envoy.admin.port
      "gateway.envoy.health.port" $gw.envoy.health.port
      "gateway.controlplane.deployment.httpHealthCheck.containerPort" $gw.controlplane.deployment.httpHealthCheck.containerPort
      "gateway.controlplane.deployment.httpXDS.containerPort" $gw.controlplane.deployment.httpXDS.containerPort -}}
{{- range $name := keys $taken | sortAlpha -}}
  {{- if eq $port (int (get $taken $name)) -}}
    {{- fail (printf "gateway.clusterLocal.port %d is also %s; choose another port" $port $name) -}}
  {{- end -}}
{{- end -}}
{{- end }}

{{/*
Identity-injector env block, shared by the long-running sidecar and the
initContainer for both gateway and gateway-controlplane deployments.

Usage:
  {{- include "gateway.identityInjector.env" (dict "appID" "gateway" "context" .) | nindent 12 }}

The Sentry endpoint and namespace come from catalyst.sentryConfig, so they
follow global.namespaces.dapr. The binary's defaults are root-dapr-system's.
*/}}
{{- define "gateway.identityInjector.env" -}}
{{- $sentry := include "catalyst.sentryConfig" .context | fromYaml }}
- name: IDENTITY_SENTRY_ENDPOINT
  value: {{ $sentry.endpoint | quote }}
{{- /* The namespace the region's Sentry runs in: the injector pins Sentry's
       SPIFFE ID to it. */}}
- name: IDENTITY_CONTROLPLANE_NAMESPACE
  value: {{ $sentry.namespace | quote }}
- name: IDENTITY_TRUST_DOMAIN
  value: prj-root.trust.diagrid.io
- name: IDENTITY_APPID
  value: {{ .appID }}
- name: IDENTITY_ROOT_DIR
  value: /var/run/secrets/diagrid.io
- name: IDENTITY_CA_CERT
  value: /var/run/secrets/diagrid.io/trust/ca.crt
- name: IDENTITY_TLS_DIR
  value: /var/run/secrets/diagrid.io/tls
- name: NAMESPACE
  valueFrom:
    fieldRef:
      apiVersion: v1
      fieldPath: metadata.namespace
{{- end }}

{{/*
Identity-injector volumeMounts block, shared by the long-running sidecar
and the initContainer for both gateway and gateway-controlplane deployments.

Usage:
  {{- include "gateway.identityInjector.volumeMounts" . | nindent 12 }}
*/}}
{{- define "gateway.identityInjector.volumeMounts" -}}
- mountPath: /var/run/secrets/diagrid.io
  name: tls-certs
- mountPath: /var/run/secrets/diagrid.io/trust/ca.crt
  name: trust-bundle
  readOnly: true
  subPath: ca.crt
- mountPath: /var/run/secrets/dapr.io/sentrytoken
  name: dapr-identity-token
  readOnly: true
{{- end }}

{{/*
Replicas each gateway Deployment runs: the HPA minimum when autoscaled, the HA
minimum when HA is on, else the plain replicaCount. Drives the PDB and spread.
*/}}
{{- define "gateway.envoy.replicas" -}}
{{- if .Values.gateway.envoy.autoscaling.enabled }}{{ .Values.gateway.envoy.autoscaling.minReplicas }}{{ else if .Values.gateway.ha.enabled }}{{ .Values.gateway.ha.minReplicas }}{{ else }}{{ .Values.gateway.envoy.replicaCount }}{{ end }}
{{- end }}

{{/*
Envoy's overload-manager heap ceiling in bytes: overloadManager.heapPercent of
gateway.envoy.resources.limits.memory. Empty when there is no memory limit or
it is not a plain integer with an optional k/M/G/T or Ki/Mi/Gi/Ti suffix.
*/}}
{{- define "gateway.envoy.maxHeapSizeBytes" -}}
{{- $limit := "" }}
{{- with .Values.gateway.envoy.resources }}{{ with .limits }}{{ with .memory }}{{ $limit = toString . }}{{ end }}{{ end }}{{ end }}
{{- $m := regexFindAll "^([0-9]+)(k|M|G|T|Ki|Mi|Gi|Ti)?$" $limit 1 }}
{{- if $m }}
{{- $num := regexFind "^[0-9]+" $limit | int64 }}
{{- $suffix := trimPrefix (regexFind "^[0-9]+" $limit) $limit }}
{{- $mult := index (dict "" 1 "k" 1000 "M" 1000000 "G" 1000000000 "T" 1000000000000 "Ki" 1024 "Mi" 1048576 "Gi" 1073741824 "Ti" 1099511627776) $suffix | int64 }}
{{- div (mul $num $mult (.Values.gateway.envoy.overloadManager.heapPercent | int64)) 100 }}
{{- end }}
{{- end }}

{{- define "gateway.controlplane.replicas" -}}
{{- if .Values.gateway.ha.enabled }}{{ .Values.gateway.ha.minReplicas }}{{ else }}{{ .Values.gateway.controlplane.replicaCount }}{{ end }}
{{- end }}
