{{/*
What the region's Dapr needs cluster-wide, which this chart creates so the agent
does not have to: the Dapr CRDs in the dapr.io and dapr.diagrid.io groups
(crds.yaml, crds-adoption.yaml) and the
ClusterRoles of the Dapr operator, scheduler and Sentry, with the operator's
per-namespace grants (rbac.yaml). The agent installs the Dapr chart itself
with global.rbac.skipClusterRBAC and Helm's skip-CRDs, so it renders neither.
*/}}

{{/*
catalyst.daprClusterRoleName names one Dapr service's ClusterRole and its
binding. It also names the operator's per-namespace grants: "operator-project",
the ClusterRole the agent binds in each project namespace, which the agent
spells out too (DaprOperatorProjectRole in its namespace handler), and
"operator-config", a Role and its binding in the Dapr namespace. The
ClusterRoles are cluster-scoped, so the name carries the release namespace:
two regions installed side by side in one cluster each get their own. The
"catalyst-" prefix keeps them apart from the names the Dapr chart renders
(dapr-operator-admin, dapr-scheduler, dapr-sentry, dapr-sentry-<namespace>),
which an open-source Dapr in the same cluster uses.
Usage: include "catalyst.daprClusterRoleName" (dict "service" "operator" "context" .)
*/}}
{{- define "catalyst.daprClusterRoleName" -}}
{{- printf "catalyst-dapr-%s-%s" .service .context.Release.Namespace -}}
{{- end -}}

{{/*
catalyst.daprCRDs lists the Dapr CRDs this chart ships as JSON: the fork's
dapr.io CRDs (files/dapr-crds, which `make dapr-sync` copies from the pinned
Dapr fork), then the same kinds in the dapr.diagrid.io group (files/dapr-diagrid-crds,
which it generates from them), where the agent writes a second copy of each
Catalyst Dapr resource (CAP-3060). A region without dapr.io
(catalyst.daprIODisabled, CAP-3083) ships only the dapr.diagrid.io ones, and
never looks at a dapr.io CRD: an open-source Dapr in the cluster owns those.
Each entry has the state of the CRD of that
name in the cluster and the conversion webhook clientConfig it already holds
there, for catalyst.daprCRD to keep:

  excluded  dapr.crds.exclude names it: another owner in the cluster has it,
            and this chart neither looks nor renders it.
  absent    there is none, or the render cannot look (helm template, Argo CD,
            a client-side dry run). The release creates it.
  ours      this release owns it. The release upgrades it.
  unowned   it carries no owner's metadata: an agent before CAP-2983 installed
            it from the Dapr chart's crds/ directory and kept it current with a
            server-side apply. Helm refuses to adopt an object without its
            ownership metadata, and it checks that before any pre-upgrade hook
            runs, so the release leaves it out this time and
            crds-adoption.yaml brings it current and stamps this release on it.
            The next install or upgrade finds it "ours". No agent created a
            dapr.diagrid.io CRD, so only a hand-made one is found unowned.

A CRD another Helm release or an Argo CD application owns, and that
dapr.crds.exclude does not name, fails the render: taking it over would fight
that owner on every upgrade. So does an exclude entry that names no CRD here.
The render cannot tell an uninstalled release from a live one, so the message
says how to release a CRD by hand; the cleanup hook (post-delete-hook.yaml) does
that for this release's own CRDs on uninstall.
Usage: include "catalyst.daprCRDs" . | fromJsonArray
*/}}
{{- define "catalyst.daprCRDs" -}}
{{- $out := list -}}
{{- $exclude := .Values.dapr.crds.exclude | default list -}}
{{- $names := list -}}
{{- $daprIODisabled := include "catalyst.daprIODisabled" . -}}
{{- range $path, $_ := .Files.Glob "files/{dapr-crds,dapr-diagrid-crds}/*.yaml" -}}
{{- $name := ($.Files.Get $path | fromYaml).metadata.name -}}
{{- /* exclude may name any of the chart's CRDs, a dapr.io one included in a
       region without dapr.io, which renders none of them anyway. */ -}}
{{- $names = append $names $name -}}
{{- if and $daprIODisabled (not (hasPrefix "files/dapr-diagrid-crds/" $path)) -}}
{{- continue -}}
{{- end -}}
{{- $state := "absent" -}}
{{- $live := dict -}}
{{- if has $name $exclude -}}
{{- $state = "excluded" -}}
{{- else -}}
{{- $live = lookup "apiextensions.k8s.io/v1" "CustomResourceDefinition" "" $name -}}
{{- end -}}
{{- if $live -}}
{{- $ann := $live.metadata.annotations | default dict -}}
{{- $release := get $ann "meta.helm.sh/release-name" -}}
{{- $releaseNamespace := get $ann "meta.helm.sh/release-namespace" -}}
{{- $argo := get $ann "argocd.argoproj.io/tracking-id" -}}
{{- if and (eq $release $.Release.Name) (eq $releaseNamespace $.Release.Namespace) -}}
{{- $state = "ours" -}}
{{- else if $release -}}
{{- fail (printf "the CRD %s belongs to the Helm release %s in namespace %s. Add it to dapr.crds.exclude, with every other Dapr CRD that release ships, or set dapr.crds.enabled=false if it ships all of them. If that release is uninstalled, remove the CRD's meta.helm.sh/release-name and meta.helm.sh/release-namespace annotations and its app.kubernetes.io/managed-by label, and this chart adopts it" $name $release $releaseNamespace) -}}
{{- else if $argo -}}
{{- fail (printf "the CRD %s belongs to the Argo CD application %s. Add it to dapr.crds.exclude, with every other Dapr CRD that application ships, or set dapr.crds.enabled=false if it ships all of them" $name $argo) -}}
{{- else -}}
{{- $state = "unowned" -}}
{{- end -}}
{{- end -}}
{{- $clientConfig := dig "spec" "conversion" "webhook" "clientConfig" dict $live -}}
{{- $out = append $out (dict "path" $path "name" $name "state" $state "clientConfig" $clientConfig) -}}
{{- end -}}
{{- range $exclude -}}
{{- if not (has . $names) -}}
{{- fail (printf "dapr.crds.exclude names %s, which is not one of this chart's Dapr CRDs: %s" . (join ", " $names)) -}}
{{- end -}}
{{- end -}}
{{- toJson $out -}}
{{- end -}}

