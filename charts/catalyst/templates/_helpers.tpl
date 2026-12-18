{{/*
Common Helpers
*/}}

{{/*
Create a default name for the chart
Priority:
1. Resource-specific nameOverride
2. Global nameOverride
3. Default Name (e.g., "agent")
4. Chart name
*/}}
{{- define "common.name" -}}
{{- if and .nameOverride (ne .nameOverride "") }}
  {{- .nameOverride | trunc 63 | trimSuffix "-" }}
{{- else if and (hasKey . "global") (hasKey .global "nameOverride") (ne .global.nameOverride "") }}
  {{- .global.nameOverride | trunc 63 | trimSuffix "-" }}
{{- else if and .defaultName (ne .defaultName "") }}
  {{- .defaultName | trunc 63 | trimSuffix "-" }}
{{- else }}
  {{- .Chart.Name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}


{{/*
Create a default fully qualified app name
Priority:
1. Resource-specific fullnameOverride
2. Global fullnameOverride
3. Release name + resource name, with special handling if release name contains resource name
*/}}
{{- define "common.fullname" -}}
{{- if and .fullnameOverride (ne .fullnameOverride "") }}
  {{- .fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else if and (hasKey . "global") (hasKey .global "fullnameOverride") (ne .global.fullnameOverride "") }}
  {{- .global.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
  {{- $name := .name }}
  {{- if and (hasKey . "Release") (hasKey .Release "Name") }}
    {{- if contains $name .Release.Name }}
      {{- .Release.Name | trunc 63 | trimSuffix "-" }}
    {{- else }}
      {{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
    {{- end }}
  {{- else }}
    {{- $name }}
  {{- end }}
{{- end }}
{{- end }}


{{/*
Create chart name and version as used by the chart label
*/}}
{{- define "common.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common Labels
*/}}
{{- define "common.labels" -}}
helm.sh/chart: {{ include "common.chart" . }}
{{ include "common.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector Labels
*/}}
{{- define "common.selectorLabels" -}}
app.kubernetes.io/name: {{ include "common.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}


{{/*
Convert A suffixed (kMGTP or kiMiGiTiPi) memory values to bytes
*/}}
{{- define "catalyst.convertToBinaryPrefixFromK8S" -}}
{{-     $suffixLength := 0 }}
{{-     if kindIs "string" .memory }}
{{-         if regexMatch "^[0-9]+[kMGTP]$" .memory }}{{- $suffixLength = 1 }}{{- end }}
{{-         if regexMatch "^[0-9]+[KMGTP]i$" .memory }}{{- $suffixLength = 2 }}{{- end }}
{{-     end }}
{{-     if $suffixLength }}
{{-         $kilo := 1000 }}
{{-         $kibi := 1024 }}
{{-         $mega := 1000000 }}
{{-         $mebi := 1048576 }}
{{-         $giga := 1000000000 }}
{{-         $gibi := 1073741824 }}
{{-         $tebi := 1099511627776 }}
{{-         $pebi := 1125899906842624 }}
{{-         $suffixIdx := sub (len .memory ) $suffixLength | int }}
{{-         $suffixOriginal := substr $suffixIdx -1 .memory }}
{{-         $value := substr 0 $suffixIdx .memory | int64 }}
{{-         if lt $value 11 }}{{- /* special change to avoid bad calculations like setting to 0 */}}
{{-             if eq $suffixLength 1 }}
{{-                 $value = mul $value $kilo }}
{{-                 $suffixOriginal = index (dict "k" "" "M" "k" "G" "M" "T" "G" "P" "T") $suffixOriginal }}
{{-             else  }}
{{-                 $value = mul $value $kibi }}
{{-                 $suffixOriginal = index (dict "Ki" "" "Mi" "Ki" "Gi" "Mi" "Ti" "Gi" "Pi" "Ti") $suffixOriginal }}
{{-             end }}
{{-         end }}
{{-         $suffix := printf "%sB" $suffixOriginal }}
{{-         if eq $suffixOriginal "k" }}{{- $value = div (mul $value $kilo) $kibi }}{{- $suffix = "KiB" }}{{- end }}
{{-         if eq $suffixOriginal "M" }}{{- $value = div (mul $value $mega) $mebi }}{{- $suffix = "MiB" }}{{- end }}
{{-         if eq $suffixOriginal "G" }}{{- $value = div (mul $value $giga) $gibi }}{{- $suffix = "GiB" }}{{- end }}
{{-         if eq $suffixOriginal "T" }}{{- $value = div (mul $value $kilo $giga) $tebi  }}{{- $suffix = "TiB" }}{{- end }}
{{-         if eq $suffixOriginal "P" }}{{- $value = div (mul $value $mega $giga) $tebi }}{{- $suffix = "TiB" }}{{- end }}
{{-         if eq $suffixOriginal "Pi" }}{{- $value = div (mul $value $pebi) $tebi }}{{- $suffix = "TiB" }}{{- end }}
{{-         printf "%d%s" (div ($value | mul .percentage) 100) $suffix }}
{{-     else }}
{{-         if kindIs "string" .memory }}
{{-             div (atoi .memory | mul .percentage) 100 }}
{{-         else }}
{{-             div (.memory | int64 | mul .percentage) 100 }}
{{-         end }}
{{-     end }}
{{- end }}

{{/*
Calculate GoLang GOMEMLIMIT From .Values.Resources.Limit.Memory provided as argument
*/}}
{{- define "catalyst.GetGoLangGOMEMLIMITFromResourceLimits" -}}
{{-     if .golimit.override }}
{{-         .golimit.override }}
{{-     else }}
{{-         $golangMemPerc := default 90 .golimit.percent | int64 }}
{{-         with .limits }}
{{-             if .memory }}
{{-                 include "catalyst.convertToBinaryPrefixFromK8S" (dict "memory" .memory "percentage" $golangMemPerc)}}
{{-             end }}
{{-         end }}
{{-     end }}
{{- end }}


{{/*
Merge two maps, with the second map overriding the first
*/}}
{{- define "merge.maps" -}}
  {{- $base := .base | default dict }}
  {{- $overrides := .overrides | default dict }}
  {{- $merged := merge $base $overrides }}
  {{- $merged | toYaml | nindent 2 }}
{{- end }}

{{/*
Inject additional YAML into a resource
*/}}
{{- define "inject.patch" -}}
  {{- if .patch }}
    {{- if kindIs "string" .patch }}
      {{- tpl .patch . | nindent .indent }}
    {{- else if kindIs "slice" .patch }}
      {{- toYaml .patch | nindent .indent }}
    {{- else }}
      {{- fail (printf "inject.patch: unsupported type for patch: %s" (typeOf .patch)) }}
    {{- end }}
  {{- end }}
{{- end }}

{{/*
Generate the image reference for a component.
Usage: include "catalyst.image" (dict "image" .Values.component.image "consolidated" .Values.global.consolidated_image "global" .Values.global.image "context" .)
This helper:
1. Uses global.image.registry if set, otherwise uses the component's registry (or consolidated registry if using consolidated image)
2. Uses consolidated_image.repository if consolidated_image.enabled is true
3. Properly constructs the full image reference as registry/repository:tag
4. When a digest applies (see catalyst.imageDigest below, which resolves it and
   fails the render on a malformed one), renders registry/repository@<digest>
   instead, ignoring tag entirely.
   This is the only place in the chart that constructs an image reference — see
   catalyst.waitForDaprConfigInitContainer below.
*/}}
{{- define "catalyst.image" -}}
{{- $registry := .image.registry -}}
{{- $repository := .image.repository -}}
{{- $tag := include "catalyst.imageTag" (dict "image" .image) -}}
{{- if and .consolidated .consolidated.enabled -}}
  {{- $repository = .consolidated.repository -}}
  {{- $registry = .consolidated.registry -}}
{{- end -}}
{{- if .global.registry -}}
  {{- $registry = .global.registry -}}
{{- end -}}
{{- if kindIs "string" $repository -}}
  {{- $repository = tpl $repository .context -}}
{{- end -}}
{{- $digest := include "catalyst.imageDigest" (dict "digest" .image.digest "consolidated" .consolidated "name" $repository) -}}
{{- if $digest -}}
  {{- if $registry -}}
{{- printf "%s/%s@%s" $registry $repository $digest -}}
  {{- else -}}
{{- printf "%s@%s" $repository $digest -}}
  {{- end -}}
{{- else if $registry -}}
{{- printf "%s/%s:%s" $registry $repository $tag -}}
{{- else -}}
{{- printf "%s:%s" $repository $tag -}}
{{- end -}}
{{- end -}}

{{/*
Resolve and validate an image content digest. Returns the digest to pin with, or
"" to fall back to the tag.
Usage: include "catalyst.imageDigest" (dict "digest" .Values.component.image.digest "consolidated" .Values.global.consolidated_image "name" "cra-agent")
This is the single place the chart applies the consolidated-image digest
precedence and checks the digest's shape, so a pod-spec image ("catalyst.image",
above) and an image the agent ConfigMap carries as separate registry/name/tag
values (templates/agent/configmap.yaml) pin by exactly the same rules and fail
with exactly the same message. `name` only names the offending image in that
message.
*/}}
{{- define "catalyst.imageDigest" -}}
{{- $digest := .digest | default "" -}}
{{- if and .consolidated .consolidated.enabled .consolidated.digest -}}
  {{- $digest = .consolidated.digest -}}
{{- end -}}
{{- if $digest -}}
  {{- if not (regexMatch "^sha256:[0-9a-f]{64}$" $digest) -}}
    {{- fail (printf "%s: invalid image digest %q — must match sha256:<64 lowercase hex characters>" .name $digest) -}}
  {{- end -}}
{{- end -}}
{{- $digest -}}
{{- end -}}

{{/*
Resolve the image tag for a component. This is the single source of truth for
"which tag was this component deployed with", so a component can be told its own
version at runtime (e.g. via an env var) and have it match the image it actually
runs from — "catalyst.image" resolves its tag the same way. The consolidated-image
path does not change the tag (only the registry and repository differ), so the
component's own image tag is always correct.
Usage: include "catalyst.imageTag" (dict "image" .Values.component.image)
*/}}
{{- define "catalyst.imageTag" -}}
{{- .image.tag -}}
{{- end -}}

{{/*
Generate the image pull policy for a component.
Usage: include "catalyst.imagePullPolicy" (dict "image" .Values.component.image "consolidated" .Values.global.consolidated_image "global" .Values.global.image)
This helper:
1. Uses component's pullPolicy if set
2. Falls back to consolidated_image.pullPolicy if using consolidated image and it's set
3. Falls back to global.image.pullPolicy as final default
*/}}
{{- define "catalyst.imagePullPolicy" -}}
{{- if .image.pullPolicy -}}
  {{- .image.pullPolicy -}}
{{- else if and .consolidated .consolidated.enabled .consolidated.pullPolicy -}}
  {{- .consolidated.pullPolicy -}}
{{- else -}}
  {{- .global.pullPolicy -}}
{{- end -}}
{{- end -}}

{{/*
Replace registry in a full image reference.
Usage: include "catalyst.replaceRegistry" (dict "image" "old-registry.com/path/to/image:tag" "registry" "new-registry.com")
This helper extracts the repository:tag portion and prepends the new registry.
*/}}
{{- define "catalyst.replaceRegistry" -}}
{{- if .registry -}}
  {{- $parts := regexSplit "/" .image -1 -}}
  {{- $repoAndTag := slice $parts 1 | join "/" -}}
  {{- printf "%s/%s" .registry $repoAndTag -}}
{{- else -}}
  {{- .image -}}
{{- end -}}
{{- end -}}

{{/*
catalyst.daprIODisabled is "true" when the region runs without the dapr.io API
group (agent.config.internal_dapr.disable_dapr_io_api_group, CAP-3083), and
empty otherwise. The setting is fixed when the region is first installed: the
agent refuses to start if it changes.
Usage: {{- if include "catalyst.daprIODisabled" . }}
*/}}
{{- define "catalyst.daprIODisabled" -}}
{{- if eq (toString (dig "agent" "config" "internal_dapr" "disable_dapr_io_api_group" false .Values.AsMap)) "true" -}}true{{- end -}}
{{- end -}}

{{/*
Init container that blocks until the named Dapr Configuration CR exists in
the pod's namespace. Used by management/gateway/gateway-controlplane pods to
avoid crash-looping during the window between pod start and the cra-agent
creating their Configuration CR (the agent installs root-dapr-system and
joins the region before it can compute the trust domain and create the CRs).
In a region without dapr.io the agent creates them in dapr.diagrid.io, so it
waits there.

Usage:
  {{- include "catalyst.waitForDaprConfigInitContainer" (dict "configName" "management" "context" .) | nindent 6 }}
*/}}
{{- define "catalyst.waitForDaprConfigInitContainer" -}}
{{- $w := .context.Values.global.waitForDaprConfig -}}
{{- $group := ternary "dapr.diagrid.io" "dapr.io" (eq (include "catalyst.daprIODisabled" .context) "true") -}}
{{- $resource := printf "configurations.%s" $group -}}
{{- $kind := printf "Configuration.%s" $group -}}
{{- if $w.enabled -}}
- name: wait-for-dapr-config
  image: {{ include "catalyst.image" (dict "image" $w.image "consolidated" nil "global" .context.Values.global.image "context" .context) }}
  imagePullPolicy: {{ $w.image.pullPolicy }}
  command:
    - sh
    - -c
    - |
      set -eu
      cfg="{{ .configName }}"
      deadline=$(( $(date +%s) + ${TIMEOUT_SECONDS} ))
      echo "waiting for {{ $kind }}/${cfg} in namespace ${NAMESPACE} (timeout ${TIMEOUT_SECONDS}s)"
      while ! kubectl get {{ $resource }} "${cfg}" -n "${NAMESPACE}" -o name >/dev/null 2>&1; do
        if [ "$(date +%s)" -ge "${deadline}" ]; then
          echo "timed out waiting for {{ $kind }}/${cfg} in namespace ${NAMESPACE}"
          exit 1
        fi
        sleep "${POLL_INTERVAL_SECONDS}"
      done
      echo "{{ $kind }}/${cfg} present, continuing"
  env:
    - name: NAMESPACE
      valueFrom:
        fieldRef:
          fieldPath: metadata.namespace
    - name: TIMEOUT_SECONDS
      value: {{ $w.timeoutSeconds | quote }}
    - name: POLL_INTERVAL_SECONDS
      value: {{ $w.pollIntervalSeconds | quote }}
  resources:
    {{- toYaml $w.resources | nindent 4 }}
  securityContext:
    {{- toYaml $w.securityContext | nindent 4 }}
{{- end -}}
{{- end -}}

{{/*
catalyst.nodeSelectorAsList: converts a map[string]string (nodeSelector/matchLabels)
into a list of { key, value } pairs. This form is safe to write into the agent's
configmap because viper's default "." key delimiter would otherwise split well-
known label keys like "kubernetes.io/arch" into nested paths during Unmarshal.
Returns an empty list if the input is empty or missing.

Input dict: { m: <map to convert> }
*/}}
{{- define "catalyst.nodeSelectorAsList" -}}
{{- $out := list -}}
{{- range $k, $v := .m -}}
{{- $out = append $out (dict "key" $k "value" $v) -}}
{{- end -}}
{{- $out | toYaml -}}
{{- end }}

{{/*
catalyst.nodeSelector: render a merged nodeSelector map.

Applies in order (later wins on key collision):
  1. shared.scheduling.nodeSelector         (chart-wide default — typically .Values.shared.scheduling)
  2. component.nodeSelector      (per-component value)
  3. componentMerge.nodeSelector (per-component merge patch, if any)

Input dict: { shared, component, componentMerge }
Caller is responsible for indenting the output (use | nindent N).
*/}}
{{- define "catalyst.nodeSelector" -}}
{{- $out := dict -}}
{{- if and .shared .shared.nodeSelector }}{{- $out = mergeOverwrite $out .shared.nodeSelector }}{{- end -}}
{{- if and .component .component.nodeSelector }}{{- $out = mergeOverwrite $out .component.nodeSelector }}{{- end -}}
{{- if and .componentMerge .componentMerge.nodeSelector }}{{- $out = mergeOverwrite $out .componentMerge.nodeSelector }}{{- end -}}
{{- $out | toYaml -}}
{{- end }}

{{/*
catalyst.affinity: same merge semantics as catalyst.nodeSelector, for affinity.
Input dict: { shared, component, componentMerge }
*/}}
{{- define "catalyst.affinity" -}}
{{- $out := dict -}}
{{- if and .shared .shared.affinity }}{{- $out = mergeOverwrite $out .shared.affinity }}{{- end -}}
{{- if and .component .component.affinity }}{{- $out = mergeOverwrite $out .component.affinity }}{{- end -}}
{{- if and .componentMerge .componentMerge.affinity }}{{- $out = mergeOverwrite $out .componentMerge.affinity }}{{- end -}}
{{- $out | toYaml -}}
{{- end }}

{{/*
catalyst.tolerations: concatenated tolerations list.
Order: shared + component + componentMerge (duplicates are the user's
responsibility; Kubernetes accepts duplicate toleration entries).
Input dict: { shared, component, componentMerge }
*/}}
{{- define "catalyst.tolerations" -}}
{{- $out := list -}}
{{- if and .shared .shared.tolerations }}{{- $out = concat $out .shared.tolerations -}}{{- end -}}
{{- if and .component .component.tolerations }}{{- $out = concat $out .component.tolerations -}}{{- end -}}
{{- if and .componentMerge .componentMerge.tolerations }}{{- $out = concat $out .componentMerge.tolerations -}}{{- end -}}
{{- $out | toYaml -}}
{{- end }}

{{/*
catalyst.topologySpread: spread a multi-replica workload across nodes.
Input dict: { replicas, selectorLabels (yaml), availability (.Values.shared.availability) }
Renders nothing for a single replica or when disabled.
*/}}
{{- define "catalyst.topologySpread" -}}
{{- if and .availability.topologySpread.enabled (gt (int .replicas) 1) }}
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: {{ .availability.topologySpread.whenUnsatisfiable }}
    labelSelector:
      matchLabels:
        {{- .selectorLabels | nindent 8 }}
{{- end }}
{{- end }}

{{/*
catalyst.pdb: PodDisruptionBudget so a drain never takes a workload's last pod.
Input dict: { name, replicas, labels (yaml), selectorLabels (yaml), availability }
Renders nothing for a single replica or when disabled.
*/}}
{{- define "catalyst.pdb" -}}
{{- if and .availability.podDisruptionBudget.enabled (gt (int .replicas) 1) }}
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {{ .name }}
  labels:
    {{- .labels | nindent 4 }}
spec:
  minAvailable: {{ .availability.podDisruptionBudget.minAvailable }}
  selector:
    matchLabels:
      {{- .selectorLabels | nindent 6 }}
{{- end }}
{{- end }}

{{/*
Validate global values shared by agent and management.
Both services require sentry and correct secrets provider configuration.
*/}}
{{- define "catalyst.validateGlobalValues" -}}
    {{- if not .Values.global.sentry.trust_domain -}}
        {{- fail "global.sentry.trust_domain is required!" -}}
    {{- end -}}
    {{- include "catalyst.validateNamespaces" . -}}
    {{- if eq .Values.global.secrets.provider "redis" -}}
        {{- if not .Values.global.secrets.redis -}}
            {{- fail "global.secrets.redis must be configured when global.secrets.provider is redis!" -}}
        {{- end -}}
        {{- if not .Values.global.secrets.redis.host -}}
            {{- fail "global.secrets.redis.host is required when global.secrets.provider is redis!" -}}
        {{- end -}}
    {{- end -}}
    {{- if eq .Values.global.secrets.provider "aws.secretmanager" -}}
        {{- if not .Values.global.secrets.aws -}}
            {{- fail "global.secrets.aws must be configured when global.secrets.provider is aws.secretmanager!" -}}
        {{- end -}}
        {{- if not .Values.global.secrets.aws.region -}}
            {{- fail "global.secrets.aws.region is required when global.secrets.provider is aws.secretmanager!" -}}
        {{- end -}}
    {{- end -}}
    {{- include "catalyst.validateInfraValues" . -}}
{{- end -}}

{{/*
catalyst.secretsPostgresqlConfig — the secrets_postgresql block the agent,
Management and gateway ConfigMaps carry, or {} when they carry none.

With an existingSecret the provider's settings arrive as environment variables
from that Secret instead, so only use_global is rendered here. use_global is
rendered only when true, so a values file that does not set it renders exactly
as it did before the key existed. Which connection wins, an explicit one or
use_global, is decided by each process at startup
(secrets_postgresql_config.Config.ResolveConnection): the chart cannot see which
keys the existingSecret holds.
*/}}
{{- define "catalyst.secretsPostgresqlConfig" -}}
{{- $pg := .Values.global.secrets.postgresql -}}
{{- $out := dict -}}
{{- if eq .Values.global.secrets.provider "postgresql" -}}
  {{- if not $pg.existingSecret -}}
    {{- $out = omit $pg "use_global" -}}
  {{- end -}}
  {{- if $pg.use_global -}}
    {{- $_ := set $out "use_global" true -}}
  {{- end -}}
{{- end -}}
{{- $out | toYaml -}}
{{- end -}}

{{/*
catalyst.secretsPostgresqlRoleConnectionEnv — the environment variable that
hands Management and the gateway the connection to the secrets database when
the PostgreSQL secrets provider reuses the region's PostgreSQL (use_global), or
nothing when it does not. The agent creates that database and a role limited to
it, then writes the role's connection to the catalyst-secrets-postgresql Secret
(secrets_postgresql_config.GlobalConnectionSecretName), so neither process holds
the region's master credentials for it.

An inline connection_string wins over use_global, so then there is nothing to
read. With an existingSecret the chart cannot see whether it holds a
connection_string, so the reference is optional: the agent writes the Secret
only when use_global applies, and the process decides at startup
(secrets_postgresql_config.Config.ResolveConnection). Otherwise it is required,
so the pod waits for the agent to write the Secret instead of starting without.
*/}}
{{- define "catalyst.secretsPostgresqlRoleConnectionEnv" -}}
{{- $pg := .Values.global.secrets.postgresql -}}
{{- if and (eq .Values.global.secrets.provider "postgresql") $pg.use_global (or $pg.existingSecret (not $pg.connection_string)) -}}
- name: SECRETS_POSTGRESQL_ROLE_CONNECTION_STRING
  valueFrom:
    secretKeyRef:
      name: catalyst-secrets-postgresql
      key: connection_string
      optional: {{ not (empty $pg.existingSecret) }}
{{- end -}}
{{- end -}}

{{/*
catalyst.resolvedInfra — single source of truth translating the user-facing
global.postgresql / global.kafka / scheduler value surface into the canonical
agent config vocabulary (project.default_managed_*_type, external/selfhosted
sub-configs, internal_dapr.scheduler.backend_type + backend sub-configs).

Both the agent and management ConfigMaps consume this so they can never drift:
Helm renders each template independently, so a `set` mutation in one is invisible
to the other — the shared, side-effect-free helper is the only safe way to share
derived state.

Precedence (see charts/charts/catalyst/README.md and the branch handoff):
  Rule A — legacy passthrough wins. If the user explicitly set an underlying
  canonical field (a non-empty default_managed_*_type, external_*.enabled, or a
  *legacy* scheduler backend_type of managed-postgresql/external-postgresql), it
  is honored verbatim and the global.* derivation is skipped.
  Rule B — otherwise derive from the friendlier global.* surface. This depends on
  the shipped legacy defaults being blanked in values.yaml so "non-empty" reliably
  means "user set it".

Output (rendered as YAML; callers do `include ... | fromYaml`):
  stateStore: { type, selfhosted{}, external{} }
  scheduler:  { backend_type, managed_postgresql{}, external_postgresql{} }
  pubsub:     { type, selfhosted{}, external{} }
Empty sub-config dicts are falsy in Helm, so callers gate on them with `if`.
*/}}
{{- define "catalyst.resolvedInfra" -}}
{{- /* Read via nested-value accessors (not dig on .Values): the root .Values is
       chartutil.Values, which dig cannot type-assert; nested values are plain maps. */ -}}
{{- $global := .Values.global | default dict -}}
{{- $agent := .Values.agent | default dict -}}
{{- $ac := $agent.config | default dict -}}
{{- $project := $ac.project | default dict -}}
{{- $sched := dig "internal_dapr" "scheduler" dict $ac -}}
{{- $gpg := dig "postgresql" dict $global -}}
{{- $gkafka := dig "kafka" dict $global -}}
{{- /* ---------- State store ---------- */ -}}
{{- $ssType := "" -}}
{{- $ssSelfhosted := dict -}}
{{- $ssExternal := dict -}}
{{- $ssShards := dict -}}
{{- $gShards := dig "shards" "workflows" dict $gpg -}}
{{- $ssViews := dict -}}
{{- $gViews := dig "shards" "workflow_views" dict $gpg -}}
{{- $legacySSType := $project.default_managed_state_store_type | default "" -}}
{{- $legacyExtPg := dig "external_postgresql" dict $project -}}
{{- if or (ne $legacySSType "") (dig "enabled" false $legacyExtPg) -}}
  {{- $ssType = $legacySSType -}}
  {{- $ssSelfhosted = dig "selfhosted_postgresql" dict $project -}}
  {{- $ssExternal = $legacyExtPg -}}
{{- else if dig "disabled" false $gpg -}}
  {{- $ssType = "postgresql-shared-disabled" -}}
{{- else if dig "create" true $gpg -}}
  {{- $ssType = "postgresql-shared-selfhosted" -}}
  {{- $ssSelfhosted = dig "selfhosted" dict $gpg -}}
  {{- if gt (int (dig "count" 0 $gShards)) 1 -}}
    {{- $ssShards = dict "count" (int (dig "count" 0 $gShards)) -}}
  {{- end -}}
  {{- if gt (int (dig "count" 0 $gViews)) 0 -}}
    {{- $ssViews = dict "count" (int (dig "count" 0 $gViews)) -}}
  {{- end -}}
{{- else -}}
  {{- $ssType = "postgresql-shared-external" -}}
  {{- $ssExternal = deepCopy (dig "external" dict $gpg) -}}
  {{- $_ := set $ssExternal "enabled" true -}}
  {{- if dig "external" list $gShards -}}
    {{- $ssShards = dict "external" (dig "external" list $gShards) -}}
  {{- end -}}
  {{- if dig "external" list $gViews -}}
    {{- $ssViews = dict "external" (dig "external" list $gViews) -}}
  {{- end -}}
{{- end -}}
{{- /* ---------- Scheduler ---------- */ -}}
{{- $schedBackend := $sched.backend_type | default "" -}}
{{- $outBackend := "" -}}
{{- $outManaged := dict -}}
{{- $outExternal := dict -}}
{{- if eq $schedBackend "postgresql" -}}
  {{- $pgsched := dig "postgresql" dict $sched -}}
  {{- if dig "use_global" true $pgsched -}}
    {{- $outBackend = "managed-postgresql" -}}
    {{- $outManaged = dict "max_conns_per_instance" (dig "max_conns_per_instance" 5 $pgsched) -}}
  {{- else -}}
    {{- $outBackend = "external-postgresql" -}}
    {{- $outExternal = dict "max_conns_per_instance" (dig "max_conns_per_instance" 5 $pgsched) "connections" (dig "connections" list $pgsched) -}}
  {{- end -}}
{{- else -}}
  {{- /* etcd, legacy managed-/external-postgresql, or empty (disabled): passthrough */ -}}
  {{- $outBackend = $schedBackend -}}
  {{- $outManaged = dig "managed_postgresql" dict $sched -}}
  {{- $outExternal = dig "external_postgresql" dict $sched -}}
{{- end -}}
{{- /* ---------- Pubsub / Kafka ---------- */ -}}
{{- $psType := "" -}}
{{- $psSelfhosted := dict -}}
{{- $psExternal := dict -}}
{{- $legacyPsType := $project.default_managed_pubsub_type | default "" -}}
{{- $legacyExtKafka := dig "external_kafka" dict $project -}}
{{- if or (ne $legacyPsType "") (dig "enabled" false $legacyExtKafka) -}}
  {{- $psType = $legacyPsType -}}
  {{- $psSelfhosted = dig "selfhosted_kafka" dict $project -}}
  {{- $psExternal = $legacyExtKafka -}}
{{- else if dig "disabled" true $gkafka -}}
  {{- $psType = "kafka-shared-disabled" -}}
{{- else if dig "create" false $gkafka -}}
  {{- $psType = "kafka-shared-selfhosted" -}}
  {{- $psSelfhosted = dig "selfhosted" dict $gkafka -}}
{{- else -}}
  {{- $psType = "kafka-shared-external" -}}
  {{- $psExternal = deepCopy (dig "external" dict $gkafka) -}}
  {{- $_ := set $psExternal "enabled" true -}}
{{- end -}}
{{- /* ---------- Redis (managed shared backing service) ---------- */ -}}
{{- /* Defaults to disabled (opt-in),
       so existing overlays without global.redis resolve to redis-shared-disabled
       and the agent ConfigMap emits nothing (see agent/configmap.yaml). */ -}}
{{- $gredis := dig "redis" dict $global -}}
{{- $rType := "redis-shared-disabled" -}}
{{- $rSelfhosted := dict -}}
{{- $rExternal := dict -}}
{{- if dig "disabled" true $gredis -}}
  {{- $rType = "redis-shared-disabled" -}}
{{- else if dig "create" false $gredis -}}
  {{- $rType = "redis-shared-selfhosted" -}}
  {{- $rSelfhosted = dig "selfhosted" dict $gredis -}}
{{- else -}}
  {{- $rType = "redis-shared-external" -}}
  {{- $rExternal = deepCopy (dig "external" dict $gredis) -}}
  {{- $_ := set $rExternal "enabled" true -}}
{{- end -}}
{{- $out := dict
    "stateStore" (dict "type" $ssType "selfhosted" $ssSelfhosted "external" $ssExternal "workflowStateShards" $ssShards "workflowViews" $ssViews)
    "scheduler" (dict "backend_type" $outBackend "managed_postgresql" $outManaged "external_postgresql" $outExternal)
    "pubsub" (dict "type" $psType "selfhosted" $psSelfhosted "external" $psExternal)
    "redis" (dict "type" $rType "selfhosted" $rSelfhosted "external" $rExternal)
-}}
{{- $out | toYaml -}}
{{- end -}}

{{/*
catalyst.validateInfraValues — fail rendering with a clear message for illegal
Postgres/Kafka/scheduler combinations, mirroring the agent's own runtime
validation (services/catalyst/agent/pkg/config/config.go and project/config.go)
so operators get the error at `helm template` time rather than a CrashLoop later.
*/}}
{{- define "catalyst.validateInfraValues" -}}
{{- $r := include "catalyst.resolvedInfra" . | fromYaml -}}
{{- /* A managed-postgresql scheduler reuses the managed state store; it cannot
       run when the state store is disabled (mirrors config.go). */ -}}
{{- if and (eq $r.scheduler.backend_type "managed-postgresql") (eq $r.stateStore.type "postgresql-shared-disabled") -}}
  {{- fail "A Postgres scheduler that reuses the managed state store (scheduler.backend_type: postgresql, postgresql.use_global: true) is incompatible with global.postgresql.disabled: true. Either enable Postgres (global.postgresql.disabled: false), use a dedicated external scheduler DB (postgresql.use_global: false), or switch to scheduler.backend_type: etcd." -}}
{{- end -}}
{{- /* Workflow state shards extend the managed state store of the same kind
       (mirrors project/workflowshards.go). */ -}}
{{- $gShards := dig "postgresql" "shards" "workflows" dict (.Values.global | default dict) -}}
{{- if and (gt (int (dig "count" 0 $gShards)) 1) (ne $r.stateStore.type "postgresql-shared-selfhosted") -}}
  {{- fail "global.postgresql.shards.workflows.count creates self-hosted PostgreSQL shards, which needs the self-hosted state store (global.postgresql.create: true). With an external state store, list the shard servers in global.postgresql.shards.workflows.external." -}}
{{- end -}}
{{- if and (dig "external" list $gShards) (ne $r.stateStore.type "postgresql-shared-external") -}}
  {{- fail "global.postgresql.shards.workflows.external lists external PostgreSQL shards, which needs the external state store (global.postgresql.create: false). With the self-hosted state store, set global.postgresql.shards.workflows.count." -}}
{{- end -}}
{{- /* So do the workflow views servers (mirrors WorkflowViewsServers.Validate). */ -}}
{{- $gViews := dig "postgresql" "shards" "workflow_views" dict (.Values.global | default dict) -}}
{{- if and (gt (int (dig "count" 0 $gViews)) 0) (ne $r.stateStore.type "postgresql-shared-selfhosted") -}}
  {{- fail "global.postgresql.shards.workflow_views.count creates self-hosted PostgreSQL servers for the workflow views, which needs the self-hosted state store (global.postgresql.create: true). With an external state store, list the servers in global.postgresql.shards.workflow_views.external." -}}
{{- end -}}
{{- if and (dig "external" list $gViews) (ne $r.stateStore.type "postgresql-shared-external") -}}
  {{- fail "global.postgresql.shards.workflow_views.external lists external PostgreSQL servers for the workflow views, which needs the external state store (global.postgresql.create: false). With the self-hosted state store, set global.postgresql.shards.workflow_views.count." -}}
{{- end -}}
{{- if and (eq .Values.global.secrets.provider "postgresql") (dig "postgresql" "use_global" false .Values.global.secrets) (eq $r.stateStore.type "postgresql-shared-disabled") -}}
  {{- fail "global.secrets.postgresql.use_global: true keeps secrets in the region's PostgreSQL, which global.postgresql.disabled: true turns off. Either enable it (global.postgresql.disabled: false), or set use_global: false and give the provider its own database (global.secrets.postgresql.connection_string or existingSecret)." -}}
{{- end -}}
{{- /* External state store must be enabled (mirrors config.go:279). The deeper
       connection validation (host/secret/aws_auth) stays with the agent, as it
       does today. When derived from global.postgresql.create: false the resolver
       always sets enabled: true; this only trips a legacy passthrough that set
       default_managed_state_store_type: postgresql-shared-external without
       external_postgresql.enabled. */ -}}
{{- if eq $r.stateStore.type "postgresql-shared-external" -}}
  {{- if not (dig "enabled" false $r.stateStore.external) -}}
    {{- fail "An external Postgres state store (global.postgresql.create: false, or default_managed_state_store_type: postgresql-shared-external) requires external_postgresql.enabled: true with a connection. Set global.postgresql.external.existing_secret_name (preferred) or the inline connection_string_* fields." -}}
  {{- end -}}
{{- end -}}
{{- /* A dedicated external scheduler DB needs at least one connection. */ -}}
{{- if eq $r.scheduler.backend_type "external-postgresql" -}}
  {{- if not (dig "connections" list $r.scheduler.external_postgresql) -}}
    {{- fail "scheduler.backend_type: postgresql with postgresql.use_global: false needs at least one entry in scheduler.postgresql.connections." -}}
  {{- end -}}
{{- end -}}
{{- /* External Kafka must be enabled (mirrors config.go:275). Broker-level
       validation stays with the agent. */ -}}
{{- if eq $r.pubsub.type "kafka-shared-external" -}}
  {{- if not (dig "enabled" false $r.pubsub.external) -}}
    {{- fail "An external Kafka (global.kafka.create: false, or default_managed_pubsub_type: kafka-shared-external) requires external_kafka.enabled: true with brokers configured under global.kafka.external." -}}
  {{- end -}}
{{- end -}}
{{- /* External Redis must have a connection host. Deeper validation stays with
       the agent. Only trips when global.redis.create: false, disabled: false. */ -}}
{{- if eq $r.redis.type "redis-shared-external" -}}
  {{- if not (dig "host" "" $r.redis.external) -}}
    {{- fail "An external Redis (global.redis.create: false, disabled: false) requires a connection host. Set global.redis.external.host (and port), or global.redis.external.existing_secret_name." -}}
  {{- end -}}
{{- end -}}
{{- end -}}

{{/*
Trusted CA. Extra certificates every dataplane workload adds to its system TLS
trust. See global.trustedCA in values.yaml.
*/}}

{{/* The ConfigMap holding the bundle, or "" when none is configured. */}}
{{- define "catalyst.trustedCA.configMapName" -}}
{{- $ca := (.Values.global).trustedCA | default dict -}}
{{- $existing := (($ca.existingConfigMap).name) | default "" -}}
{{- $certs := $ca.certs | default "" -}}
{{- if and $certs $existing -}}
  {{- fail "global.trustedCA: set either certs (inline PEM, chart renders the ConfigMap) or existingConfigMap.name (you own the ConfigMap), not both." -}}
{{- end -}}
{{- if $existing -}}
  {{- $existing -}}
{{- else if $certs -}}
  {{- printf "%s-trusted-ca" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/* ConfigMap data key holding the PEM. ca.crt is also the agent's default. */}}
{{- define "catalyst.trustedCA.key" -}}
{{- $ca := (.Values.global).trustedCA | default dict -}}
{{- (($ca.existingConfigMap).key) | default "ca.crt" -}}
{{- end -}}

{{- define "catalyst.trustedCA.mountPath" -}}
/var/run/diagrid.io/trusted-ca
{{- end -}}

{{/*
The SSL_CERT_DIR entry. The image default stays first so the public roots still
load and these CAs are additional.

Usage: {{- with include "catalyst.trustedCA.env" . }}{{- . | nindent 10 }}{{- end }}
Use `with`: a bare include renders the indent even when empty.
*/}}
{{- define "catalyst.trustedCA.env" -}}
{{- if include "catalyst.trustedCA.configMapName" . -}}
- name: SSL_CERT_DIR
  value: "/etc/ssl/certs:{{ include "catalyst.trustedCA.mountPath" . }}"
{{- end -}}
{{- end -}}

{{/* Usage: {{- with include "catalyst.trustedCA.volumeMount" . }}{{- . | nindent 10 }}{{- end }} */}}
{{- define "catalyst.trustedCA.volumeMount" -}}
{{- if include "catalyst.trustedCA.configMapName" . -}}
- name: trusted-ca
  mountPath: {{ include "catalyst.trustedCA.mountPath" . }}
  readOnly: true
{{- end -}}
{{- end -}}

{{/*
Usage: {{- with include "catalyst.trustedCA.volume" . }}{{- . | nindent 6 }}{{- end }}

Projects only the selected key: SSL_CERT_DIR reads every file in the mount, so
mounting the whole ConfigMap would trust unrelated keys.
*/}}
{{- define "catalyst.trustedCA.volume" -}}
{{- $cm := include "catalyst.trustedCA.configMapName" . -}}
{{- if $cm -}}
- name: trusted-ca
  configMap:
    name: {{ $cm }}
    items:
      - key: {{ include "catalyst.trustedCA.key" . }}
        path: {{ include "catalyst.trustedCA.key" . }}
{{- end -}}
{{- end -}}

{{/*
sha256 of the inline bundle, or "". A rotated CA needs a pod restart, and this
rolls them. Only the inline source can be checksummed.
*/}}
{{- define "catalyst.trustedCA.checksum" -}}
{{- with ((.Values.global).trustedCA | default dict).certs -}}
{{- . | sha256sum -}}
{{- end -}}
{{- end -}}

{{/*
The checksum as an annotation line. A pod template that builds its annotations
as a dict should use catalyst.trustedCA.checksum instead.

Usage: {{- with include "catalyst.trustedCA.podAnnotation" . }}{{- . | nindent 8 }}{{- end }}
*/}}
{{- define "catalyst.trustedCA.podAnnotation" -}}
{{- with include "catalyst.trustedCA.checksum" . -}}
checksum/trusted-ca: {{ . }}
{{- end -}}
{{- end -}}

{{/*
The deployment-wide skip-verify switch as "true"/"false". It only ever loosens;
templates resolve one endpoint as `or $insecureSkipVerify <per-endpoint flag>`.

Usage: {{- $insecureSkipVerify := eq (include "catalyst.tls.insecureSkipVerify" .) "true" }}
*/}}
{{- define "catalyst.tls.insecureSkipVerify" -}}
{{- ((.Values.global).tls).insecureSkipVerify | default false -}}
{{- end -}}

{{/*
global.sentry with trust_anchors_endpoint_insecure resolved against the
deployment-wide switch, once here rather than in each of the three consumers.

Usage: {{- $_ := set $configMap "sentry" (include "catalyst.sentryConfig" . | fromYaml) }}
*/}}
{{- define "catalyst.sentryConfig" -}}
{{- $sentry := deepCopy (.Values.global.sentry | default dict) -}}
{{- $_ := set $sentry "namespace" (include "catalyst.daprNamespace" .) -}}
{{- /* The endpoint's default is the default Dapr namespace's Sentry, so it
       follows global.namespaces.dapr unless someone set another. */ -}}
{{- if or (not $sentry.endpoint) (eq $sentry.endpoint "dapr-sentry.root-dapr-system.svc.cluster.local:443") -}}
{{- $_ := set $sentry "endpoint" (printf "dapr-sentry.%s.svc.cluster.local:443" $sentry.namespace) -}}
{{- end -}}
{{- $insecureSkipVerify := eq (include "catalyst.tls.insecureSkipVerify" .) "true" -}}
{{- $_ := set $sentry "trust_anchors_endpoint_insecure" (or $insecureSkipVerify ($sentry.trust_anchors_endpoint_insecure | default false)) -}}
{{- toYaml $sentry -}}
{{- end -}}

{{/*
catalyst.namespacesValue is global.namespaces.<name>, or its default: the
namespace the agent installs one of the things that run beside this release
into, or, for projectPrefix, the prefix of every project namespace.
Usage: include "catalyst.namespacesValue" (list . "postgresql")
*/}}
{{- define "catalyst.namespacesValue" -}}
{{- $root := index . 0 -}}
{{- $name := index . 1 -}}
{{- $defaults := dict "dapr" "root-dapr-system" "postgresql" "shared-postgresql" "kafka" "shared-kafka" "redis" "shared-ratelimit-redis" "projectPrefix" "prj-" -}}
{{- $set := (($root.Values.global | default dict).namespaces | default dict) -}}
{{- index $set $name | default (index $defaults $name) -}}
{{- end -}}

{{/*
catalyst.daprNamespace is the namespace the agent installs the region's own
Dapr control plane, and so its Sentry, into: global.namespaces.dapr. The agent,
the gateway, management and the sidecars read it as sentry.namespace, which
catalyst.sentryConfig sets from here. The deprecated global.sentry.namespace and
cleanup.namespaces.dapr may only repeat it, so nothing can name a namespace the
agent did not use.
*/}}
{{- define "catalyst.daprNamespace" -}}
{{- $ns := include "catalyst.namespacesValue" (list . "dapr") -}}
{{- $legacy := dict
      "global.sentry.namespace" ((.Values.global.sentry | default dict).namespace)
      "cleanup.namespaces.dapr" (((.Values.cleanup | default dict).namespaces | default dict).dapr) -}}
{{- range $key, $value := $legacy -}}
{{- /* root-dapr-system was these keys' default, so it means "not chosen". */ -}}
{{- if and $value (ne $value "root-dapr-system") (ne $value $ns) -}}
{{- fail (printf "%s (%q) is deprecated and must be empty or equal global.namespaces.dapr (%q), the namespace the agent installs Dapr into" $key $value $ns) -}}
{{- end -}}
{{- end -}}
{{- $ns -}}
{{- end -}}

{{/*
catalyst.validateNamespaces refuses namespace choices the region cannot run
with. "prj-" and global.namespaces.projectPrefix are reserved for project
namespaces: a reader that knows the prefix takes any namespace under it for a
project's, the control plane never accepts a region service's identity from
one, and uninstalling deletes them. A reader that cannot know the prefix treats
any namespace outside "prj-" as a system namespace in a private region.
The self-hosted control plane's namespace, kube-system and default hold
workloads the data plane's network policies and uninstall must not touch.
Any of the namespaces may be the release namespace, but then the Helm releases
the agent installs there share it with this one, so this release may not take
one of their names.
*/}}
{{- define "catalyst.validateNamespaces" -}}
{{- $namespaces := dict "the release namespace" .Release.Namespace -}}
{{- $releases := dict
      "dapr" (list "dapr" "dapr-ext" "jwt-key-rotation")
      "postgresql" (list "shared-postgresql")
      "kafka" (list "shared-kafka" "diagrid-kafka")
      "redis" (list "shared-ratelimit-redis" "shared-ratelimit-rls") -}}
{{- range $name, $names := $releases -}}
{{- $ns := include "catalyst.namespacesValue" (list $ $name) -}}
{{- $_ := set $namespaces (printf "global.namespaces.%s" $name) $ns -}}
{{- if and (eq $ns $.Release.Namespace) (has $.Release.Name $names) -}}
{{- fail (printf "the release name %q is taken by a release the agent installs into %s, which is the release namespace %q; choose another release name" $.Release.Name (printf "global.namespaces.%s" $name) $.Release.Namespace) -}}
{{- end -}}
{{- end -}}
{{- $prefix := include "catalyst.namespacesValue" (list . "projectPrefix") -}}
{{- /* The same rule as projectns.Validate (services/catalyst/pkg/projectns) and values.schema.json; change all three together. */ -}}
{{- if or (gt (len $prefix) 34) (not (regexMatch "^[a-z][-a-z0-9]*-$" $prefix)) -}}
{{- fail (printf "global.namespaces.projectPrefix %q must start with a lowercase letter, contain only lowercase letters, digits and \"-\", end with \"-\" and be at most 34 characters" $prefix) -}}
{{- end -}}
{{- if hasPrefix "kube-" $prefix -}}
{{- fail (printf "global.namespaces.projectPrefix %q may not start with \"kube-\", which Kubernetes reserves for its own namespaces" $prefix) -}}
{{- end -}}
{{- $controlPlane := .Values.global.control_plane_namespace | default "controlplane" -}}
{{- range $key, $ns := $namespaces -}}
{{- range $reserved := uniq (list "prj-" $prefix) -}}
{{- if hasPrefix $reserved $ns -}}
{{- fail (printf "%s %q may not start with %q: that prefix is reserved for project namespaces" $key $ns $reserved) -}}
{{- end -}}
{{- end -}}
{{- if eq $ns $controlPlane -}}
{{- fail (printf "%s %q is the self-hosted control plane's namespace (global.control_plane_namespace), which the data plane may not share: both install a Service named dapr-sentry, and uninstalling would delete it" $key $ns) -}}
{{- end -}}
{{- /* default stays allowed as the release namespace: helm template renders into it unless told otherwise, and the chart's CI and tooling render it that way. */ -}}
{{- if or (eq $ns "kube-system") (and (eq $ns "default") (ne $key "the release namespace")) -}}
{{- fail (printf "%s %q is a Kubernetes namespace the data plane may not take: its network policies would apply to everything there, and uninstalling may delete it" $key $ns) -}}
{{- end -}}
{{- end -}}
{{- end -}}
