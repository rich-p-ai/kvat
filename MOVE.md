# Moving this repo to the Food City (KVAT) GitHub org

This repo started in the personal account `rich-p-ai/kvat`. Branch `copy` is the transfer snapshot for Food City's GitHub org. The org and repo name are not known yet, so they are `REPLACE_ME_ORG` and `REPLACE_ME_REPO` everywhere, including `argocd/git-repo.yaml`. Argo CD reaches the new repo through a GitHub App and private key that Food City created (Josh Blevins). Nothing in this file applies anything to a cluster, and every Argo CD app stays manual sync.

## What this branch already did

1. Removed the root scratch file `test`. It held push-test notes and a 28-character string that looks like a credential. If that string was ever a real password or token, rotate it. The file is gone from this branch tip, and it is still in git history. A full-history push of `copy` still copies those older commits. Use the fresh-history push in step 2 if that string must not reach Food City.
2. Replaced every `rich-p-ai/kvat` Git URL in the Argo CD manifests and in this cutover documentation with `REPLACE_ME_ORG/REPLACE_ME_REPO`. Do not guess the Food City org or repo name. Fill those two placeholders only after Food City confirms them.

## Cutover

1. **Create the target repo.** In the Food City org, create an empty private repo `REPLACE_ME_ORG/REPLACE_ME_REPO`. No README, no license, and no `.gitignore`, so the first push has nothing to merge.

2. **Push the `copy` snapshot.** Pick one.

   Option A, full history of `copy` only (the credential-looking string from `test` remains in older commits):

   ```bash
   git clone --branch copy --single-branch https://github.com/rich-p-ai/kvat.git kvat
   cd kvat
   git remote add kvat-org https://github.com/REPLACE_ME_ORG/REPLACE_ME_REPO.git
   git push kvat-org copy:main
   ```

   Option B, fresh history of the `copy` tree (recommended if `test` must not reach Food City):

   ```bash
   git clone --branch copy --single-branch https://github.com/rich-p-ai/kvat.git kvat
   cd kvat
   git checkout --orphan foodcity-main
   git add -A
   git commit -m "Import the KVAT GitOps repo for Food City."
   git remote add kvat-org https://github.com/REPLACE_ME_ORG/REPLACE_ME_REPO.git
   git push kvat-org foodcity-main:main
   ```

   Then check that `git ls-remote https://github.com/REPLACE_ME_ORG/REPLACE_ME_REPO.git main` shows the commit you just pushed. Do not push `rich-p-ai/kvat` `main` as-is: that branch still contains `test` and still points Argo CD at the personal repo.

3. **Replace the two placeholders.** In a clone of the new repo, on a branch:

   ```bash
   ORG=the-real-org
   REPO=the-real-repo
   grep -rl 'REPLACE_ME_ORG/REPLACE_ME_REPO' argocd MOVE.md README.md GitOps-Pipeline.md \
     | xargs sed -i "s#REPLACE_ME_ORG/REPLACE_ME_REPO#${ORG}/${REPO}#g"
   grep -rl 'REPLACE_ME_ORG' argocd | xargs sed -i "s#REPLACE_ME_ORG#${ORG}#g"
   grep -rn 'REPLACE_ME_ORG\|REPLACE_ME_REPO' argocd MOVE.md README.md GitOps-Pipeline.md   # should print nothing
   kustomize build argocd | grep -n 'repoURL\|sourceRepos' -A1
   ```

   `argocd/git-repo.yaml` is the source of truth. The render copies its `repoURL` and `targetRevision` into every Application, every ApplicationSet, and the AppProject `sourceRepos`. The `sed` also updates the same literal in each Argo file, so a hand `kubectl apply` of `argocd/app-of-apps.yaml` matches the render. `targetRevision` stays `main`. Open a PR for that change in the new repo.

4. **Grant write access.** In the new repo, Settings, Collaborators and teams: give `ven_richard.sawyers` the Write role (Maintain if he should manage settings). Confirm the exact GitHub username with Food City before adding it.

5. **Add the Argo CD repo credential, out of band.** Install Josh's GitHub App on the org with access to this repo (Contents: read, Metadata: read). Then create the Secret by hand in namespace `argocd` on the cluster that runs Argo CD. Its shape is in `argocd/repo-creds-contract.yaml` (`type: git`, `url`, `githubAppID`, `githubAppInstallationID`, `githubAppPrivateKey`). The private key comes from Delinea at create time. Never commit it, and never put it in a ConfigMap. This step needs Argo CD to be installed, so it waits until then. Store the GitHub App ID, installation ID, and private key in Delinea; those values are still `REPLACE_ME` in the contract.

6. **Point Argo CD at the new repo.** After the placeholders are real and the repo-creds Secret exists, set `kvat-nkp-app-of-apps` `spec.source.repoURL` to the Food City URL and sync that root Application by hand. Confirm every child Application and ApplicationSet shows the new URL and still has no `syncPolicy.automated`.

7. **Set branch protection on `main`.** Require a pull request before merging, at least one approval, and no force pushes or deletion. Add required status checks only if Food City adds CI.

8. **Retire the personal repo.** After the new repo is confirmed and Argo CD points at it, archive `rich-p-ai/kvat` (Settings, Archive). Do not delete it.

## Checks after the move

```bash
kustomize build argocd
kustomize build .
```

Both should exit 0 and show the new URL. Every Application and ApplicationSet should still have no `syncPolicy.automated`. Connector `foodcity-ldap` stays `spec.enabled: true`.