{{/*
catalyst.daprCRD renders one Dapr CRD, given its entry from catalyst.daprCRDs.

- helm.sh/resource-policy: keep, and Argo CD's Prune=false,Delete=false:
  deleting a CRD deletes every resource of its kind, so neither an uninstall
  nor turning dapr.crds.enabled off may delete one.
- A conversion webhook clientConfig already in the cluster is kept. The fork
  ships subscriptions.dapr.io pointing at a placeholder that a Dapr operator
  serving the webhook patches in; root Dapr does not serve it, but another Dapr
  operator in the cluster may. subscriptions.dapr.diagrid.io serves one version
  and has no webhook.
- With adopt, the ownership metadata Helm checks before it adopts an object,
  for crds-adoption.yaml to apply.
Usage: include "catalyst.daprCRD" (dict "crd" <catalyst.daprCRDs entry> "adopt" false "context" .)
*/}}
{{- define "catalyst.daprCRD" -}}
{{- $ctx := .context -}}
{{- $crd := $ctx.Files.Get .crd.path | fromYaml -}}
{{- $liveClientConfig := .crd.clientConfig -}}
{{- if and $liveClientConfig (dig "spec" "conversion" "webhook" "clientConfig" dict $crd) -}}
{{- $_ := set $crd.spec.conversion.webhook "clientConfig" $liveClientConfig -}}
{{- end -}}
{{- $annotations := merge (dict "helm.sh/resource-policy" "keep" "argocd.argoproj.io/sync-options" "Prune=false,Delete=false") ($crd.metadata.annotations | default dict) -}}
{{- $labels := $crd.metadata.labels | default dict -}}
{{- if .adopt -}}
{{- $_ := set $labels "app.kubernetes.io/managed-by" "Helm" -}}
{{- $_ := set $annotations "meta.helm.sh/release-name" $ctx.Release.Name -}}
{{- $_ := set $annotations "meta.helm.sh/release-namespace" $ctx.Release.Namespace -}}
{{- end -}}
{{- $_ := set $crd.metadata "annotations" $annotations -}}
{{- $_ := set $crd.metadata "labels" $labels -}}
{{- toYaml $crd -}}
{{- end -}}
