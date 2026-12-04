# KVAT NKP GitOps

`Target-Architecture-Definition.md` is the accepted target. `As-Built.md` is the recorded state of the three clusters and the items still open. Both are dated 4 December 2026.

Git is the source of truth for the three running Pulaski Nutanix Kubernetes Platform clusters: `sup-k8s-dkc01` (dev), `sup-k8s-tkc01` (test), and `sup-k8s-pkc01` (prod). Argo CD renders Kustomize overlays. The GitOps instance is the Argo CD already running on `sup-k8s-dkc01` (`https://10.150.120.11/argocd`, v3.6.1). `kvat-nkp-app-of-apps` is installed there and stays manual. Test Argo CD is `https://10.150.115.12` (v3.6.1, LoadBalancer, no repository and no Applications). Prod Argo CD is `https://10.150.110.12` (v3.6.1, LoadBalancer). Both use the same Dex login as the cluster they run on.

Those clusters were built self-managed and air-gapped. They are no longer air-gapped, so image pulls are not limited to the in-cluster registry. `Build-ProdCluster.ps1` and `Build-TestCluster.ps1` record the prod and test `nkp create` inputs, including the NKP 2.19.0 air-gap bundles under `/home/administrator/nkp-image-work/nkp-v2.19.0`. `Test-DevCluster.ps1` records the dev API, gateway, MetalLB range, and bastion. The annotation `kvat.foodcity.com/nkp-target-release` is still `2.19.1` from the original scaffold. The repo does not say which of those two versions should win. Active Directory is attached after the local break-glass admin can log in. Ingress certificates come after ingress exists.

`NKP-NAI-Cluster-Build-Spec.md` and `NKP-Cluster-Inspection.md` describe a different build (a management cluster plus NAI, inspected 29 Oct 2026, before these three clusters were recorded). They are not inputs to these manifests and were left unchanged. Do not copy VLAN 505, 154, or 525 from that spec into these clusters.

## Layout

```
kustomization.yaml                 # local render of every package; Argo CD does not use it
argocd/                            # AppProject, app-of-apps, ApplicationSets
  git-repo.yaml                    # the one place the Git repo URL is set (local-config)
  repo-creds-contract.yaml         # GitHub App repo-creds shape, no secret (local-config)
bases/cluster/                     # CAPI + Nutanix + NKPCluster skeleton
bases/identity/                    # Dex LDAP connector, cluster RBAC, break-glass contract
bases/argocd-sso/                  # Argo CD RBAC for those same AD groups
overlays/{dev,test,prod}/dex-client/    # Dex OIDC client for that cluster's Argo CD
overlays/{dev,test,prod}/argocd-sso/    # argocd-cm issuer URL and that cluster's kommander CA
bases/secrets/                     # secret-name contract and Delinea seam
  backends/external-secrets/       # active backend (ExternalSecret, no secret data)
  backends/delinea-operator/       # seam note only; operator CRDs are not invented
  contract/                        # secret names and Delinea ids
bases/ingress-certs/               # Food City ingress cert, ExternalSecret plus Traefik TLSStore
bases/day2/cohesity/               # Cohesity day-2 slot; chart is not in the catalog
bases/day2/catalog/                # NKP day-2 AppDeployments, same list on every cluster
overlays/{dev,test,prod}/          # one workload cluster each
  env/                             # cluster name, namespace, per-env value sheet
  ingress/                         # trusted ingress cert for that env, manual sync after Delinea ids are real
```

Each overlay builds `bases/cluster` and applies `overlays/<env>/env`, a Kustomize component. The component renames the namespace to `kvat-<env>`. Kustomize does not rename Namespace objects on its own, so the component sets the namespace name explicitly. `nameSuffix` keeps `kustomizeconfig.yaml` name references aligned when `overlays/` renders all three environments together. Replacements then set the Cluster, machines, Prism credential, and kubeconfig names from the running cluster name. The copy under each `overlays/<env>/env/` has to stay identical to `bases/cluster/kustomizeconfig.yaml`, because Kustomize only loads configuration files from inside the overlay.

The jump-host kubeconfig file is `<cluster>.conf` under `/home/administrator/clusters/`. The in-cluster Secret name in git is `<cluster>-kubeconfig`.

