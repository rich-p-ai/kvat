# As-Built

KVAT Food City, Pulaski (PLV). Nutanix Kubernetes Platform.

| | |
|---|---|
| Status | As recorded in this repository on 4 December 2026 |
| Evidence | Build scripts, Kustomize manifests, and the statements of observed state in `README.md` |
| Live check | No cluster, Prism, or Argo CD session was opened to write this document |
| Target | `Target-Architecture-Definition.md` |
| Not this build | `NKP-NAI-Cluster-Build-Spec.md` and `NKP-Cluster-Inspection.md` are the 29 October 2026 inspection. They recorded no NKP cluster. The three clusters below were built after that inspection. |

This document separates three states. **Running** means the repository records it as present on a cluster. **Declared** means Git holds the object and a sync has not been recorded. **Open** means a value is still `REPLACE_ME` or two sources disagree.

## Executive summary

Three self-managed NKP clusters are running on Prism Element `NTX-Production`: `sup-k8s-dkc01` (dev), `sup-k8s-tkc01` (test), and `sup-k8s-pkc01` (prod). They were built with `nkp create cluster nutanix --self-managed` from jump host `10.150.101.160`. Test and prod used the NKP 2.19.0 air-gap bundles. The clusters are no longer air-gapped.

Each cluster has its own Kommander dashboard and its own Argo CD 3.6.1. The GitOps controller is the Argo CD on dev. `kvat-nkp-app-of-apps` is installed there and is manual. Test Argo CD has no repository and no Applications. Prod Argo CD is a LoadBalancer on `10.150.110.12`. On dev, the only Argo CD cluster Secret recorded is `https://kubernetes.default.svc`. Test and prod are not registered, so their Applications cannot sync.

Cluster API objects in Git are a skeleton. They have not been diffed against the running objects and have not been synced. LDAP bind material exists on each cluster. The Dex connector, the Delinea store, the ingress certificate, and the Cohesity registration are declared and not recorded as applied. Catalog day-2 applications are recorded as already installed. Git adopts them. A push to `main` is what syncs that adoption.

## Clusters

| | dev | test | prod |
|---|---|---|---|
| Name | `sup-k8s-dkc01` | `sup-k8s-tkc01` | `sup-k8s-pkc01` |
| Record | `Test-DevCluster.ps1` | `Build-TestCluster.ps1` | `Build-ProdCluster.ps1` |
| Build | self-managed | self-managed, air-gap bundle `nkp-v2.19.0` | self-managed, air-gap bundle `nkp-v2.19.0` |
| API | `10.150.120.10:6443` | `10.150.115.10:6443` | `10.150.110.10:6443` |
| Prism Element | `NTX-Production` | `NTX-Production` | `NTX-Production` |
| Subnet | `k8s-dev` | `k8s-test` | `k8s-prod` |
| VLAN | 520 | 515 | 510 |
| Image | `nkp-ubuntu-24.04-1.36.2-20261106210532` | same | same |
| Kubernetes | `1.36.2` | `1.36.2` | `1.36.2` |
| Control plane | 3 × 4 vCPU, 16 GiB, 80 GiB | same | same |
| Workers | 4 × 8 vCPU, 32 GiB, 80 GiB | same | same |
| CSI container | `k8s-volumes` | `k8s-volumes` | `k8s-volumes` |
| Kubeconfig on the jump host | `/home/administrator/clusters/sup-k8s-dkc01.conf` | `.../sup-k8s-tkc01.conf` | `.../sup-k8s-pkc01.conf` |
| Install log | not named in the test script | `/home/administrator/clusters/sup-k8s-tkc01.log` | `/home/administrator/clusters/sup-k8s-pkc01.log` |

`Test-DevCluster.ps1` checks the dev API, the gateway, the bastion, and expects 7 nodes of which 3 are control plane. It does not create the cluster. The create inputs for dev are the same sizes and image as test and prod, recorded on the dev overlay.

Build constraints recorded on the prod script, and the same shape on test:

