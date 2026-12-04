# Target Architecture Definition

KVAT Food City, Pulaski (PLV). Nutanix Kubernetes Platform.

| | |
|---|---|
| Status | Accepted target for the three running clusters |
| Date | 4 December 2026 |
| Source of truth | This repository. `argocd/git-repo.yaml` is the only Git URL. |
| Companion | `As-Built.md` records what is already running and what is still open |
| Out of scope | `NKP-NAI-Cluster-Build-Spec.md` and `NKP-Cluster-Inspection.md` (29 October 2026). Those describe a management cluster and Nutanix Enterprise AI that were not built. Do not copy VLAN 505, 154, or 525 from that spec into these clusters. |

## Executive summary

Three self-managed NKP clusters run on Prism Element `NTX-Production`, one each for dev, test, and prod. There is no separate management cluster and no GPU or NAI pool. Each cluster is its own Cluster API management plane.

Git is the source of truth. Argo CD 3.6.1 already running on `sup-k8s-dkc01` is the only GitOps controller. It renders Kustomize and applies the same package shape to dev (in-cluster), test, and prod (remote API servers). Every Application stays manual sync until automation is explicitly re-enabled. This repository does not install Argo CD and does not add a Helm chart or a HelmRelease.

Identity is Food City Active Directory through the Dex LDAP connector on each cluster. Argo CD on that cluster is an OIDC client of the same Dex. The same three groups are admins, editors, and read-only on the cluster and in Argo CD. A local break-glass admin remains. Secrets are referenced from Delinea Secret Server through External Secrets Operator. Secret values are not in Git.

The day-2 catalog is the NKP ClusterApp set already installed on each cluster. Cohesity is a registration account only. Helios deploys backup software after the cluster is registered, and only after the existing Velero install on dev is resolved.

## Architecture

```mermaid
flowchart TB
  subgraph git [Git]
    Repo["kvat on main"]
  end
  subgraph devc [sup-k8s-dkc01 dev]
    Argo["Argo CD 3.6.1"]
    DexD["Dex"]
  end
  subgraph testc [sup-k8s-tkc01 test]
    DexT["Dex"]
    ArgoT["Argo CD UI only"]
  end
  subgraph prodc [sup-k8s-pkc01 prod]
    DexP["Dex"]
    ArgoP["Argo CD UI only"]
  end
  AD["Active Directory LDAPS"]
  Del["Delinea Secret Server"]
  PC["Prism Central 10.0.7.40"]
  PE["Prism Element NTX-Production"]
  Helios["Cohesity Helios"]

  Repo --> Argo
  Argo --> devc
  Argo --> testc
  Argo --> prodc
  AD --> DexD
  AD --> DexT
  AD --> DexP
  DexD --> Argo
  DexT --> ArgoT
  DexP --> ArgoP
  Del --> devc
  Del --> testc
  Del --> prodc
  PC --> PE
  PE --> devc
  PE --> testc
  PE --> prodc
  Helios -.-> devc
  Helios -.-> testc
  Helios -.-> prodc
```

## Platform

| Environment | Cluster | Namespace | API | Dashboard | Argo CD | Dex issuer |
|---|---|---|---|---|---|---|
| dev | `sup-k8s-dkc01` | `kvat-dev` | `https://10.150.120.10:6443` | `https://10.150.120.11/dkp/kommander/dashboard` | `https://10.150.120.11/argocd` | `https://10.150.120.11/dex` |
| test | `sup-k8s-tkc01` | `kvat-test` | `https://10.150.115.10:6443` | `https://10.150.115.11/dkp/kommander/dashboard` | `https://10.150.115.12` | `https://10.150.115.11/dex` |
| prod | `sup-k8s-pkc01` | `kvat-prod` | `https://10.150.110.10:6443` | `https://10.150.110.11/dkp/kommander/dashboard` | `https://10.150.110.12` | `https://10.150.110.11/dex` |

Dev Argo CD destinations use `https://kubernetes.default.svc`. Test and prod destinations use the API URLs above. `kvat-test` and `kvat-prod` are not allowed on the dev API, so a sync cannot create those Cluster API objects on dev.