| Environment | Namespace | Cluster | Control plane and workers | Prism credential | Kubeconfig secret | Ingress certificate |
|---|---|---|---|---|---|---|
| dev | `kvat-dev` | `sup-k8s-dkc01` | `sup-k8s-dkc01-control-plane`, `sup-k8s-dkc01-workers` | `prism-credentials-sup-k8s-dkc01` | `sup-k8s-dkc01-kubeconfig` | `sup-k8s-dkc01-ingress` |
| test | `kvat-test` | `sup-k8s-tkc01` | `sup-k8s-tkc01-control-plane`, `sup-k8s-tkc01-workers` | `prism-credentials-sup-k8s-tkc01` | `sup-k8s-tkc01-kubeconfig` | `sup-k8s-tkc01-ingress` |
| prod | `kvat-prod` | `sup-k8s-pkc01` | `sup-k8s-pkc01-control-plane`, `sup-k8s-pkc01-workers` | `prism-credentials-sup-k8s-pkc01` | `sup-k8s-pkc01-kubeconfig` | `sup-k8s-pkc01-ingress` |

The CAPI objects are a skeleton (Cluster, NutanixCluster, KubeadmControlPlane, NutanixMachineTemplate, KubeadmConfigTemplate, MachineDeployment, NKPCluster) filled with the values the build scripts recorded. Before the first sync, diff that skeleton against the YAML produced by the NKP CLI for these clusters, and keep the result under these overlays. The CLI flag that prints the YAML is version-specific and was not confirmed. The build scripts call `nkp create cluster nutanix --self-managed`.

## How Argo CD consumes it

Argo CD itself is not installed by this repo. NKP's own GitOps component and a standalone Argo CD install are both decisions still open, and this repo will not add a Helm chart or a HelmRelease for either. Installing Argo CD is a TODO: render upstream manifests into Kustomize, or record the chosen out-of-band install.

The root object is `argocd/app-of-apps.yaml`, already installed on `sup-k8s-dkc01`. Its source path is `argocd/`, so it reconciles the AppProject and the child Applications. Workload-cluster Applications are generated by `kvat-nkp-workload-clusters`, one per running cluster (`sup-k8s-dkc01`, `sup-k8s-tkc01`, `sup-k8s-pkc01`), with source path `overlays/<env>`. Dev destinations use `https://kubernetes.default.svc` because Argo CD is on that cluster. Test destinations use `https://10.150.115.10:6443` and prod destinations use `https://10.150.110.10:6443`, because those clusters were built `--self-managed` and their Cluster API objects live on their own APIs. The AppProject does not allow `kvat-test` or `kvat-prod` on the in-cluster API.

`kvat-nkp-secrets` and `kvat-nkp-identity` are ApplicationSets with the same list shape as the workload set (`env`, `cluster`, `server`, and labels `kvat.foodcity.com/cluster` and `kvat.foodcity.com/environment`). Each generates one Application per cluster. Secrets sync `bases/secrets` to namespace `external-secrets`. Identity syncs `bases/identity` to namespace `kommander`. Ingress certificates use the same servers. Dev uses `https://kubernetes.default.svc`. Test uses `https://10.150.115.10:6443` and prod uses `https://10.150.110.10:6443`. The AppProject allows `kommander`, `external-secrets`, `cohesity-system`, and `kommander-default-workspace` on the in-cluster API and on the test and prod APIs. Dev no longer targets `https://10.150.120.10:6443`, because that URL is not a registered Argo CD cluster.

`kvat-nkp-day2` applies `bases/day2/cohesity` to `cohesity-system` on all three clusters. The NKP catalog has no Cohesity ClusterApp, and Cohesity does not publish `netbackupkops-helm-chart`, so this set does not create an AppDeployment or a HelmRelease. It creates ServiceAccount `cohesity`, ClusterRoleBinding `cohesity-admin` (`cluster-admin`), and Secret `cohesity-token`. Register the cluster in Helios with that token. Helios then deploys Velero and the datamover, and the pods can pull images because the cluster is not air-gapped. Dev already runs catalog Velero 12.0.0. Registering dev while that release is present puts two Velero installs on one cluster. The token stays out of git.

`kvat-nkp-day2-catalog` applies `bases/day2/catalog` to `kommander-default-workspace` on the same three clusters. The Applications are `sup-k8s-dkc01-day2-catalog`, `sup-k8s-tkc01-day2-catalog`, and `sup-k8s-pkc01-day2-catalog`. Each AppDeployment names a ClusterApp that is already installed: `cert-manager-1.20.3`, `external-secrets-2.7.0`, `gatekeeper-3.23.0`, `gateway-api-crds-1.11.2`, `karma-traefik-0.0.5`, `kommander-flux-2.8.5`, `prometheus-thanos-traefik-0.0.5`, `reloader-2.2.14`, and `traefik-39.0.7`. External Secrets `2.7.0` is the day-2 operator Delinea documents for Secret Server. Kommander installs the chart. A sync adopts the existing AppDeployment. The copy of `external-secrets` in namespace `kommander` has per-cluster overrides and stays with Kommander.

