# Deploying Catalyst to a KinD Cluster

This guide shows how to deploy [Diagrid Catalyst](https://docs.diagrid.io/catalyst/) to a local [Kubernetes](https://kubernetes.io/) cluster using [KinD](https://kind.sigs.k8s.io/).

## KinD
[KinD](https://kind.sigs.k8s.io/) (Kubernetes in Docker) is a tool for running local Kubernetes clusters using [Docker](https://www.docker.com/) container nodes.

## Prerequisites

- [Docker](https://docs.docker.com/get-docker/)
- [Kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation)
- [kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl/)
- [Diagrid CLI](https://docs.diagrid.io/catalyst/references/cli-reference/intro)
- [Helm](https://helm.sh/)
- [jq](https://stedolan.github.io/jq/download/)

## Step 1: Create a Kind Cluster 📦

Create a Kind cluster:

```bash e2e=create-cluster
kind create cluster --name catalyst
```

## Step 2: Create a Catalyst Region 🏢

Use the [Diagrid CLI](https://docs.diagrid.io/catalyst/references/cli-reference/intro) to create a new Region:

```bash e2e=create-region
# --api is only required when running against a none production environment.
diagrid login

# Create a new region and capture the join token
export JOIN_TOKEN=$(diagrid region create kind-region --ingress "https://*.127.0.0.1.nip.io:9082" | jq -r .joinToken)
```

> NOTE: we provide the ingress flag indicating how dapr runtime instances are going to be exposed. With this Diagrid Catalyst will be able to configure its gateway with the appropriate wildcard domain and the project URLs will be accurate with how the dapr runtime is exposed.

## Step 3: Install PostgreSQL (Optional) 💿

If you want to use the [Dapr Workflow API](https://docs.dapr.io/developing-applications/building-blocks/workflow/workflow-overview/), install [PostgreSQL](https://www.postgresql.org/):

> [!IMPORTANT]
> Catalyst defaults the Dapr scheduler to a **Postgres backend**, and the scheduler uses
> PostgreSQL **logical replication**. A bring-your-own PostgreSQL must therefore be started
> with `wal_level = logical` and the related replication settings below — otherwise the
> `dapr-scheduler-server` pods crash with `logical decoding requires "wal_level" >= "logical"`.
> (This tuning is only needed for external PostgreSQL; the chart's self-hosted managed
> PostgreSQL, `global.postgresql.create: true`, already sets it for you.)

```bash e2e=install-postgres
# Add Bitnami chart repository
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

# PostgreSQL values: enable logical replication so the Dapr Postgres scheduler works
cat > postgres-values.yaml << EOF
auth:
  postgresPassword: postgres
  database: catalyst
image:
  repository: bitnamilegacy/postgresql
primary:
  extendedConfiguration: |
    wal_level = logical
    shared_preload_libraries = 'pgoutput'
    max_replication_slots = 50
    max_wal_senders = 50
    wal_log_hints = on
EOF

# Install PostgreSQL
helm install postgres bitnami/postgresql \
  --create-namespace \
  --namespace postgres \
  -f postgres-values.yaml
```

## Step 4: Install cert-manager 🔐

The region serves HTTPS with a self-signed certificate. The chart has
[cert-manager](https://cert-manager.io/) create a private CA for the region and issue the
certificate from it, and renews it for you.

```bash e2e=install-cert-manager
helm install cert-manager oci://quay.io/jetstack/charts/cert-manager \
     -n cert-manager \
     --create-namespace \
     --version v1.19.2 \
     --set crds.enabled=true \
     --wait
```

Skip this step if the cluster already runs cert-manager.

## Step 5: Configure and Install Catalyst ⚡️

The chart ships a values file for this guide,
[`examples/kind.yaml`](../../charts/catalyst/examples/kind.yaml). Pull the chart to get it:

```bash e2e=pull-chart
helm pull oci://public.ecr.aws/diagrid/catalyst --version 1.139.0 --untar
```

It points Catalyst at the PostgreSQL you installed in step 3 and turns on HTTPS for the
gateway with a self-signed certificate for `*.127.0.0.1.nip.io`
(`gateway.tls.source: selfSigned`). If you skipped PostgreSQL, edit
`catalyst/examples/kind.yaml` as its comments describe: Postgres off, and the scheduler on etcd.

Install the Catalyst Helm chart:

```bash e2e=install-catalyst
# Install Catalyst using the Helm chart
helm install catalyst oci://public.ecr.aws/diagrid/catalyst \
     -n cra-agent \
     --create-namespace \
     -f catalyst/examples/kind.yaml \
     --set join_token="${JOIN_TOKEN}" \
     --version 1.139.0
```

Trust the region's CA on your machine, so the CLI and your browser accept the certificate.
cert-manager writes it into the gateway's secret as `ca.crt`:

```bash e2e=export-ca
kubectl -n cra-agent wait --for=condition=ready certificate/catalyst-gateway-tls --timeout=2m
kubectl -n cra-agent get secret catalyst-gateway-tls -o jsonpath='{.data.ca\.crt}' | base64 -d > ca.crt
```

On macOS:

```bash e2e=trust-ca-macos
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.crt
```

On Linux (Ubuntu):

```bash e2e=trust-ca-linux
sudo cp ca.crt /usr/local/share/ca-certificates/catalyst-kind-ca.crt
sudo update-ca-certificates
```

On Windows:

```powershell e2e=trust-ca-windows
Import-Certificate -FilePath "ca.crt" -CertStoreLocation Cert:\LocalMachine\Root
```

The CA is valid for ten years and survives certificate renewals, so you trust it once. The
region's sidecars get it from the agent; you do not configure them.

## Step 6: Verify the Installation ✅

Wait for all the Kubernetes pods to be ready:

> [!NOTE]
> This may take several minutes  ⏳

```bash e2e=verify-install
kubectl -n cra-agent wait --for=condition=ready pod --all --timeout=5m

# Verify the region exists and is connected
diagrid region list
```

## Step 7: Port Forward to Gateway

Port forward to the Gateway to expose Catalyst to your host machine. The command keeps
running: leave it open, and run the next steps in another terminal.

```bash e2e=port-forward
kubectl port-forward -n cra-agent svc/gateway-envoy 9082:8443
```

## Step 8: Create a Project and Deploy App Identities 🚀

Create a Project in your Region

```bash e2e=create-project
# Create the project
diagrid project create kind-project --region kind-region

# Use the project
diagrid project use kind-project
```

Create [App Identities](https://docs.diagrid.io/catalyst/concepts/appids)
```bash e2e=create-appids
# --wait returns once each App ID is ready
diagrid appid create app1 --wait
diagrid appid create app2 --wait
```

Send messages between your App Identities. Start a listener for app1 and leave it running:

```bash e2e=listen-app1
# Wait until a log line like:
# ✅ Connected App ID "app1" to http://localhost:61016 ⚡️
diagrid listen -a app1
```

In a second terminal, call app1 from app2:

```bash e2e=invoke-app1
diagrid call invoke get app1.hello -a app2
```

The listener for app1 prints the request it received:

```json
{
  "method": "GET",
  "url": "/hello"
}
```

This proves that you are able to use [Dapr's service invocation API](https://docs.dapr.io/developing-applications/building-blocks/service-invocation/service-invocation-overview/) by calling your App Identity via the forwarded port.

In this scenario, we have used the Diagrid CLI to act as both the sending and receiving applications.

To view more details, open the Catalyst web console by running:

```bash e2e=open-console
# Open the Catalyst console in your web browser
diagrid web
```

## Step 9: Write your applications 🎩

Now that you've demonstrated how to deploy a Project to your Catalyst Region along with 2 App Identities. You can head over to our [local development docs](https://docs.diagrid.io/catalyst/how-to-guides/develop-locally) to see how to start writing applications that can leverage App Identities to easily build distributed systems.