Each cluster is the same shape:

| Pool | Count | vCPU | Memory | Disk | Image | Boot |
|---|---|---|---|---|---|---|
| Control plane | 3 | 4 | 16 GiB | 80 GiB | `nkp-ubuntu-24.04-1.36.2-20261106210532` | UEFI |
| Workers | 4 | 8 | 32 GiB | 80 GiB | same image | UEFI |

Kubernetes version on both pools is `v1.36.2`. Kubelet and controller-manager use `cloud-provider: external`. Control-plane rollout is `maxSurge: 1`. CSI storage container is `k8s-volumes`. No GPU devices.

Per cluster that is 7 virtual machines, 44 vCPU, 176 GiB memory, and 560 GiB of system disk. Three clusters are 21 virtual machines, 132 vCPU, 528 GiB memory, and 1,680 GiB of system disk. That total does not include the jump host, bastions, images, or snapshots.

Pod CIDR `192.168.0.0/16` and service CIDR `10.96.0.0/12` are the values on the Cluster objects. The build scripts do not pass them. Treat them as the declared network until a live object confirms them.

### NKP release

Test and prod were built from the NKP 2.19.0 air-gap bundles. The Cluster annotation `kvat.foodcity.com/nkp-target-release` is still `2.19.1`. The target release is not chosen. Do not sync `overlays/<env>` until the skeleton has been diffed against the YAML of the running cluster and the annotation matches the release that is actually installed.

### Prism

| Setting | Value |
|---|---|
| Prism Central | `10.0.7.40:9440` |
| Prism Element | `NTX-Production` |
| Credential | Secret `prism-credentials-<cluster>` in `kvat-<env>` |
| TLS | Running clusters were created with `insecure: true` |

The target is a Prism Central trust bundle in the NutanixCluster, with `insecure: false`, once Food City supplies the bundle and a Delinea id. Until that bundle exists, the as-built `insecure: true` stands. The Prism credential is not Delinea secret 9138. That id is the LDAP bind account. The Prism Delinea id is still unknown.

## Network

Gateways `.1`, `.2`, and `.3` are Palo Alto addresses. The gateway in use is `.2`. Those three addresses are not assigned to virtual machines or to Kubernetes.

| | dev | test | prod |
|---|---|---|---|
| Subnet | `k8s-dev` | `k8s-test` | `k8s-prod` |
| VLAN | 520 | 515 | 510 |
| Subnet address | recorded as `10.150.120.2/23` | `10.150.114.0/23` | `10.150.110.0/23` |
| Subnet UUID | not recorded | `317952a8-e156-4edf-ae9f-7071d2cbb41f` | `8dbb2a92-fc8c-48a5-9632-a47453bc3889` |
| Gateway | `10.150.120.2` | `10.150.115.2` | `10.150.110.2` |
| API VIP | `10.150.120.10` | `10.150.115.10` | `10.150.110.10` |
| MetalLB | `10.150.120.11-10.150.120.12` | `10.150.115.11-10.150.115.12` | `10.150.110.11-10.150.110.12` |
| Bastion | `10.150.120.14` | `10.150.115.14` `SUP-NS-PLVTBST01` | `10.150.110.14` `SUP-NS-PLVPBST01` |
| DHCP server | not recorded | `10.150.115.254` | `10.150.110.254` |
| DHCP pool | not recorded | `10.150.115.20-10.150.115.249` | `10.150.110.20-10.150.110.249` |
| DNS | not recorded | `10.1.4.116`, `10.1.4.118` | `10.1.4.116`, `10.1.4.118` |

Machine templates select the subnet by name. Test and prod IPAM updates are pinned to the subnet UUID so the ComputePLT subnet of the same name is left alone. ComputePLT is not a target. Prod address `10.150.110.250` stays free for the Kemp load master. The second half of each `/23` (`10.150.111.0/24`, and the matching upper half on test and dev) is not used for these clusters.