`.github/workflows/kvat.yaml` is the pipeline. Every pull request and every push to `main` renders the packages above with Kustomize. A push to `main` then syncs `kvat-nkp-app-of-apps` and the three day-2 catalog Applications. The workflow reads GitHub Actions secrets `ARGOCD_USERNAME` and `ARGOCD_PASSWORD`. It does not sync the workload, secrets, or Cohesity Applications.

Dev Applications use the in-cluster API, which Argo CD already has. Test and prod Applications need a cluster Secret in namespace `argocd` before they can sync. On `sup-k8s-dkc01` today, the only registered cluster is `https://kubernetes.default.svc`. The Secret label is `argocd.argoproj.io/secret-type: cluster`. The `name` field is the cluster name and the `server` field is the API URL. The credential `config` is not in this repo.

| Cluster Secret `name` | `server` | Required for |
|---|---|---|
| `sup-k8s-tkc01` | `https://10.150.115.10:6443` | test workload, identity, secrets, and ingress |
| `sup-k8s-pkc01` | `https://10.150.110.10:6443` | prod workload, identity, secrets, and ingress |

Every Application and ApplicationSet is manual. None has `syncPolicy.automated`, and none has self-heal, until that is explicitly re-enabled. That includes `kvat-nkp-workload-clusters` (`sup-k8s-dkc01`, `sup-k8s-tkc01`, `sup-k8s-pkc01`), `kvat-nkp-identity`, `kvat-nkp-dex-client`, `kvat-nkp-argocd-sso`, `kvat-nkp-secrets`, `kvat-nkp-ingress-certs`, `kvat-nkp-day2`, `kvat-nkp-day2-catalog`, and `kvat-nkp-app-of-apps`. The pipeline on `main` is what syncs `kvat-nkp-day2-catalog`. `prune` is omitted on the workload set, so a sync cannot delete a cluster. `CreateNamespace=false` because the workload namespaces, `external-secrets`, and `cohesity-system` are objects in git, and NKP creates `kommander` and `kommander-default-workspace`.

Identity sync stays manual. Nathaniel Hale confirmed the LDAPS host `SUP-AP-PWVDC05.foodcity.com` on port 636. Port 636 is open from a node on dev, test, and prod. The generated Applications are `<cluster>-identity` (`sup-k8s-dkc01-identity`, `sup-k8s-tkc01-identity`, `sup-k8s-pkc01-identity`). Argo CD applies Connector `foodcity-ldap` from those Applications. The connector is enabled. `<cluster>-secrets` carries `ClusterSecretStore` `delinea` and ExternalSecrets `ldap-bind` and `ldap-ca` (Delinea 9138, 9139, and 9140). Do not sync `<cluster>-secrets` while those ExternalSecret property names are `REPLACE_ME`. Secrets `ldap-ca` and `ldap-bind-secret` already exist on each cluster and are not in git. The workload Applications are manual as well.

Sync the secrets Applications before the identity Applications. `argocd.argoproj.io/sync-wave` is `-1` on each secrets Application and `1` on each identity Application, so an app-of-apps sync creates the secrets Applications first. Inside `bases/secrets`, the `external-secrets` Namespace is wave `-2`, `ClusterSecretStore` `delinea` is wave `-1`, and ExternalSecrets `ldap-bind` and `ldap-ca` are wave `0`. The Dex connector is wave `1`. That last wave only orders objects inside the identity Application. It does not sync the secrets Application for you.

External Secrets Operator (`external-secrets.io/v1` CRDs) and the Delinea `secretserver` provider must already be installed on each cluster before `<cluster>-secrets` is synced. Sync `<cluster>-identity` only after Secrets `ldap-ca` and `ldap-bind-secret` exist in namespace `kommander` on that cluster. They do. The connector is `spec.enabled: true`. Argo CD is what applies that object.

Argo CD does not get its own LDAP connector. Each cluster logs in through its own Dex (`https://10.150.120.11/dex`, `https://10.150.115.11/dex`, and `https://10.150.110.11/dex`). `Client/kvat-argocd` registers that cluster's Argo CD as an OIDC client of the same Dex, and `argocd-cm` sets `oidc.config.issuer` to it. The Argo button and the cluster login are then the same Dex screen. Dev, test, and prod are all in `kvat-nkp-dex-client` and `kvat-nkp-argocd-sso`.

