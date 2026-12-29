# KVAT Day 1 Track A lab files

Lab files for **Day 1, Track A: Operate (Infrastructure and Security)** on KVAT Food Stores, Inc. (Food City) NKP. Everything broken or fixed in the labs lives in namespace `training-a`.

The Day 1 plan and the teacher's guide are the source of truth. The older 3-hour outline and slides still say attendees create the namespace and apply quota themselves. On this day the consultant applies the baseline the night before, and attendees do not create `training-a`.

No credentials, tokens, or kubeconfigs belong in these files.

## Confirm before you apply

| Item | Value in these files | Confirm on the cluster |
|---|---|---|
| Training group | `oidc:REPLACE_ME_TRAINING_GROUP` in `baseline/01-rbac.yaml` | Copy user and group strings from `kubectl auth whoami` on a real test login. Keep the `oidc:` prefix when whoami shows it. Do not bind the existing `Nutanix_NKP_Devs` group: that group already has cluster-wide edit, and existing bindings stay unchanged. |
| Kubernetes minor | PSA `enforce-version=v1.36` | Pin the installed minor, or use `latest`. This repo records v1.36.2. |
| Image | `nginxinc/nginx-unprivileged:1.27-alpine` | Clusters are air-gapped. Retarget every `image:` to the approved mirror if the pull fails. The failed-pod fault uses tag `this-tag-does-not-exist` on purpose. |
| Storage class | PVC fault uses `nutanix-volume-typo` | `kubectl get sc`. Put the real default class in the fix, not in the fault file. |
| Ingress class | `traefik` | `kubectl get ingressclass` |
| Ingress controller namespace | `kommander` in `allow-from-ingress` | Confirm Traefik's namespace. If Traefik uses hostNetwork, curl-test the ingress path. |
| DNS | `kube-system` / `k8s-app: kube-dns` | Confirm CoreDNS labels. |
| Reset context | `RESET_LAB_ALLOWED_CONTEXT` | Set it to `kubectl config current-context` on the training cluster. |

Replace the training group in `baseline/01-rbac.yaml` before apply. Search the file for `REPLACE_ME_TRAINING_GROUP`.

## Two sets of objects

**Baseline** (consultant applies once, never deletes between labs): namespace and Pod Security labels, RoleBindings, read-only ClusterRole, ResourceQuota, LimitRange, default-deny NetworkPolicy and the DNS, same-namespace, and ingress allow policies.

**Lab artifacts** (removed between labs): everything the labs create. Every object in this folder carries `kvat-lab: "true"`. Attendee manifests must carry the same label.

Attendees hold `edit` in `training-a`. That role cannot write a ResourceQuota and cannot patch a Namespace. It can delete a NetworkPolicy, so the consultant re-applies the baseline if a policy goes missing.

## Apply order (night before)

Run from the repo root, on the training cluster, as the consultant.

```bash
# 1. Namespace and Pod Security labels
kubectl apply -f lab-a/baseline/00-namespace.yaml

# 2. RBAC (after REPLACE_ME_TRAINING_GROUP is filled in)
kubectl apply -f lab-a/baseline/01-rbac.yaml

# 3. Quota and LimitRange
kubectl apply -f lab-a/baseline/02-resourcequota.yaml
kubectl apply -f lab-a/baseline/03-limitrange.yaml

# 4. Default-deny and allow policies
kubectl apply -f lab-a/baseline/04-networkpolicy.yaml
```

Then run the access boundary check for every attendee identity. Every answer must be **no**:

```bash
kubectl auth can-i get secrets -A --as=<user> --as-group=<group>
kubectl auth can-i create pods -n kube-system --as=<user> --as-group=<group>
kubectl auth can-i delete deployments -n <prod-namespace> --as=<user> --as-group=<group>
kubectl auth can-i create resourcequotas -n training-a --as=<user> --as-group=<group>
```

Repeat `--as-group` for every group the attendee belongs to. Any **yes** is a hard no-go.

Curl-test the network policy after the sample workload is up (night before, then reset):

```bash
kubectl apply -f lab-a/module-3/sample-deployment.yaml
# DNS resolves from a sample-web pod
# Ingress reaches sample-web
# Pods in training-a reach each other
# Other traffic is refused
```

## Schedule map