Jump host for the build and for `Test-DevCluster.ps1` is `administrator@10.150.101.160` (SUP-NS-PLVUBJ01 on VLAN 150). Kubeconfig on that host is `/home/administrator/clusters/<cluster>.conf`. The in-cluster Secret name in Git is `<cluster>-kubeconfig`.

MetalLB `.11` is the Kommander and Dex address. MetalLB `.12` is Argo CD on test and prod. On dev, Argo CD is served on `.11` at path `/argocd`.

## Identity and access

One directory connection per cluster: Dex Connector `foodcity-ldap` in namespace `kommander`, type `ldap`, `spec.enabled: true`.

| Setting | Target |
|---|---|
| Host | `SUP-AP-PWVDC05.foodcity.com:636` |
| Secondary, tertiary | `SUP-AP-PWVDC04.foodcity.com` (`10.1.4.116`), `SUP-AP-PWVDC12.foodcity.com` (`10.1.4.108`). Dex takes one host, so they are not configured. |
| TLS | LDAPS. `insecureNoSSL: false`, `insecureSkipVerify: false`, `startTLS: false`. CA in Secret `ldap-ca`. |
| User search | `OU=Accounts,DC=foodcity,DC=com`, filter `(objectClass=person)`, username `sAMAccountName` |
| Group search | `OU=SECURITY_GRP,OU=Groups,OU=Accounts,DC=foodcity,DC=com`, filter `(objectClass=group)`, name `cn`, matcher `member` |
| Bind | Service account from Delinea 9138. Inferred DN `CN=NKP_LDAP,OU=LDAP,OU=Service Accounts,OU=Accounts,DC=foodcity,DC=com`. The DN is inferred from the vault path and is not confirmed. |

The clusters currently bind as `ven_richard.sawyers@foodcity.com` because that is what Secret `ldap-bind-secret` holds. The target bind is Delinea 9138. Switch the DN only when that Secret holds the 9138 password.

Dex puts the group `cn` in the token. kube-oidc-proxy prefixes `oidc:` before Kubernetes RBAC. Argo CD reads the token with no prefix.

| Group | Kubernetes | Argo CD |
|---|---|---|
| `Nutanix_NKP_Admins` | `oidc:Nutanix_NKP_Admins` → `cluster-admin` | `role:admin` |
| `Nutanix_NKP_Devs` | `oidc:Nutanix_NKP_Devs` → `edit` | `role:dev` (applications, logs, project get) |
| `Nutanix_NKP_ReadOnly` | `oidc:Nutanix_NKP_ReadOnly` → `kvat-nkp-readonly` | `role:readonly` |

`kvat-nkp-readonly` is get, list, and watch on a fixed set of API groups. It does not grant access to Secrets. `policy.default` in `argocd-rbac-cm` is empty, so an account in none of these groups gets nothing. Nested groups are not configured. `Nutanix_NKP_API` exists in the directory under `OU=VMWare` and has no binding in this repo. Kommander VirtualGroup objects are not in this repo. The 2.19.1 schema was not confirmed.

Local accounts, passwords outside Git:

| Account | Where | Role |
|---|---|---|
| `breakglass` | Dex on each cluster. Delinea 9136, documented only, no ExternalSecret. | Emergency cluster admin |
| `spadmin` | Argo CD local user on each cluster. Bcrypt hash on `argocd-secret`. | `role:admin`. Same password as the Prism local user `spadmin`. |
| Argo CD `admin` | Built-in. Outside the RBAC policy above. | Break-glass for Argo CD |

Argo CD does not get its own LDAP connector. Client `kvat-argocd` registers that cluster's Argo CD as an OIDC client of its Dex. The dex controller names the client `dex-controller-kvat-argocd`. Secret `kvat-argocd-oidc` in `kommander` and key `oidc.foodcity.clientSecret` on the existing `argocd-secret` hold the same client secret. Create both out of band. Do not replace `argocd-secret`.

## Secrets

No Secret values are committed. The active backend is External Secrets Operator, ClusterApp `external-secrets-2.7.0`, provider `secretserver`, `ClusterSecretStore` `delinea`. A Delinea Kubernetes operator remains under evaluation. `bases/secrets/backends/delinea-operator/` is a seam with no invented CRDs. The name contract in `bases/secrets/contract/secret-name-contract.yaml` stays stable across that choice.