Dex puts the group `cn` in the token. kube-oidc-proxy prefixes `oidc:` before Kubernetes RBAC, so the cluster subjects stay `oidc:Nutanix_NKP_Admins`, `oidc:Nutanix_NKP_Devs`, and `oidc:Nutanix_NKP_ReadOnly`. Argo CD reads the token directly, so `argocd-rbac-cm` maps `Nutanix_NKP_Admins` to `role:admin`, `Nutanix_NKP_Devs` to `role:dev`, and `Nutanix_NKP_ReadOnly` to `role:readonly`. The dex controller names the OIDC client `dex-controller-kvat-argocd`, the same prefix it used for the two clients already on these clusters.

Secret `kvat-argocd-oidc` in `kommander` (key `client-secret`) and the same value on `argocd-secret` key `oidc.foodcity.clientSecret` are created out of band. They are not in git. Create both before syncing `<cluster>-dex-client`. Do not replace `argocd-secret`. Active Directory shows up on that shared screen only after `Connector/foodcity-ldap` is enabled.

Local user `spadmin` is an Argo CD admin on dev, test, and prod (`accounts.spadmin` and `g, spadmin, role:admin`). The password is the Prism `spadmin` password. It is stored only as a bcrypt hash on `argocd-secret` key `accounts.spadmin.password`.

`repoURL` and the AppProject `sourceRepos` entry come from one file, `argocd/git-repo.yaml`. Its value is `https://github.com/rich-p-ai/kvat.git` until the repo moves to the Food City GitHub org. The replacements in `argocd/kustomization.yaml` copy it into every Application, every ApplicationSet, and the AppProject. The literals in those files stay `REPLACE_ME_ORG/REPLACE_ME_REPO` so a hand apply is obvious; Argo CD renders the real URL. `targetRevision` is `main`, set in the same file. See `MOVE.md` for the cutover.

Argo CD reaches the repo with a GitHub App (created by Food City). The repo-creds Secret is created out of band in namespace `argocd`, with the private key from Delinea. `argocd/repo-creds-contract.yaml` records its shape with `REPLACE_ME` values. It is `config.kubernetes.io/local-config`, so it is not rendered or applied.

The ApplicationSet list generator uses `{{env}}`, `{{namespace}}`, `{{cluster}}`, and `{{server}}`. Argo CD v3.6.1 on `sup-k8s-dkc01` still defaults to fasttemplate, so `goTemplate` stays unset. If a later Argo CD requires Go templates, set `spec.goTemplate: true` and change the markers to `{{.env}}`, `{{.namespace}}`, `{{.cluster}}`, and `{{.server}}`.

## Order of operations

1. The three workload clusters already exist and were built self-managed. Argo CD's host is `sup-k8s-dkc01`. There is no separate management cluster.
2. Confirm break-glass login. The password stays out of git. `bases/identity/break-glass-contract.yaml` records the secret name and username `breakglass`.
3. `kvat-nkp-app-of-apps` is already installed on `sup-k8s-dkc01` and stays manual. `argocd/git-repo.yaml` is `https://github.com/rich-p-ai/kvat.git` until the Food City org exists (`MOVE.md`). Syncing the root Application updates the AppProject and creates the ApplicationSets. It does not sync the child Applications.
4. Diff the cluster skeleton against the running clusters before syncing `sup-k8s-dkc01`. It does not auto-sync and does not self-heal. `prune` is off. Do not sync it until the skeleton matches, or the sync can change the running dev cluster. Register the test and prod cluster Secrets before syncing `sup-k8s-tkc01` and `sup-k8s-pkc01`. Those Applications cannot land on dev: the AppProject does not allow their namespaces there.
5. Secrets `ldap-ca` and `ldap-bind-secret` already exist on each cluster. Do not sync `<cluster>-secrets` until the Delinea property names replace `REPLACE_ME`. That sync can overwrite the working bind secret and CA.
6. Sync `<cluster>-identity` by hand. That sync is Argo CD configuring LDAP: Connector `foodcity-ldap` with `spec.enabled: true`, plus the `oidc:` group bindings. LDAPS is `SUP-AP-PWVDC05.foodcity.com:636`.
7. On each cluster, create Secret `kvat-argocd-oidc` and add `oidc.foodcity.clientSecret` to `argocd-secret` before syncing `<cluster>-dex-client` and `<cluster>-argocd-sso`. Those two ApplicationSets are manual. This does not enable the LDAP connector.
8. Ingress addresses and API servers are already filled. `<cluster>-ingress-certs` installs the Food City Issuing CA02 certificate and points Traefik TLSStore `default` at it. Sync that Application by hand only after its Delinea secret id and property names replace `REPLACE_ME`, and only after `<cluster>-secrets` has a Ready `ClusterSecretStore`. Then replace `oidc.config.rootCA` in `<cluster>-argocd-sso` with that same CA bundle. Every app stays manual.