- One `nkp create` at a time on the jump host. The script stops if another bootstrap container is running.
- Kommander can sit at the end of the install waiting on `ghcr.io` OCI artifacts.
- Prism login for the build is local user `spadmin`. The password is outside Git. It is copied to the jump host for the run and removed when the script exits.
- Nodes use AHV IPAM DHCP. The API VIP and the MetalLB range are reserved outside the DHCP pool.
- Boot type on the machine templates is `uefi`. No GPU list is set.
- `NutanixCluster.spec.prismCentral.insecure` is `true`. The clusters do not trust the Prism Central certificate. Address `10.0.7.40`, port `9440`.
- Prism Central version `pc.7.5.1.8` is from the 29 October 2026 inspection. It was not re-read at build time. AOS was not confirmed.

The Cluster annotation `kvat.foodcity.com/nkp-target-release` is `2.19.1`. The test and prod bundles are `2.19.0`. Both values are in the tree. Neither has been selected as the installed release.

Pod CIDR `192.168.0.0/16` and service CIDR `10.96.0.0/12` are set on the Cluster objects in Git. The build scripts do not pass them. They are not a confirmed measurement.

The Secret NKP created inside each cluster for its kubeconfig was not recorded. Git names it `<cluster>-kubeconfig`.

## Network as built

| | dev | test | prod |
|---|---|---|---|
| Gateway in use | `10.150.120.2` | `10.150.115.2` | `10.150.110.2` |
| API VIP | `10.150.120.10` | `10.150.115.10` | `10.150.110.10` |
| MetalLB | `.11-.12` on `10.150.120` | `.11-.12` on `10.150.115` | `.11-.12` on `10.150.110` |
| Bastion | `10.150.120.14`, hostname not recorded | `10.150.115.14` `SUP-NS-PLVTBST01` | `10.150.110.14` `SUP-NS-PLVPBST01` |
| Subnet address | `10.150.120.2/23` in the dev notes | `10.150.114.0/23` | `10.150.110.0/23` |
| Subnet UUID | not recorded | `317952a8-e156-4edf-ae9f-7071d2cbb41f` | `8dbb2a92-fc8c-48a5-9632-a47453bc3889` |
| DHCP server | not recorded | `10.150.115.254` | `10.150.110.254` |
| DHCP pool | not recorded | `10.150.115.20-10.150.115.249` | `10.150.110.20-10.150.110.249` |
| DNS | not recorded | `10.1.4.116`, `10.1.4.118` | `10.1.4.116`, `10.1.4.118` |

`.1`, `.2`, and `.3` are Palo Alto firewall interfaces. They are not cluster nodes. Prod reserves `10.150.110.250` for the Kemp load master and `10.150.110.254` for the AHV DHCP server. The `10.150.111.0/24` half of the prod `/23` is not used. Test and prod scripts pin IPAM updates to the subnet UUID so the ComputePLT subnet of the same name is left alone.

Jump host SUP-NS-PLVUBJ01 is `10.150.101.160` on VLAN 150. On 29 October 2026 it was Ubuntu 24.04.5, 2 vCPU, about 8 GiB memory, and a 28 GiB disk, with Docker 29.1.3, kubectl 1.35.9, Helm 3.22.1, yq 4.49.2, and OpenTofu 1.13.2. The NKP CLI was not on the host at that inspection. The resize request was 4 vCPU, 16 GiB, and a 150 GiB disk. Whether that resize completed is not in this repository.

## What is running

