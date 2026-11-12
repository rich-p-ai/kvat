# Moving this repo to the Food City (KVAT) GitHub org

This repo starts in the personal account `rich-p-ai/kvat`. It moves to a repo in Food City's GitHub org. The org and repo name are not known yet, so they are `REPLACE_ME_ORG` and `REPLACE_ME_REPO` everywhere. Argo CD reaches the new repo through a GitHub App and private key that Food City created (Josh Blevins). Nothing in this file applies anything to a cluster, and every Argo CD app stays manual sync.

## Before the move

1. Merge the open branches you want to keep into `main` on `rich-p-ai/kvat`. Anything not on `main` or a tag is left behind by option B below.
2. Decide about the root file `test`. It holds scratch notes and a 28-character string that looks like a credential. It is in the git history, so any full-history push copies it. If that string was ever a real password or token, rotate it. If it should not reach Food City, delete the file on `main` and use a history rewrite or a fresh-history push instead of options A or B.

## Cutover

1. **Create the target repo.** In the Food City org, create an empty private repo `REPLACE_ME_ORG/REPLACE_ME_REPO`. No README, no license, and no `.gitignore`, so the first push has nothing to merge.

2. **Push with full history.** Pick one.

   Option A, every branch and tag:

   ```bash
   git clone --bare https://github.com/rich-p-ai/kvat.git kvat.git
   cd kvat.git
   git push --mirror https://github.com/REPLACE_ME_ORG/REPLACE_ME_REPO.git
   ```

   `--bare` copies only branches and tags. A `--mirror` clone would also pull GitHub's read-only `refs/pull/*`, and the push would reject those.

   Option B, `main` and tags only (recommended once the branches you need are merged):

   ```bash
   git clone https://github.com/rich-p-ai/kvat.git kvat
   cd kvat
   git remote add kvat-org https://github.com/REPLACE_ME_ORG/REPLACE_ME_REPO.git
   git push kvat-org main
   git push kvat-org --tags
   ```

   Then check that `git ls-remote https://github.com/REPLACE_ME_ORG/REPLACE_ME_REPO.git main` shows the same commit as `main` on `rich-p-ai/kvat`.

3. **Replace the two placeholders.** In a clone of the new repo, on a branch:

   ```bash
   ORG=the-real-org
   REPO=the-real-repo
   grep -rl 'REPLACE_ME_ORG/REPLACE_ME_REPO' argocd MOVE.md README.md \
     | xargs sed -i "s#REPLACE_ME_ORG/REPLACE_ME_REPO#${ORG}/${REPO}#g"
   grep -rl 'REPLACE_ME_ORG' argocd | xargs sed -i "s#REPLACE_ME_ORG#${ORG}#g"
   grep -rn 'REPLACE_ME_ORG\|REPLACE_ME_REPO' argocd   # should print nothing
   kustomize build argocd | grep -n 'repoURL\|sourceRepos' -A1
   ```

   `argocd/git-repo.yaml` is the source of truth. The render copies its `repoURL` and `targetRevision` into every Application, every ApplicationSet, and the AppProject `sourceRepos`. The `sed` also updates the same literal in each Argo file, so a hand `kubectl apply` of `argocd/app-of-apps.yaml` matches the render. `targetRevision` stays `main`. Open a PR for that change in the new repo.

4. **Grant write access.** In the new repo, Settings, Collaborators and teams: give `ven_richard.sawyers` the Write role (Maintain if he should manage settings). Confirm the exact GitHub username with Food City before adding it.

5. **Add the Argo CD repo credential, out of band.** Install Josh's GitHub App on the org with access to this repo (Contents: read, Metadata: read). Then create the Secret by hand in namespace `argocd` on the cluster that runs Argo CD. Its shape is in `argocd/repo-creds-contract.yaml` (`type: git`, `url`, `githubAppID`, `githubAppInstallationID`, `githubAppPrivateKey`). The private key comes from Delinea at create time. Never commit it, and never put it in a ConfigMap. This step needs Argo CD to be installed, so it waits until then.

6. **Set branch protection on `main`.** Require a pull request before merging, at least one approval, and no force pushes or deletion. Add required status checks only if Food City adds CI.

7. **Retire the personal repo.** After the new repo is confirmed and Argo CD points at it, archive `rich-p-ai/kvat` (Settings, Archive). Do not delete it.

## Checks after the move

```bash
kustomize build argocd
kustomize build .
```

Both should exit 0 and show the new URL. Every Application and ApplicationSet should still have no `syncPolicy.automated`, and the Dex connector should still be `spec.enabled: false`.