## Secrets

No Secret values are committed. Delinea ids are references:

| Kubernetes secret | Namespace | Delinea id | Used by |
|---|---|---|---|
| `ldap-bind-secret` | `kommander` | 9138 | Dex bind password, key `password` |
| `ldap-ca` | `kommander` | 9139 and 9140 | Dex LDAPS root CA. Food City PKI, not Quantum. |
| `prism-credentials-sup-k8s-dkc01`, `prism-credentials-sup-k8s-tkc01`, `prism-credentials-sup-k8s-pkc01` | `kvat-dev`, `kvat-test`, `kvat-prod` | `REPLACE_ME` | NutanixCluster Prism Central credentials |
| `delinea-eso-bootstrap` | `external-secrets` | 9135 | ClusterSecretStore password only, key `password`, created out of band from Delinea 9135. Username is `REPLACE_ME`. |
| (documented only) | `kommander` | 9136 | Break-glass account, from Nathaniel Hale on 2026-11-11. No ExternalSecret. |
| `kvat-argocd-oidc` | `kommander` | none | Dex Client `kvat-argocd`, key `client-secret`. Same value as the Argo CD key below. Dev, test, and prod. |
| `argocd-secret` | `argocd` | none | Existing Secret. Add key `oidc.foodcity.clientSecret` only. Do not replace the Secret. |

9138 is the LDAP bind account. It is not the Prism credential.

`ExternalSecret` `ldap-ca` in namespace `kommander` pulls Delinea secrets 9139 and 9140 through `ClusterSecretStore` `delinea` and writes both PEMs into Secret `ldap-ca`, key `ca.crt`. `Connector` `foodcity-ldap` points `spec.ldap.rootCASecretRef.name` at that Secret. The connector is `spec.enabled: true`, and the identity Application is what keeps it that way. Nathaniel Hale's email on 2026-11-10 gave only the vault links, with no PEM text:

- https://foodcity.delinea.app/view/vault/secrets/9139/general
- https://foodcity.delinea.app/view/vault/secrets/9140/general

Those are the PKI certificates Food City uses for LDAPS. The Delinea property name on each secret is `REPLACE_ME`. The links are the UI paths, so `ClusterSecretStore` `serverURL` is still `REPLACE_ME`.

`ClusterSecretStore` `delinea` authenticates with the Food City Delinea service account in Delinea secret 9135 (`https://foodcity.delinea.app/view/vault/secrets/9135/general`). Nathaniel Hale named that secret on 2026-11-11 as the replacement for `ven_richard.sawyers`. He did not name the username, so `spec.provider.secretserver.username.value` is `REPLACE_ME`. The password is not in git. It stays in Secret `delinea-eso-bootstrap` in namespace `external-secrets`, key `password`, created out of band from 9135. There is no ExternalSecret for 9135, because the store cannot fetch its own bootstrap credential.

The active backend is External Secrets Operator (`ClusterSecretStore` `delinea`, provider `secretserver`). A Delinea Kubernetes operator is under evaluation. `bases/secrets/backends/delinea-operator/` holds a ConfigMap seam and no invented CRDs. Operator installation is a TODO. Do not add a HelmRelease for it. The name contract in `bases/secrets/contract/secret-name-contract.yaml` stays stable across that choice.

## Values taken from the engagement

These are the shared engagement values. Cluster names, VIPs, and subnet details are in the table above and in the network table below. Confirm each before sync.