| Component | State | Evidence |
|---|---|---|
| Three clusters | Running, self-managed | Build and test scripts, README |
| Air gap | Built air-gapped. Image pulls are no longer limited to the in-cluster registry. Prod Argo CD images are still described as living in the prod air-gap registry. | README |
| Kommander on each cluster | Running. Dashboard on MetalLB `.11`. | README, `.etd` notes of the URLs |
| Argo CD 3.6.1 on dev | Running at `https://10.150.120.11/argocd`. This is the GitOps controller. | README |
| Argo CD 3.6.1 on test | Running at `https://10.150.115.12`, LoadBalancer, no repository and no Applications. Same Dex login as the cluster. | README |
| Argo CD 3.6.1 on prod | Running at `https://10.150.110.12`, LoadBalancer. Dex issuer `https://10.150.110.11/dex`. | README |
| `kvat-nkp-app-of-apps` | Installed on dev. Manual. A sync updates the AppProject and creates child Applications. It does not sync those children. | `argocd/app-of-apps.yaml` |
| Registered Argo CD clusters | Only `https://kubernetes.default.svc` on dev. | README |
| Day-2 ClusterApps | Installed on each cluster: cert-manager 1.20.3, external-secrets 2.7.0, gatekeeper 3.23.0, gateway-api-crds 1.11.2, karma-traefik 0.0.5, kommander-flux 2.8.5, prometheus-thanos-traefik 0.0.5, reloader 2.2.14, traefik 39.0.7. | Catalog manifests and README |
| External Secrets in `kommander` | Present, with per-cluster overrides. Stays with Kommander. | README |
| Velero | Catalog Velero 12.0.0 is deployed on dev. Not recorded on test or prod. | Cohesity contract |
| Secrets `ldap-ca` and `ldap-bind-secret` | Present in `kommander` on each cluster. Not in Git. | README |
| Break-glass user `breakglass` | Present on dev, test, and prod. Password outside Git. Delinea 9136 is the vault record. | Secret-name contract |
| Argo CD user `spadmin` | Local admin on dev, test, and prod. Bcrypt hash on `argocd-secret`. Password outside Git. | `argocd-rbac-cm`, secret-name contract |
| LDAPS port 636 | Open from a node on each cluster to `10.1.4.118` (`SUP-AP-PWVDC05.foodcity.com`). | README |
| Cohesity | Not registered. No Cohesity ClusterApp in the catalog checked on dev. | Cohesity contract |
| NAI, GPU, management cluster | Not built. | October inspection, and the later three-cluster build |

## What Git declares and has not been recorded as applied

Every Application and ApplicationSet is manual. None has `syncPolicy.automated` or self-heal.

| Application | Path | Destination | Recorded sync |
|---|---|---|---|
| `kvat-nkp-app-of-apps` | `argocd/` | dev, namespace `argocd` | Installed. Children are not auto-synced. |
| `sup-k8s-dkc01`, `sup-k8s-tkc01`, `sup-k8s-pkc01` | `overlays/<env>` | each cluster API, namespace `kvat-<env>` | Not synced. Skeleton must be diffed first. `prune` is omitted. |
| `<cluster>-secrets` | `bases/secrets` | `external-secrets` | Do not sync. Property names are `REPLACE_ME`. |
| `<cluster>-identity` | `bases/identity` | `kommander` | Not recorded as synced. Connector object in Git is `enabled: true`. |
| `<cluster>-dex-client` | `overlays/<env>/dex-client` | `kommander` | Not synced. Client secret is created out of band first. |
| `<cluster>-argocd-sso` | `overlays/<env>/argocd-sso` | `argocd` | Not synced. `rootCA` is still the per-cluster `kommander-ca`. |
| `<cluster>-ingress-certs` | `overlays/<env>/ingress` | `kommander` | Not synced. Delinea id and property names are `REPLACE_ME`. |
| `<cluster>-day2` | `bases/day2/cohesity` | `cohesity-system` | Not synced. Token is not in Git. |
| `<cluster>-day2-catalog` | `bases/day2/catalog` | `kommander-default-workspace` | Pipeline on `main` syncs these three after the root Application. A sync adopts the installed AppDeployments. |
| `sup-k8s-dkc01-hello` | `apps/hello` | dev, namespace `kvat-hello` | Not recorded as synced. Ingress is `https://10.150.120.11/hello` on class `kommander-traefik`. |

Test and prod Applications also need cluster Secrets that are not recorded as present:

| Secret `name` | `server` |
|---|---|
| `sup-k8s-tkc01` | `https://10.150.115.10:6443` |
| `sup-k8s-pkc01` | `https://10.150.110.10:6443` |

The AppProject does not allow `kvat-test` or `kvat-prod` on the in-cluster API.

`repoURL` rendered for Argo CD is `https://github.com/rich-p-ai/kvat.git`, revision `main`, from `argocd/git-repo.yaml`. The GitHub App id, installation id, and private key in `argocd/repo-creds-contract.yaml` are `REPLACE_ME`. The repo-creds Secret is created out of band and is not rendered. The Food City org move in `MOVE.md` has not happened. The org and repo names are unknown.

The GitHub Actions workflow `.github/workflows/kvat.yaml` renders every package with Kustomize 5.6.0 on pull request and on push to `main`. On push to `main` it syncs the root Application and the three day-2 catalog Applications, using Actions secrets `ARGOCD_USERNAME` and `ARGOCD_PASSWORD`. It does not sync workload, secrets, identity, ingress, dex, or Cohesity.

Kustomize v5.6.0 rendered every package with exit 0. That render did not contact a cluster. The root render contains no `HelmRelease`, no `stringData`, and no Secret object.

## Identity as it exists

Directory hosts confirmed by Nathaniel Hale on 10 November 2026, and the group base DN corrected on 11 November 2026:

| Role | Host | Address |
|---|---|---|
| Primary, the host Dex will use | `SUP-AP-PWVDC05.foodcity.com` | `10.1.4.118` |
| Secondary | `SUP-AP-PWVDC04.foodcity.com` | `10.1.4.116` |
| Tertiary | `SUP-AP-PWVDC12.foodcity.com` | `10.1.4.108` |

The connector in Git points at the primary on port 636, with a CA and a bind secret that already exist on the clusters. The bind DN in Git is `ven_richard.sawyers@foodcity.com`. That is the temporary account matching the current Secret. The service-account path from 11 November 2026 is `foodcity.com/Accounts/Service Accounts/LDAP/NKP_LDAP`. The inferred DN is `CN=NKP_LDAP,OU=LDAP,OU=Service Accounts,OU=Accounts,DC=foodcity,DC=com`. It is not confirmed, and the Secret has not been switched to Delinea 9138.

User search base in Git is `OU=Accounts,DC=foodcity,DC=com`. Group search base in Git is `OU=SECURITY_GRP,OU=Groups,OU=Accounts,DC=foodcity,DC=com`. Groups named for this platform are `Nutanix_NKP_Admins`, `Nutanix_NKP_Devs`, `Nutanix_NKP_ReadOnly`, and `Nutanix_NKP_API` under `OU=VMWare`. Only the first three have bindings in Git. Those bindings are declared, not recorded as applied.

Kubernetes subjects in Git use the `oidc:` prefix. Argo CD policy in Git does not. `kvat-nkp-readonly` does not include Secrets.

## Secrets as they exist

| Item | As built |
|---|---|
| `ldap-bind-secret`, `ldap-ca` | On each cluster, in `kommander`. Values are not in Git. |
| Delinea 9138, 9139, 9140 | Vault records for the bind account and the two Food City PKI certificates. Property names are `REPLACE_ME`. |
| Delinea 9135 | Named on 11 November 2026 as the External Secrets service account that replaces `ven_richard.sawyers`. Username was not in that note. Password is not in Git. |
| Delinea 9136 | Break-glass account. Documented only. No ExternalSecret. |
| `ClusterSecretStore` `delinea` | Declared. `serverURL` is `REPLACE_ME`. The vault UI host in the notes is `foodcity.delinea.app`. |
| Prism credentials | Referenced by the skeleton. Delinea id was not provided. 9138 must not be reused for Prism. |
| Ingress certificate | Not in the cluster from this repo. Delinea id and property names are `REPLACE_ME`. Issuer target is Food City Issuing CA02. SAN target is MetalLB `.11`. |
| OIDC client secret | Not in Git. Must exist as `kvat-argocd-oidc` and as `argocd-secret` key `oidc.foodcity.clientSecret` before the dex-client sync. |
| Cohesity token | Not in Git. Secret name in the contract is `cohesity-token`. |