| Time (ET) | Block | Files | Who applies |
|---|---|---|---|
| Night before | Baseline | `baseline/00-namespace.yaml`, `01-rbac.yaml`, `02-resourcequota.yaml`, `03-limitrange.yaml`, `04-networkpolicy.yaml` | Consultant |
| 8:30-8:45 | Welcome, access check | none | Attendees run `kubectl get nodes` |
| 8:45-9:20 | Module 1: Platform layout | none | Talk and demo |
| 9:20-10:00 | Module 2: Health, logs, events, capacity, storage | `module-2/unhealthy-pod.yaml` (staged unhealthy pod if the cluster is otherwise healthy) | Consultant stages; attendees read |
| 10:00-10:15 | Break | Reset lab artifacts if Module 2 staged the unhealthy pod | Consultant |
| 10:15-10:45 | Module 3: Deploy, scale, remove | `module-3/sample-deployment.yaml` | Attendees apply the sample. Consultant owns quota and NetworkPolicy |
| 10:45-11:35 | Module 4: Incident response | `module-4/fault-failed-pod.yaml`, `fault-pvc-pending.yaml`, `fault-ingress-down.yaml`, `fault-drain-pdb.yaml` | Consultant pre-stages all four |
| 11:35-11:55 | Module 5: Patch and upgrade | none | Talk |
| 11:55-12:20 | Module 6: Security walk-through | Baseline RBAC, quota, and NetworkPolicy already on the cluster | Attendees read only |
| 12:20-12:30 | Wrap-up | Reset lab artifacts | Consultant |
| 1:15-1:25 | Workshop brief | none | |
| 1:25-2:55 | Round 1: break and fix | `workshop/fault-quota-scaleout.yaml`, `fault-service-selector.yaml`, `fault-nodeselector.yaml` | Consultant stages; pairs fix |
| 3:10-4:10 | Round 2: drain, quota, Headlamp-only find | `module-4/fault-drain-pdb.yaml`, baseline quota, `workshop/round2-headlamp-find.yaml` | Consultant drain demo or talk-through; consultant applies any quota change |
| 4:10-5:15 | Write-up and debrief | Reset at end of day | Consultant |

## Verify commands

### Baseline

```bash
kubectl get namespace training-a --show-labels
kubectl get rolebinding,resourcequota,limitrange,networkpolicy -n training-a
kubectl get clusterrole kvat-training-readonly
kubectl get clusterrolebinding kvat-training-view kvat-training-readonly
kubectl describe quota -n training-a
```

Expect Pod Security labels `enforce=restricted`, `enforce-version=v1.36`, plus warn and audit. Expect NetworkPolicies `default-deny`, `allow-dns`, `allow-from-ingress`, `allow-same-namespace`. Expect ResourceQuota `training-a-quota` and LimitRange `training-a-limits`. `kube-root-ca.crt` always remains.

### Module 2

```bash
kubectl get nodes -o wide
kubectl describe node <node>
kubectl get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded
kubectl get events -A --sort-by=.metadata.creationTimestamp
kubectl logs <pod> -n training-a
kubectl logs <pod> -n training-a --previous
kubectl top nodes
kubectl top pods -A
kubectl get sc
kubectl get pvc -A
kubectl get pv
kubectl describe quota -n training-a
```

If nothing is unhealthy cluster-wide:

```bash
kubectl apply -f lab-a/module-2/unhealthy-pod.yaml
kubectl get pods -n training-a
kubectl describe pod -n training-a -l app=unhealthy-demo
```

Check: each attendee can show the unhealthy pod and its event.

### Module 3

```bash
kubectl get namespace training-a
kubectl describe quota -n training-a
kubectl auth can-i create resourcequotas -n training-a --as=<user> --as-group=<group>
kubectl apply -f lab-a/module-3/sample-deployment.yaml
kubectl rollout status deploy/sample-web -n training-a
kubectl scale deploy/sample-web --replicas=4 -n training-a
# Scale too far, then:
kubectl describe rs -n training-a
```

The sample requests 100m CPU and 128Mi memory. Two replicas fit. The quota allows 8 pods and 1 CPU of requests. Scale well past 8 replicas to force the rejection. The rejection is on the ReplicaSet, not the Deployment.

If `can-i create resourcequotas` answers yes, stop. That is an access no-go.

### Module 4

Stage after the Module 3 reset:

```bash
kubectl apply -f lab-a/module-4/fault-failed-pod.yaml
kubectl apply -f lab-a/module-4/fault-pvc-pending.yaml
kubectl apply -f lab-a/module-4/fault-ingress-down.yaml
kubectl apply -f lab-a/module-4/fault-drain-pdb.yaml
```