| Value | Where it is set |
|---|---|
| Prism Central `10.0.7.40:9440` | `NutanixCluster.spec.prismCentral` |
| Prism Element cluster `NTX-Production` | both `NutanixMachineTemplate` objects, `spec.template.spec.cluster.name` |
| LDAPS port 636 | Dex connector host suffix |
| Domain controllers | Primary `SUP-AP-PWVDC05.foodcity.com` (`10.1.4.118`) is Dex `spec.ldap.host` on port 636. Secondary `SUP-AP-PWVDC04.foodcity.com` (`10.1.4.116`). Tertiary `SUP-AP-PWVDC12.foodcity.com` (`10.1.4.108`). Port 636 is open from a node on dev, test, and prod. The certificate issuer is Food City Issuing CA02. |
| Group `Nutanix_NKP_Admins` to admin | `ClusterRoleBinding` `kvat-nkp-admins`, subject `oidc:Nutanix_NKP_Admins`, role `cluster-admin` |
| Group `Nutanix_NKP_Devs` to edit | `ClusterRoleBinding` `kvat-nkp-devs`, subject `oidc:Nutanix_NKP_Devs`, role `edit` |
| Group `Nutanix_NKP_ReadOnly` to read-only | `ClusterRole` `kvat-nkp-readonly` and its binding, subject `oidc:Nutanix_NKP_ReadOnly` |
| Same groups in Argo CD | `argocd-rbac-cm` maps `Nutanix_NKP_Admins` to `role:admin`, `Nutanix_NKP_Devs` to `role:dev`, and `Nutanix_NKP_ReadOnly` to `role:readonly`. No `oidc:` prefix. |
| Group base DN | `OU=SECURITY_GRP,OU=Groups,OU=Accounts,DC=foodcity,DC=com` on Dex `groupSearch.baseDN`. Confirmed in the directory and in Nathaniel Hale's 2026-11-11 "corrected info". |
| AD user search base DN | `OU=Accounts,DC=foodcity,DC=com`. Vendor Accounts and Corporate Accounts are both under this OU. The Information Services OU does not contain the vendor accounts in `Nutanix_NKP_Admins`. |
| Delinea ids 9138, 9139, 9140 | ExternalSecret remote refs. 9135 is the ESO bootstrap service account, created out of band. 9136 is the break-glass account, documented only. |
| Delinea account username | `REPLACE_ME` on `ClusterSecretStore/delinea`. The service account is Delinea 9135, named by Nathaniel Hale on 2026-11-11 as the replacement for `ven_richard.sawyers`. The username was not in that email. Password stays in `delinea-eso-bootstrap`. |
| NKP bundles used to build test and prod | `nkp-v2.19.0` in `Build-TestCluster.ps1` and `Build-ProdCluster.ps1` |
| NKP target release still on the Cluster annotation | `2.19.1` at `kvat.foodcity.com/nkp-target-release`. Not confirmed against the 2.19.0 bundles. |
| Prism local user on the build scripts | `spadmin`. The password is outside git. No Delinea id was given for it. |

The read-only role grants get, list, and watch on a fixed set of API groups. It does not grant access to Secrets. Kommander VirtualGroup objects are not in this repo; the 2.19.1 schema was not confirmed. The `oidc:` prefix is required for Dex groups.

Recorded from the running builds: Prism `insecure: true` (`--insecure` on `nkp create`, and `NutanixCluster.spec.prismCentral.insecure`), boot type `uefi` on both machine templates, Kubernetes API port 6443, kubelet and controller-manager `cloud-provider: external`, control-plane rollout `maxSurge: 1`, LDAP connector `enabled: true`. No GPU devices are declared. Pod CIDR `192.168.0.0/16` and service CIDR `10.96.0.0/12` are set on the Cluster objects. The build scripts do not pass those two CIDRs, so they are not confirmed measurements.

## Placeholders and open items

Search the tree for `REPLACE_ME` and `TODO`.

