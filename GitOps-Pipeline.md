# GitOps pipeline: from a file change to the cluster

This is a teaching lesson for a target pipeline. The live cluster Applications in this repository stay manual sync. There is no `.github/workflows` file here, and a merge to `main` does not sync Argo CD.

Use this in two sessions. Management gets the decision and the risk. Developers get the path from a folder edit to the cluster. Both sessions use the same picture.

Git is the record of what belongs on the three Pulaski clusters: dev `sup-k8s-dkc01`, test `sup-k8s-tkc01`, and prod `sup-k8s-pkc01`. Argo CD on the dev cluster is the tool that places that record onto the clusters. The GitHub pipeline renders the YAML and, after a merge to `main`, tells Argo CD to sync four Applications.

```mermaid
flowchart TD
  edit["Change a folder in the kvat repo"] --> pr["Pull request: Kustomize renders it"]
  pr --> main["Merge to main"]
  main --> four["Pipeline syncs four Argo applications"]
  four --> day2["Day-2 catalog on dev, test, and prod"]
  main --> wait["Every other change waits"]
  wait --> person["A person syncs that Argo application"]
  person --> cluster["Argo applies that folder to one cluster"]
```

## Management session

About 15 minutes. Leave folder names and sync-wave numbers for the developer session.

A pull request checks that the folders still render. A merge to `main` tells Argo CD, at `https://10.150.120.11/argocd` on dev, to update four applications: the map of applications, and the day-2 catalog on dev, test, and prod. The day-2 catalog is the list of platform apps that are already installed, such as cert-manager and Traefik. Kommander installs those charts. The pipeline adopts the list. It does not rebuild the clusters.

Cluster size and network, Active Directory, Delinea secrets, ingress certificates, Cohesity, and the sample app stay as they are until a person syncs that application in Argo CD. Those syncs can change a running cluster or overwrite a working secret.

| Action | Owner |
|---|---|
| Edit the repo and open a pull request | Developer |
| Render check on the pull request | Pipeline |
| Merge to `main` | Reviewer |
| Day-2 catalog update on all three clusters | Pipeline, after the merge |
| Sync of a cluster, identity, secrets, certificates, or an app | Named operator, by hand |
| Secret values | Delinea and the cluster. They are not in Git |

Syncing the dev workload application can change the running dev cluster. Test and prod are the same kind of change, and Argo CD can reach them after their cluster credentials are registered. Those credentials are not in Git. The project rules stop a test or prod namespace from being created on the dev cluster.

A green pipeline means the day-2 catalog was updated. A cluster, login, or certificate change is a separate approved sync. Show that sync in Argo CD before it runs.

## Developer session

About 40 minutes. You change a directory. An Argo CD Application points at that directory. A sync renders it with Kustomize and applies it to one API server and one namespace. The root `kustomization.yaml` is for a local render on a workstation. No Application uses it.

Argo CD is already running on dev. This repo does not install it. Test and prod have their own Argo CD, and this pipeline talks only to the one on dev. That one Argo CD deploys to all three clusters.

### Walk one change: the sample app

1. Edit a file under `apps/hello`.
2. Open a pull request. The `render` job in `.github/workflows/kvat.yaml` runs `kustomize build` on each package and discards the output. A broken overlay fails the check.
3. Merge to `main`. The `sync-day2` job logs into Argo CD and syncs four Applications. Hello is not in that list.
4. The app-of-apps sync refreshes Application `sup-k8s-dkc01-hello`. That object says path `apps/hello`, destination the dev API, namespace `kvat-hello`.
5. Sync `sup-k8s-dkc01-hello` in Argo CD. Argo clones `main`, renders `apps/hello`, and applies the Namespace, ConfigMap, Deployment, Service, Middleware, and Ingress to dev.

Demo hello. Leave the workload applications unsynced during the class.

### Where a change goes

| Directory you edit | Application you sync | Cluster | Namespace |
|---|---|---|---|
| `argocd/` | `kvat-nkp-app-of-apps` | dev | `argocd` |
| `overlays/dev` | `sup-k8s-dkc01` | dev | `kvat-dev` |
| `overlays/test` | `sup-k8s-tkc01` | test API `https://10.150.115.10:6443` | `kvat-test` |
| `overlays/prod` | `sup-k8s-pkc01` | prod API `https://10.150.110.10:6443` | `kvat-prod` |
| `bases/identity` | `<cluster>-identity` | that cluster | `kommander` |
| `bases/secrets` | `<cluster>-secrets` | that cluster | `external-secrets` |
| `overlays/<env>/ingress` | `<cluster>-ingress-certs` | that cluster | `kommander` |
| `bases/day2/catalog` | `<cluster>-day2-catalog` | that cluster | `kommander-default-workspace` |
| `bases/day2/cohesity` | `<cluster>-day2` | that cluster | `cohesity-system` |
| `apps/hello` | `sup-k8s-dkc01-hello` | dev | `kvat-hello` |

