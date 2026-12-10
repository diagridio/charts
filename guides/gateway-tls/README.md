# Configuring Catalyst Gateway TLS

The Catalyst gateway terminates TLS for HTTP traffic entering Catalyst from your apps and from outside the cluster. It passes the region's gRPC control plane services (Sentry, management, the Dapr API, placement and scheduler) through without terminating TLS; they present their own certificates, so the certificate in this guide is not used for them. The [Gateway TLS](../../charts/catalyst/README.md#gateway-tls) section of the chart README lists those hostnames.

The gateway certificate covers the region's wildcard, `*.<region-domain>`. A region served on [one hostname](../gateway-exposure/README.md#one-hostname-for-all-projects) needs no wildcard: its certificate names that one hostname, such as `catalyst-api.mycompany.com`, and the examples below work the same with that name in place of the wildcard.

## Choose where the certificate comes from

`gateway.tls.source` picks one of three:

| `source` | The certificate is | Needs | Use it for |
|---|---|---|---|
| `selfSigned` | issued by a private CA the chart has cert-manager create for the region | cert-manager | evaluation, private networks, and anywhere you can hand clients a CA |
| `issuer` | issued by cert-manager from your `Issuer` or `ClusterIssuer`: Let's Encrypt, Vault, Venafi or a CA issuer holding your corporate CA | cert-manager | production with automated issuance |
| `secret` (default) | a `kubernetes.io/tls` secret you create and renew | nothing | a certificate you get from your PKI team or any other tool |

With every source the gateway reloads a renewed certificate on its own: cert-manager, or you, update the secret, and the gateway serves the new certificate within seconds, without a restart.