| Kubernetes secret | Namespace | Delinea id | Consumer |
|---|---|---|---|
| `ldap-bind-secret` | `kommander` | 9138 | Dex bind password, key `password` |
| `ldap-ca` | `kommander` | 9139 and 9140 | LDAPS CA, key `ca.crt`. Food City PKI, issuer Food City Issuing CA02. |
| `delinea-eso-bootstrap` | `external-secrets` | 9135 | Store password, key `password`, created out of band. Username still unknown. |
| `prism-credentials-<cluster>` | `kvat-<env>` | unknown | NutanixCluster Prism Central credential |
| `breakglass` | `kommander` | 9136 | Documented only |
| `<cluster>-ingress` | `kommander` | unknown | Traefik TLSStore `default`. Food City Issuing CA02. SAN is the MetalLB `.11` address. |
| `kvat-argocd-oidc` | `kommander` | none | Dex client secret |
| `argocd-secret` | `argocd` | none | Existing Secret. Add `oidc.foodcity.clientSecret` and the `spadmin` bcrypt keys only. |

There is no ExternalSecret for 9135. The store cannot fetch its own bootstrap credential. `ClusterSecretStore` `serverURL` and the property names on 9138, 9139, and 9140 stay unset until Food City names them. Do not guess property names. Do not sync `<cluster>-secrets` while those names are `REPLACE_ME`. That sync can overwrite the working bind secret and CA.

Sync order when the names are real:

1. `<cluster>-secrets` (wave `-1`). Inside the package, Namespace `external-secrets` is wave `-2`, the store is wave `-1`, and the ExternalSecrets are wave `0`.
2. `<cluster>-identity` (wave `1`).
3. `<cluster>-dex-client` and `<cluster>-argocd-sso`, after the OIDC client secret exists.
4. `<cluster>-ingress-certs`, after the store is Ready and the ingress Delinea id is real. Then replace `oidc.config.rootCA` in `<cluster>-argocd-sso` with the Food City Issuing CA02 bundle. `kommander-ca` remains for certificates NKP still signs.

## GitOps

| Object | What it applies | Destination |
|---|---|---|
| `kvat-nkp-app-of-apps` | `argocd/` | in-cluster `argocd` on dev |
| `kvat-nkp-workload-clusters` | `overlays/<env>` | `kvat-dev`, `kvat-test`, `kvat-prod` on each cluster's API |
| `kvat-nkp-secrets` | `bases/secrets` | `external-secrets` |
| `kvat-nkp-identity` | `bases/identity` | `kommander` |
| `kvat-nkp-dex-client` | `overlays/<env>/dex-client` | `kommander` |
| `kvat-nkp-argocd-sso` | `overlays/<env>/argocd-sso` | `argocd` |
| `kvat-nkp-ingress-certs` | `overlays/<env>/ingress` | `kommander` |
| `kvat-nkp-day2` | `bases/day2/cohesity` | `cohesity-system` |
| `kvat-nkp-day2-catalog` | `bases/day2/catalog` | `kommander-default-workspace` |
| `sup-k8s-dkc01-hello` | `apps/hello` | `kvat-hello` on dev only |

AppProject `kvat-nkp` allows those namespaces on the in-cluster API and on the test and prod APIs. `CreateNamespace=false`. Workload Applications omit `prune`, so a sync cannot delete a cluster. No Application has `syncPolicy.automated` or self-heal.

`argocd/git-repo.yaml` supplies `repoURL` and `targetRevision`. Until the Food City GitHub org exists, the URL is `https://github.com/rich-p-ai/kvat.git` and the revision is `main`. The cutover is `MOVE.md`: private repo in the Food City org, GitHub App credential created out of band from Delinea, branch protection on `main`, then archive the personal repo. Literals in the Application files stay `REPLACE_ME_ORG/REPLACE_ME_REPO` so a hand apply is obvious. Argo CD renders the URL from `git-repo.yaml`.