`overlays/dev` includes `bases/cluster`. The `env` component renames the generic objects to `sup-k8s-dkc01` and `kvat-dev`. Test and prod do the same with their own names. A control-plane edit in `bases/cluster` shows up in the dev, test, and prod overlays. Sync only the environment you mean to change.

### What the pipeline runs

`.github/workflows/kvat.yaml` has two jobs.

`render` runs on every pull request and every push to `main`. `.github/scripts/render.sh` runs `kustomize build` on each package. Nothing is applied.

`sync-day2` runs after a push to `main`, and only if render passed. `.github/scripts/sync-day2.sh` logs into `https://10.150.120.11/argocd` with the GitHub Actions secrets `ARGOCD_USERNAME` and `ARGOCD_PASSWORD`, then syncs these Applications, in order:

1. `kvat-nkp-app-of-apps`
2. `sup-k8s-dkc01-day2-catalog`
3. `sup-k8s-tkc01-day2-catalog`
4. `sup-k8s-pkc01-day2-catalog`

It waits until each one reports phase `Succeeded` and sync `Synced`. `prune` is off. Workload clusters, identity, secrets, ingress certificates, Cohesity, and hello stay unsynced.

### How the app-of-apps places the map

`kvat-nkp-app-of-apps` is already installed in the `argocd` namespace on dev. Its source path is `argocd/`, and its destination is the dev API, `https://kubernetes.default.svc`, namespace `argocd`.

When that Application syncs, Argo renders `argocd/` and applies the result onto itself. That render is the AppProject `kvat-nkp`, the ApplicationSets, and the hello Application. The ConfigMap `kvat-git-repo` is marked `local-config`, so Kustomize reads the repo URL and branch from it and drops the ConfigMap. It never becomes an object on the cluster.

The repo URL and branch in that file are `https://github.com/REPLACE_ME_ORG/REPLACE_ME_REPO.git` and `main` until Food City names the org and repo. Kustomize copies them into every Application at render time. The same placeholders are the unrendered form in the Application files. This lesson describes a target pipeline. This repository has no `.github/workflows` file, and every live Application stays manual sync.

The AppProject is the allow list. An Application in project `kvat-nkp` can use this repo, and it can write to the server and namespace pairs in `argocd/project.yaml`. `kvat-dev` may land on the dev API. `kvat-test` may land on the test API. `kvat-prod` may land on the prod API.

Syncing the root creates the child Application objects. It does not sync them. None of them have `syncPolicy.automated`.

### How one child lands on a cluster

1. The root sync applies the Application object.
2. That object names the repo, the revision `main`, a path, a destination API, and a namespace.
3. A person syncs it in the Argo UI or with the Argo API. The pipeline does this for the four Applications listed above.
4. Argo clones `main`, runs `kustomize build` on the path, and gets the objects.
5. The AppProject allows that server and namespace, so Argo applies those objects.

The day-2 catalog follows that same path, and the pipeline starts the sync. Each day-2 Application renders `bases/day2/catalog` and applies those AppDeployments to `kommander-default-workspace` on that cluster. The files name catalog apps that are already installed, such as `cert-manager-1.20.3` and `traefik-39.0.7`. Argo places the AppDeployment. Kommander installs the chart. This repo has no HelmRelease.

Test and prod use their own API addresses. Argo on dev reaches those APIs after a cluster Secret exists in the `argocd` namespace for `sup-k8s-tkc01` and `sup-k8s-pkc01`. Those Secrets are created by hand.

### Rules

- The pipeline syncs four applications after a merge: `kvat-nkp-app-of-apps`, `sup-k8s-dkc01-day2-catalog`, `sup-k8s-tkc01-day2-catalog`, and `sup-k8s-pkc01-day2-catalog`.
- Sync `<cluster>-secrets` before `<cluster>-identity`. Leave `<cluster>-secrets` unsynced while a Delinea property is still `REPLACE_ME`.
- Sync waves order the creation of Application objects when the root syncs. Wave `-2` is the day-2 catalog, `-1` is secrets, `1` is identity, and `3` is Cohesity. The wave does not sync the child.
- `prune` is off on the workload applications, so a sync will not delete the cluster objects that are missing from git.

## Close both sessions

A green pipeline means the day-2 catalog moved. Anything else is a named sync in Argo CD.