When a private CA signed the certificate (always with `selfSigned`, and with `issuer` or `secret` when the CA is not a public one), the [agent hands the CA to the region's sidecars](#private-or-self-signed-ca) for you. Your own applications and machines that call the region also need it.

For the chart values, see the [`gateway.tls`](../../charts/catalyst/README.md#gateway-tls) reference.

### Install cert-manager

`selfSigned` and `issuer` need [cert-manager](https://cert-manager.io/) in the cluster. Skip this if it already runs there.

```bash
helm install cert-manager oci://quay.io/jetstack/charts/cert-manager \
  --namespace cert-manager --create-namespace \
  --version v1.19.2 \
  --set crds.enabled=true \
  --wait
```

For an [air-gapped install](../air-gapped/README.md), mirror the cert-manager images (`cert-manager-controller`, `cert-manager-webhook`, `cert-manager-cainjector` and `cert-manager-startupapicheck` from `quay.io/jetstack`) and set the chart's `image.repository` values to your registry.

## Option 1: Self-signed (`source: selfSigned`)

```yaml
gateway:
  tls:
    enabled: true
    source: selfSigned
    dnsNames:
      - "*.myregion.example.com"
```

The chart creates, in the release namespace:

- a CA, `<release>-gateway-ca`, valid for ten years. It keeps its key when cert-manager renews it, so a client that trusts it keeps trusting it.
- the gateway certificate, `<release>-gateway-tls`, for `dnsNames`, valid for 90 days and renewed 30 days before it expires. Its secret holds `tls.crt`, `tls.key` and the CA as `ca.crt`.

Export the CA for your applications and your machine:

```bash
kubectl -n cra-agent wait --for=condition=ready certificate/<release>-gateway-tls --timeout=2m
kubectl -n cra-agent get secret <release>-gateway-tls -o jsonpath='{.data.ca\.crt}' | base64 -d > ca.crt
```

Then follow [Application trust](#application-trust). The [kind guide](../kind/README.md) walks through this end to end, including trusting the CA on macOS, Linux and Windows.

## Option 2: Your cert-manager issuer (`source: issuer`)

Point the chart at an `Issuer` in the release namespace, or a `ClusterIssuer`, and it requests the certificate from it:

```yaml
gateway:
  tls:
    enabled: true
    source: issuer
    issuerRef:
      name: letsencrypt-prod
      kind: ClusterIssuer    # the default; or Issuer
    dnsNames:
      - "*.myregion.example.com"
```

The certificate lasts 90 days and renews 30 days before it expires; change that with `gateway.tls.duration` and `gateway.tls.renewBefore`. A wildcard from Let's Encrypt needs a [DNS-01 solver](https://cert-manager.io/docs/configuration/acme/dns01/) on the issuer.

When the issuer signs with a private CA (a cert-manager `ca` issuer, or Vault or Venafi with an internal root), also set `gateway.tls.certificates.caFile: ca.crt`. cert-manager writes the CA under that key, and the agent hands it to the sidecars. A public CA such as Let's Encrypt needs nothing more.

An issuer of your own that signs with your corporate CA looks like this, with the CA's certificate and key in the secret `corporate-ca` in the `cert-manager` namespace:

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: corporate-ca
spec:
  ca:
    secretName: corporate-ca
```

## Option 3: Your own secret (`source: secret`)

Use this when the certificate comes from somewhere cert-manager cannot reach: a certificate your PKI team issues, or one another tool already manages.

1. Create a TLS secret in the Catalyst release namespace:

   ```bash
   kubectl -n cra-agent create secret tls my-gateway-tls \
     --cert=path/to/server.crt \
     --key=path/to/server.key
   ```

   `server.crt` is the certificate followed by any intermediate certificates.

2. Point the chart at it:

   ```yaml
   gateway:
     tls:
       enabled: true
       existingSecret: my-gateway-tls
   ```

If your secret stores the certificate and key under other keys, also set `gateway.tls.certificates`:

```yaml
gateway:
  tls:
    enabled: true
    existingSecret: my-gateway-tls
    certificates:
      certFile: server.crt
      keyFile: server.key
```

For a quick test you can instead pass the certificate and key inline, `--set-file gateway.tls.cert=server.crt --set-file gateway.tls.key=server.key`, and the chart creates `<release>-gateway-tls` from them.

You renew the certificate. Replace the secret before it expires and the gateway picks it up:

```bash
kubectl -n cra-agent create secret tls my-gateway-tls \
  --cert=path/to/server.crt --key=path/to/server.key \
  --dry-run=client -o yaml | kubectl apply -f -
```

### A certificate from a private CA

When your corporate or internal CA signed the certificate, put the CA in the secret as `ca.crt` too. `kubectl create secret tls` takes only a certificate and a key, so create a generic secret of type `kubernetes.io/tls`:

```bash
kubectl -n cra-agent create secret generic my-gateway-tls \
  --type=kubernetes.io/tls \
  --from-file=tls.crt=path/to/server.crt \
  --from-file=tls.key=path/to/server.key \
  --from-file=ca.crt=path/to/ca.crt
```

and tell the chart which key holds it:

```yaml
gateway:
  tls:
    enabled: true
    existingSecret: my-gateway-tls
    certificates:
      caFile: ca.crt
```

## Private or self-signed CA

Three things have to trust a private CA:

- **The region's sidecars.** The agent reads the CA from the gateway's secret, under the key `gateway.tls.certificates.caFile` names (`ca.crt` for `selfSigned`, without setting it), and includes it in the configuration it hands every sidecar. `caFile` is copied into `agent.config.host.ingress.tls.secret.ca_file`, which is the same setting; if you set both, the agent value wins.
- **Your applications**, because they call your project endpoints (`https://http-<project-id>.<region-domain>`) through the gateway. See [Application trust](#application-trust).
- **Machines that use the CLI or the console against the region**, such as your laptop. Add `ca.crt` to the operating system's trust store, as in step 5 of the [kind guide](../kind/README.md).

For the sidecars' own outbound connections to other services signed by a private CA, add it through [Sidecar Outbound TLS Trust](../../charts/catalyst/README.md#sidecar-outbound-tls-trust).

### Application trust

Every application that calls a project endpoint needs the CA, or each call fails certificate verification (a typical message is `self signed certificate in certificate chain`). Mount `ca.crt` into the application pod, for example from a ConfigMap:

```bash
kubectl -n <app-namespace> create configmap catalyst-ca --from-file=ca.crt=ca.crt
```

then point the runtime's trust at it:

- **Go, and OpenSSL-based runtimes such as Python:** `SSL_CERT_FILE`. It replaces the system bundle rather than adding to it, so point it at a file holding the system roots followed by `ca.crt` if the application also calls public endpoints.
- **gRPC clients built on gRPC C-core** (Python, among others): `GRPC_DEFAULT_SSL_ROOTS_FILE_PATH`, which gRPC reads instead of `SSL_CERT_FILE`.
- **Node.js:** `NODE_EXTRA_CA_CERTS`, which adds to the built-in roots.
- **Anything else:** your language's trust store setting (a Java truststore, for example), or bake the CA into the image's system trust store.

With many application namespaces, [trust-manager](https://cert-manager.io/docs/trust/trust-manager/) can copy the CA into each of them from the gateway's secret.

### Check it

From somewhere that resolves the region's domain, ask the gateway for a project endpoint and verify it against the CA:

```bash
openssl s_client -connect http-<project-id>.<region-domain>:443 \
  -servername http-<project-id>.<region-domain> \
  -CAfile ca.crt </dev/null
```

A good answer ends with `Verify return code: 0 (ok)`. Run it again without `-CAfile`: it should then fail verification, which confirms the CA, not a public root, is what makes it pass.

Then confirm the agent loaded the CA. It reads it when it starts, waiting up to a minute for cert-manager to issue the certificate. A `helm upgrade` that changes `gateway.tls` restarts the agent for you; after the CA changes any other way, such as a secret you replace, restart it yourself:

```bash
kubectl -n cra-agent rollout restart deploy/agent
kubectl -n cra-agent logs deploy/agent | grep 'ingress TLS'
```

You should see `loaded ingress TLS CA certificate from secret cra-agent/<secret> (key: ca.crt)`. Instead:

- `failed to read ingress TLS CA from secret` means the agent could not read the secret from its namespace, or the secret has no key by that name within a minute. The agent exits rather than hand sidecars a configuration without the CA, and Kubernetes restarts it to try again. Check with `kubectl -n cra-agent get secret <secret> -o jsonpath='{.data}'`, and with `selfSigned` or `issuer`, `kubectl -n cra-agent describe certificate <release>-gateway-tls`.
- No line at all means no CA key is configured: `source` is not `selfSigned` and neither `caFile` nor `ca_file` is set.

## Certificate rotation

The gateway watches its secret and reloads the certificate when it changes, whatever the source:

- **`selfSigned` and `issuer`**: cert-manager renews the certificate 30 days before it expires, in place.
- **`secret`**: replace the secret, as in [Option 3](#option-3-your-own-secret-source-secret).
- **Inline `cert`/`key`**: re-run `helm upgrade` with the new `--set-file` values. The chart's secret carries a checksum annotation, so the gateway pods also roll.

Switching away from `selfSigned` leaves the region CA's secret, `<release>-gateway-ca`, behind: cert-manager does not delete a secret with its `Certificate`. Delete it once nothing trusts that CA any more.

Rotating a private CA itself is different: clients that trust the old CA reject a certificate from the new one. Add the new CA to every trust store first, then switch the gateway to a certificate it signed, then remove the old CA. The `selfSigned` CA lasts ten years and keeps its key across renewals, so it needs this only when you replace it on purpose.

## Troubleshooting

- **`gateway.tls.source selfSigned needs ...` or `issuer needs ...` at install:** the chart checks the values each source requires: `enabled: true`, `dnsNames`, and for `issuer`, `issuerRef.name`. `selfSigned` and `issuer` refuse an `existingSecret` or inline `cert`/`key`, because cert-manager writes the secret.
- **`no matches for kind "Certificate"` at install:** cert-manager is not installed. See [Install cert-manager](#install-cert-manager).
- **Gateway pod stuck in `ContainerCreating`:** the secret does not exist yet. With `selfSigned` or `issuer`, check the certificate: `kubectl -n cra-agent describe certificate <release>-gateway-tls`. An ACME issuer that cannot complete its challenge leaves it pending.
- **`gateway.tls.enabled: true` but no secret found:** with `source: secret`, either set `existingSecret` to a TLS secret in the release namespace, or provide `cert`/`key` inline so the chart creates one.
- **Verify what the gateway is serving:**

  ```bash
  openssl s_client -connect <any-hostname>.<region-domain>:443 -servername <any-hostname>.<region-domain> </dev/null 2>/dev/null \
    | openssl x509 -noout -subject -issuer -dates
  ```

  and what the secret holds:

  ```bash
  kubectl -n cra-agent get secret <secret-name> -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -subject -issuer -dates
  ```

  If the secret holds a newer certificate than the gateway serves, check that the gateway runs a chart version with certificate reload, then restart it once: `kubectl -n cra-agent rollout restart deploy/gateway-envoy`.

See the [cert-manager documentation](https://cert-manager.io/docs/) for issuer-specific setup.