Argo CD 3.6.1 on dev uses fasttemplate. `goTemplate` stays unset. If a later Argo CD requires Go templates, set `spec.goTemplate: true` and change markers to `{{.env}}`, `{{.namespace}}`, `{{.cluster}}`, and `{{.server}}`.

Test and prod need a cluster Secret in namespace `argocd` on dev before their Applications can sync. Label `argocd.argoproj.io/secret-type: cluster`. The `name` is the cluster name and the `server` is the API URL. The credential `config` is not in this repo.

| Cluster Secret `name` | `server` |
|---|---|
| `sup-k8s-tkc01` | `https://10.150.115.10:6443` |
| `sup-k8s-pkc01` | `https://10.150.110.10:6443` |

`.github/workflows/kvat.yaml` renders every package on pull request and on push to `main`. A push to `main` then syncs `kvat-nkp-app-of-apps` and the three day-2 catalog Applications. It does not sync workload, identity, secrets, ingress, or Cohesity.

The workload overlay is a skeleton. Diff it against the running Cluster API objects before the first sync of `sup-k8s-dkc01`, `sup-k8s-tkc01`, or `sup-k8s-pkc01`. The CLI flag that prints the YAML is version-specific and was not confirmed.

`apps/hello` is a dev-only probe at `https://10.150.120.11/hello` on IngressClass `kommander-traefik`. It is not a production workload pattern to copy onto test or prod.

## Day-2 catalog

Kommander installs the chart. This repo adopts the existing AppDeployment. The list is the same on every cluster. Namespace `kommander-default-workspace`.

| AppDeployment | ClusterApp |
|---|---|
| `cert-manager` | `cert-manager-1.20.3` |
| `external-secrets` | `external-secrets-2.7.0` |
| `gatekeeper` | `gatekeeper-3.23.0` |
| `gateway-api-crds` | `gateway-api-crds-1.11.2` |
| `karma-traefik` | `karma-traefik-0.0.5` |
| `kommander-flux` | `kommander-flux-2.8.5` |
| `prometheus-thanos-traefik` | `prometheus-thanos-traefik-0.0.5` |
| `reloader` | `reloader-2.2.14` |
| `traefik` | `traefik-39.0.7` |

The External Secrets install in namespace `kommander` has per-cluster overrides and stays with Kommander. The catalog copy is the one Delinea documents for Secret Server.

## Backup

`kvat-nkp-day2` creates namespace `cohesity-system`, ServiceAccount `cohesity`, ClusterRoleBinding `cohesity-admin` to `cluster-admin`, and Secret `cohesity-token`. The token is not in Git. Register each cluster in Helios with the API address and that token. Helios then deploys Velero and the datamover. Image pulls are allowed because the clusters are no longer air-gapped.

The NKP catalog has no Cohesity ClusterApp, and Cohesity does not publish `netbackupkops-helm-chart`. This repo does not invent one.

Dev already runs catalog Velero 12.0.0. Registering dev while that release is present puts two Velero installs on one cluster. Resolve that before registering dev. Test and prod have no such recorded conflict.

The `cluster-admin` binding is the registration requirement recorded for Helios. It is a standing privileged account. Keep the token in Delinea, rotate it on registration, and do not commit it.

## Ingress certificates

Traefik TLSStore `default` in `kommander` serves Secret `<cluster>-ingress` for routes that do not name their own secret. The certificate is issued by Food City Issuing CA02. Keys are `tls.crt` (leaf plus intermediate), `tls.key`, and `ca.crt` (Issuing CA02 and the Food City root). The SAN is the MetalLB `.11` address. Apply the store only after the Secret exists. An empty secret replaces the current certificate.

## Decisions