| Item | Current value |
|---|---|
| Argo CD installation | TODO, no HelmRelease |
| Argo CD host | `sup-k8s-dkc01`. Dev Applications use `https://kubernetes.default.svc`. Test and prod use their API servers and still need cluster Secrets. |
| Git repo URL | `https://github.com/rich-p-ai/kvat.git` in `argocd/git-repo.yaml` until the Food City org exists. See `MOVE.md`. |
| Argo CD GitHub App repo credential | `githubAppID`, `githubAppInstallationID`, private key, and its Delinea id are `REPLACE_ME` in `argocd/repo-creds-contract.yaml`. Secret created out of band. |
| Kubernetes version | `v1.36.2` on control plane and workers |
| Control-plane replica count and worker replica count | 3 and 4 |
| vCPU sockets, vCPUs per socket, memory, system disk | control plane 4 x 1, 16Gi, 80Gi; workers 8 x 1, 32Gi, 80Gi |
| Prism image name | `nkp-ubuntu-24.04-1.36.2-20261106210532` |
| AHV subnet name | `k8s-dev`, `k8s-test`, `k8s-prod` |
| Pod CIDR and service CIDR | `192.168.0.0/16` and `10.96.0.0/12` |
| Control-plane endpoint IP | dev `10.150.120.10`, test `10.150.115.10`, prod `10.150.110.10` |
| External control-plane endpoint | `https://<endpoint>:6443` |
| MetalLB / service load-balancer range | `.11-.12` on each environment prefix |
| CSI storage container | `k8s-volumes` |
| Prism Central TLS trust bundle | unset; no Delinea id was given |
| Prism credential Delinea id and field names | `REPLACE_ME`. Nathaniel Hale asked what this credential is for on 2026-11-11, so the id was not provided. |
| CAPX credentials JSON document | template only; confirm against the provider in NKP 2.19.1 |
| LDAP host FQDN or VIP | `SUP-AP-PWVDC05.foodcity.com:636`. Dex takes one host, so the primary is used. Secondary `SUP-AP-PWVDC04.foodcity.com`. Tertiary `SUP-AP-PWVDC12` (`foodcity.com`). Port 636 is open from a node on dev, test, and prod. |
| LDAP bind DN | `ven_richard.sawyers@foodcity.com`. Temporary, matching Secret `ldap-bind-secret` on the clusters. Nathaniel Hale's 2026-11-11 path `foodcity.com/Accounts/Service Accounts/LDAP/NKP_LDAP` infers `CN=NKP_LDAP,OU=LDAP,OU=Service Accounts,OU=Accounts,DC=foodcity,DC=com`. Switch to that DN only when the Secret holds the Delinea 9138 password. |
| LDAP user search base DN | `OU=Accounts,DC=foodcity,DC=com` on Dex `userSearch.baseDN`. The Information Services OU does not contain the vendor accounts in `Nutanix_NKP_Admins`. |
| LDAP group search base DN | `OU=SECURITY_GRP,OU=Groups,OU=Accounts,DC=foodcity,DC=com`. Confirmed. Groups: `Nutanix_NKP_Admins`, `Nutanix_NKP_Devs`, `Nutanix_NKP_ReadOnly`, and `Nutanix_NKP_API` under `OU=VMWare`. |
| Delinea property names for secrets 9138, 9139, 9140 | `REPLACE_ME`. 9139 and 9140 are the Food City LDAPS PKI certs. The property that holds the PEM was not in the 2026-11-10 email. |
| Dex CA key inside `ldap-ca` | `ca.crt`, confirm. The connector references the Secret by name only. |
| Delinea server URL | `REPLACE_ME`. The vault UI host in the CA links is `foodcity.delinea.app`. |
| Delinea ESO bootstrap password | Secret `delinea-eso-bootstrap` key `password`, created out of band from Delinea 9135 (`https://foodcity.delinea.app/view/vault/secrets/9135/general`). Username is `REPLACE_ME`; it was not named in the 2026-11-11 email. |
| Delinea operator versus External Secrets | ClusterApp `external-secrets-2.7.0` in `bases/day2/catalog`. Kommander installs the chart. |
| Break-glass secret name and username | `breakglass` / `breakglass`. Delinea 9136 is the "Secret for Break Glass Account" (`https://foodcity.delinea.app/view/vault/secrets/9136/general`), from Nathaniel Hale on 2026-11-11. Documented only; no ExternalSecret. |
| Argo CD OIDC client id | `dex-controller-kvat-argocd`. Dex controller prefix plus Client name `kvat-argocd`. |
| Argo CD OIDC client secret | Secret `kvat-argocd-oidc` key `client-secret`, and `argocd-secret` key `oidc.foodcity.clientSecret`. Out of band. Dev, test, and prod. |
| Prod Argo CD | `https://10.150.110.12`, v3.6.1, LoadBalancer `10.150.110.12`. Images live in the prod air-gap registry. Dex issuer `https://10.150.110.11/dex`. |
| NKPCluster CRD, including workspace namespace | confirm on 2.19.1; today it shares `kvat-<env>` |
| Kubeconfig secret | git says `<cluster>-kubeconfig`. Jump-host file is `/home/administrator/clusters/<cluster>.conf`. The Secret NKP created inside the cluster was not recorded. |
| Ingress namespace, address, certificate | `kommander`, MetalLB `.11`, Secret `<cluster>-ingress` from Delinea, Traefik TLSStore `default`. Issuer is Food City Issuing CA02. `kommander-ca` stays for certificates NKP still signs. |
| Ingress Application destination API server | each cluster API on port 6443, allowed by the AppProject |
| AD attributes (`sAMAccountName`, `userPrincipalName`, `member`) | NKP's documented AD pattern; confirm with Food City. Nested groups are not configured |
| Boot type | `uefi` on both NutanixMachineTemplate objects |
| Nutanix Files, projects, categories | unset |