| Incident | What attendees see | First places to look | Typical fix |
|---|---|---|---|
| Failed pod | ImagePullBackOff | `kubectl describe pod -n training-a`, events | Correct the image tag |
| PVC pending | PVC Pending, pod Pending | `kubectl describe pvc -n training-a`, `kubectl get sc` | Set the real storage class name |
| Ingress down | 404 or 503 | `kubectl get ingress -n training-a`, `kubectl get endpointslice -n training-a -l kubernetes.io/service-name=fault-ingress-down` | Set the Service selector to `app: fault-ingress-down` |
| Node failure | PDB present; drain may refuse | `kubectl get nodes`, `kubectl get pdb -A`, `kubectl drain <node> --ignore-daemonsets --dry-run=server` | Talk-through by default. Consultant-only drain on one agreed dev worker node |

Drain rules: never a control-plane node, never a node running NAI pods, never `--force`, always `--timeout`, never `--delete-emptydir-data`. Attendees do not drain.

```bash
kubectl get pdb -A
kubectl get pods -A -o wide --field-selector spec.nodeName=<node>
kubectl drain <node> --ignore-daemonsets --timeout=300s
kubectl uncordon <node>
```

### Module 6

```bash
kubectl auth can-i --list -n training-a
kubectl get clusterrolebindings
kubectl get resourcequota,networkpolicy -A
```

`can-i --list` shows RBAC only, not Gatekeeper or Pod Security Admission.

### Workshop Round 1

Reset first, then stage the three faults that were not used in the morning:

```bash
kubectl apply -f lab-a/workshop/fault-service-selector.yaml
kubectl apply -f lab-a/workshop/fault-nodeselector.yaml
kubectl apply -f lab-a/workshop/fault-quota-scaleout.yaml
```

Apply the quota fault last. The three files together fill the pod quota (1 + 1 + 6 = 8). Scaling `fault-quota-scaleout` further is rejected.

| Fault | What pairs see | Typical fix |
|---|---|---|
| Quota exceeded on scale-out | ReplicaSet FailedCreate / quota exceeded | Scale back within quota |
| Service selector matches no pods | Service has no endpoints | Set selector to `app: fault-service-selector` |
| nodeSelector matches no node | Pending, FailedScheduling | Remove the nodeSelector. Never taint a real node |

### Workshop Round 2

```bash
# After Round 1 reset:
kubectl apply -f lab-a/module-4/fault-drain-pdb.yaml
kubectl describe quota -n training-a
kubectl apply -f lab-a/workshop/round2-headlamp-find.yaml
```

Headlamp find: `headlamp-find` mounts ConfigMap `headlamp-find-missing`, which does not exist. Pairs find that in Headlamp with the command line off. If Headlamp is down, use kubectl and note the gap.

Pairs propose new quota numbers with a one-line reason. The consultant applies the change.

## Reset

Reset between labs and at the end of the day. Dry run first. Never `--all`. Never delete the namespace. Never `kubectl delete -f` on a lab folder.

```bash
export RESET_LAB_ALLOWED_CONTEXT="$(kubectl config current-context)"
sh lab-a/scripts/reset-lab.sh training-a
```

The script prints the context, aborts unless the context and namespace are on the allow-list, runs a server dry run, and waits for you to type `yes`. It deletes `all,pvc,cm,ingress,pdb` labeled `kvat-lab=true` in `training-a`. PodDisruptionBudgets are included so the drain blocker is removed with the other lab artifacts.

The same delete by hand:

```bash
kubectl delete all,pvc,cm,ingress,pdb -l kvat-lab=true -n training-a --dry-run=server
# Read the list. It must hold only lab artifacts.
kubectl delete all,pvc,cm,ingress,pdb -l kvat-lab=true -n training-a
kubectl get all,pvc,cm,ingress,netpol,resourcequota,limitrange,pdb -n training-a
kubectl describe quota -n training-a
```

After reset, expect the baseline plus `kube-root-ca.crt`. If a baseline object is missing, re-apply the baseline files. Do not widen the delete.

If something is left behind, delete it by name after checking its label.

## File list

```
lab-a/README.md
lab-a/scripts/reset-lab.sh
lab-a/baseline/00-namespace.yaml
lab-a/baseline/01-rbac.yaml
lab-a/baseline/02-resourcequota.yaml
lab-a/baseline/03-limitrange.yaml
lab-a/baseline/04-networkpolicy.yaml
lab-a/module-2/unhealthy-pod.yaml
lab-a/module-3/sample-deployment.yaml
lab-a/module-4/fault-failed-pod.yaml
lab-a/module-4/fault-pvc-pending.yaml
lab-a/module-4/fault-ingress-down.yaml
lab-a/module-4/fault-drain-pdb.yaml
lab-a/workshop/fault-quota-scaleout.yaml
lab-a/workshop/fault-service-selector.yaml
lab-a/workshop/fault-nodeselector.yaml
lab-a/workshop/round2-headlamp-find.yaml
```