| Topic | Target |
|---|---|
| Topology | Three self-managed clusters. No management cluster. No NAI. No GPU. |
| Provider | Nutanix, Prism Element `NTX-Production`, Cluster API, NKP/Kommander. |
| GitOps controller | Argo CD on `sup-k8s-dkc01` only. Test and prod Argo CD are the local UI, not a second controller. |
| Packaging | Kustomize. No HelmRelease from this repo. |
| Sync | Manual, no self-heal, no prune on workload clusters. |
| Directory | One Dex LDAP connector per cluster. Argo CD is an OIDC client of that Dex. |
| Secrets backend | External Secrets Operator `2.7.0` and Delinea Secret Server. Operator install is not the target. |
| Backup | Helios registration. Catalog Cohesity chart is not the target. |
| Repository | Food City GitHub org when it exists. Interim URL is `rich-p-ai/kvat`. |
| Air gap | Clusters were built air-gapped and are not air-gapped now. Image pulls are not limited to the in-cluster registry. |

## Work required to reach the target

1. Pin the NKP release. Diff `overlays/<env>` against the running Cluster API objects. Sync a workload Application only after that diff is empty or the delta is understood. `prune` stays off.
2. Register Argo CD cluster Secrets for `sup-k8s-tkc01` and `sup-k8s-pkc01` on dev.
3. Replace every `REPLACE_ME` Delinea property name, the store URL, the store username, the Prism credential id, and the ingress certificate id. Then sync secrets, identity, dex-client, argocd-sso, and ingress-certs in that order.
4. Move the bind account from the personal UPN to Delinea 9138 after the Secret holds that password and the DN is confirmed.
5. Move the Git remote to the Food City org per `MOVE.md` and point Argo CD at the GitHub App credential.
6. Resolve catalog Velero on dev before Cohesity registration.
7. Add a Prism Central trust bundle and set `insecure: false` when the bundle exists.

## Validation

Render with Kustomize 5.6.0. Expect exit 0. The root render contains no `HelmRelease`, no `stringData`, and no Secret object. `overlays/dev`, `overlays/test`, and `overlays/prod` differ by environment and cluster name. Build the dex-client, argocd-sso, and ingress overlays on their own. Each SSO path emits ConfigMap `argocd-cm`, and each ingress path emits TLSStore `default`, so they cannot sit in one root render together.

```bash
kustomize build overlays/dev
kustomize build overlays/test
kustomize build overlays/prod
kustomize build overlays/dev/ingress
kustomize build overlays/test/ingress
kustomize build overlays/prod/ingress
kustomize build bases
kustomize build argocd
kustomize build overlays/dev/dex-client
kustomize build overlays/test/dex-client
kustomize build overlays/prod/dex-client
kustomize build overlays/dev/argocd-sso
kustomize build overlays/test/argocd-sso
kustomize build overlays/prod/argocd-sso
kustomize build .
```

After a live sync, confirm Connector `foodcity-ldap` is Ready, `ClusterSecretStore` `delinea` is Ready, TLSStore `default` references `<cluster>-ingress`, and an account in `Nutanix_NKP_ReadOnly` cannot get Secrets. Confirm test and prod Applications land on `10.150.115.10` and `10.150.110.10`, not on the dev API.

## Troubleshooting

| Symptom | Cause | Action |
|---|---|---|
| Test or prod Application has no destination | Cluster Secret missing on dev Argo CD | Create the cluster Secret. Do not retarget the Application at `kubernetes.default.svc`. |
| Secrets sync overwrites LDAP | ExternalSecret property name is still `REPLACE_ME` | Stop. Restore `ldap-ca` and `ldap-bind-secret`. Sync only after the property names are real. |
| Workload sync changes the cluster | Skeleton does not match the running objects | Diff first. `prune` is already off. Do not turn on self-heal to "fix" the drift. |
| Two Velero installs on dev | Catalog Velero 12.0.0 plus Helios | Do not register dev until one install is chosen. |
| Login fails after ingress sync | `rootCA` in `argocd-cm` is still `kommander-ca` | Replace it with the Food City Issuing CA02 bundle from the ingress secret. |
| IPAM change hits the wrong subnet | Subnet selected by name only | Test and prod scripts pin the UUID. Do not update ComputePLT. |
| Address `.1`, `.2`, or `.3` assigned to a VM | Those addresses are the Palo Alto gateways | Move the VM. The gateway in use is `.2`. |