## Day-2 and backup as they exist

The nine AppDeployments in `bases/day2/catalog` name ClusterApps that are already installed. Sync adopts them. It does not install a second copy and it does not add a HelmRelease.

Cohesity in Git is a ServiceAccount, a `cluster-admin` binding, a token Secret, and a contract ConfigMap. Helios is what deploys Velero and the datamover after registration. That registration is not recorded. Registering dev on top of catalog Velero 12.0.0 is an open conflict.

## Open items

These are unresolved in the tree. They are not implied to be done.

| Item | Recorded value |
|---|---|
| NKP release | Bundles `2.19.0`. Annotation `2.19.1`. |
| Workload skeleton versus live Cluster API | Not diffed. CLI print flag not confirmed. |
| Argo CD cluster Secrets for test and prod | Absent on dev. |
| GitHub org and repo | Interim `https://github.com/rich-p-ai/kvat.git`. |
| GitHub App ids and private key | `REPLACE_ME`. Secret out of band. |
| Delinea URL, username, and property names | `REPLACE_ME`. |
| Prism credential Delinea id | Unknown. |
| Prism Central trust bundle | Unset. `insecure: true`. |
| LDAP bind DN | Personal UPN in Git. Service DN inferred, not confirmed. |
| Ingress Delinea id | `REPLACE_ME`. Traefik still on the current NKP certificate until that sync. |
| Argo CD `rootCA` | Per-cluster `kommander-ca` in the SSO overlay. |
| Dev subnet UUID, DHCP, DNS, bastion hostname | Not recorded. |
| Dev subnet CIDR | Written as `10.150.120.2/23`, which is the gateway form used in the October notes, not a UUID-pinned prefix like test and prod. |
| Pod and service CIDRs | Declared. Not passed by the build scripts. |
| NKPCluster CRD and workspace namespace | Not confirmed on the installed release. Git places `NKPCluster` in `kvat-<env>`. |
| Kommander VirtualGroup schema | Not confirmed. Not in Git. |
| Cohesity registration and the dev Velero overlap | Open. |
| Jump-host resize and the NKP CLI install path | Requested in October. Completion not recorded. |
| Automated sync | Off. The pipeline syncs only the root Application and the day-2 catalog. |

## How to confirm this record on the clusters

Run these from the jump host with the kubeconfig already stored there. Do not print Secret values.

```bash
# API and node count. Expect 7 nodes, 3 control-plane, Kubernetes v1.36.2.
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-dkc01.conf get nodes -o wide
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-tkc01.conf get nodes -o wide
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-pkc01.conf get nodes -o wide

# Release annotation versus the running NKP/Kommander version.
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-dkc01.conf -n kvat-dev get cluster sup-k8s-dkc01 -o yaml

# Argo CD on dev. Expect only the in-cluster server until the two Secrets exist.
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-dkc01.conf -n argocd get applications,appprojects,secrets

# LDAP material present, connector not yet assumed.
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-dkc01.conf -n kommander get secret ldap-ca ldap-bind-secret
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-dkc01.conf -n kommander get connector foodcity-ldap

# Catalog apps and the dev Velero install.
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-dkc01.conf -n kommander-default-workspace get appdeployments
kubectl --kubeconfig /home/administrator/clusters/sup-k8s-dkc01.conf get deploy -A | grep -i velero
```

`Test-DevCluster.ps1` is the existing reachability check for dev (API `10.150.120.10:6443`, gateway `10.150.120.2`, bastion `10.150.120.14`, 7 nodes).

Diff the rendered overlay against the live Cluster, NutanixCluster, KubeadmControlPlane, MachineDeployment, and NutanixMachineTemplate before any workload sync. A match is the condition for the first sync. A mismatch stays in Git until the skeleton is corrected. Do not turn on prune or self-heal to remove the difference.