The 2026-11-10 group base DN repeated `OU=Accounts`. Nathaniel Hale's 2026-11-11 reply gave the corrected DN `OU=SECURITY_GRP,OU=Groups,OU=Accounts,DC=foodcity,DC=com`.

VLAN-to-environment mapping is applied from the running clusters: 520 `k8s-dev`, 515 `k8s-test`, and 510 `k8s-prod`, all on Prism Element `NTX-Production`. Do not copy VLAN 505, 154, or 525 from the NAI spec into these clusters.

### Network values recorded by the build scripts

These are `nkp create` and AHV IPAM inputs. They are not all fields on the Cluster API objects. Gateways `.1`, `.2`, and `.3` are Palo Alto addresses and are not assigned to VMs or to Kubernetes. The gateway in use is `.2`.

| | dev `sup-k8s-dkc01` | test `sup-k8s-tkc01` | prod `sup-k8s-pkc01` |
|---|---|---|---|
| Source | `Test-DevCluster.ps1` | `Build-TestCluster.ps1` | `Build-ProdCluster.ps1` |
| Subnet name | `k8s-dev` | `k8s-test` | `k8s-prod` |
| VLAN | 520 | 515 | 510 |
| Subnet UUID | not recorded | `317952a8-e156-4edf-ae9f-7071d2cbb41f` | `8dbb2a92-fc8c-48a5-9632-a47453bc3889` |
| Subnet address | `10.150.120.2/23` in `test` | `10.150.114.0/23` | `10.150.110.0/23` |
| Gateway | `10.150.120.2` | `10.150.115.2` | `10.150.110.2` |
| API VIP | `10.150.120.10` | `10.150.115.10` | `10.150.110.10` |
| MetalLB | `10.150.120.11-10.150.120.12` | `10.150.115.11-10.150.115.12` | `10.150.110.11-10.150.110.12` |
| Bastion | `10.150.120.14` | `10.150.115.14` `SUP-NS-PLVTBST01` | `10.150.110.14` `SUP-NS-PLVPBST01` |
| DHCP server | not recorded | `10.150.115.254` | `10.150.110.254` |
| DHCP pool | not recorded | `10.150.115.20-10.150.115.249` | `10.150.110.20-10.150.110.249` |
| DNS | not recorded | `10.1.4.116`, `10.1.4.118` | `10.1.4.116`, `10.1.4.118` |

The machine templates select the subnet by name, which is what `nkp create` receives (`--control-plane-subnets` and `--worker-subnets`). The test and prod scripts pin IPAM updates to the subnet UUID so the ComputePLT subnet of the same name is left alone. Dev has no subnet UUID in this repo. The dev bastion hostname is not recorded.

## Validation

Rendered with Kustomize v5.6.0. No cluster was contacted.

```bash
kustomize build overlays/dev
kustomize build overlays/test
kustomize build overlays/prod
kustomize build overlays/dev/ingress
kustomize build overlays/test/ingress
kustomize build overlays/prod/ingress
kustomize build bases
kustomize build bases/cluster
kustomize build bases/identity
kustomize build bases/secrets
kustomize build bases/secrets/contract
kustomize build bases/secrets/backends
kustomize build bases/secrets/backends/external-secrets
kustomize build bases/secrets/backends/delinea-operator
kustomize build bases/ingress-certs
kustomize build bases/day2/cohesity
kustomize build bases/day2/catalog
kustomize build overlays
kustomize build argocd
kustomize build overlays/dev/dex-client
kustomize build overlays/test/dex-client
kustomize build overlays/dev/argocd-sso
kustomize build overlays/test/argocd-sso
kustomize build overlays/prod/dex-client
kustomize build overlays/prod/argocd-sso
kustomize build bases/argocd-sso
kustomize build .
```

Each command exited 0. `overlays/dev`, `overlays/test`, and `overlays/prod` differ by the environment name and the running cluster name. The dev, test, and prod SSO paths are built on their own. Each emits ConfigMap `argocd-cm` in namespace `argocd`, so they cannot sit in the root render together. The ingress paths are built on their own for the same reason: each emits Traefik TLSStore `default` in namespace `kommander`. The root render contains no `HelmRelease`, no `stringData`, and no Secret object. The cluster-name ConfigMap in each env component is `config.kubernetes.io/local-config` and is not part of the render.
