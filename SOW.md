# SOW — NKP + NAI Quick Start

> Source: [Notion — SOW — NKP + NAI Quick Start](https://app.notion.com/p/3c767f2860a18162bedfce02e956928e) (last edited 2026-08-25)

**Prepared for:** KVAT Food Stores, Inc. (Food City), via AHEAD

**Prepared by:** Stone Door Group

**Engagement lead:** Richard Sawyers

**Date:** 25 August 2026

**Version:** 0.1 (draft for ROM / CFO discussion)

## 1. Purpose

Stand up a production-ready Nutanix Kubernetes Platform (NKP) and Nutanix AI (NAI) environment on KVAT’s existing Nutanix AHV cluster, then transfer operations and development practice to KVAT’s infrastructure, security, and application teams.

This is a blueprint deployment, not a custom platform build. The goal is a rigid, reference-architecture cluster in week one, and a team that can deploy, maintain, and use AI-assisted development tools on that cluster in week two.

## 2. Duration and commercial frame

| Item | Term |
| --- | --- |
| Duration | Two consecutive weeks (10 business days) after prerequisites are met |
| Effort | One Kubernetes SME (Richard Sawyers), with Stone Door operations support as needed |
| Location | Remote, with on-site at Abingdon / data center if KVAT or AHEAD requires it for cutover or classroom |
| Commercial | ROM range to be provided separately by 26 August 2026. Fixed-fee for the two-week package. Additional advisory after week two is out of this SOW and quoted as a retainer or T&M. |

This SOW is written to be specific enough to start, and loose enough to adjust deliverables as the grocery business changes. Outcomes stay: a production-ready cluster and a team that can operate it. Individual artifacts may shift by mutual written agreement (email is enough).

## 3. Prerequisites (not in this SOW)

Work starts only when all of the following are true. AHEAD owns hardware and AOS unless noted.

1. Five dedicated G10 nodes are installed, in the cluster, and running a supported AOS / Prism Central version.
2. NKP and NAI licenses are purchased and available to apply.
3. Network design is agreed: management, workload, storage, and load-balancer / MetalLB or equivalent IP pools, DNS, NTP, and outbound or air-gap registry path.
4. Identity source for SSO/RBAC is identified (AD / Entra / LDAP / OIDC) or KVAT accepts local admin plus a follow-on identity sprint.
5. Named KVAT attendees for week two (infra, security, at least one developer lead). Minimum four hours per day in week two.
6. Privileged access for Stone Door: Prism, AHV, target project/namespace rights, bastion or VPN, and a jump host with `oc` / `nkp` / kubectl as required.
7. Edition confirmed in writing (Starter vs Pro vs Ultimate). GPU, in-product GitOps, backup/restore, and observability features depend on the licensed edition.

If AOS standup slips, this SOW’s start date slips with it. The two weeks do not include waiting on hardware or licenses.

## 4. Scope

### Week 1 — Build and production-ready handoff

**Days 1–2: Discover and lock the blueprint**

- Confirm edition, node capacity, storage containers, CSI (Volumes / Files), and network pools with AHEAD and KVAT.
- Publish a one-page target architecture (management vs workload layout, IP plan, backup stance, who has cluster-admin).
- Freeze “day-one rigid controls”: no custom CNI, no second storage stack, no ad-hoc add-ons outside the licensed NKP/NAI blueprint.

**Days 3–5: Deploy**

- Deploy NKP to the Nutanix reference architecture appropriate to the licensed edition.
- Apply NAI so the path to model serving is installed, even if the first app is not yet on a model.
- Configure Nutanix CSI, ingress / load balancing, RBAC, and the observability / backup features included in the license.
- Set production-oriented defaults: restricted access, resource quotas on the first project, image source policy (internal registry or approved mirrors), and a documented upgrade/patch path.

**Days 6–7: Prove and package**

- Health validation: API, storage attach (RWO; RWX if Files is in scope), ingress, node drain/uncordon, and a smoke-test workload.
- As-built packet: architecture, IP allocations, accounts, backup/restore test result, known gaps.
- Handoff checklist signed by KVAT infra lead and AHEAD Nutanix operator.

Week 1 success: a cluster KVAT can leave running, that AHEAD can see in the existing Nutanix operating model, and that is ready for training on Monday of week 2.

### Week 2 — Teach them to fish

Classroom and hands-on on **their** cluster, not a lab that disappears.

**Track A — Operate (infra and security)**

- Day-2 operations: inspect health, logs, events, capacity, and storage.
- Deploy, scale, and remove a workload the right way (namespace, quota, network policy as licensed).
- Patch / upgrade path and what not to touch.
- Incident basics: node failure, failed pod, PVC pending, ingress down.
- Security walk-through: who is admin, how a developer gets access, what rigid controls stay on.

**Track B — Deploy (developers and platform)**

- First-app pattern: containerize a simple service (sample or a thin slice of computer-assisted ordering), deploy it, expose it, persist data if needed.
- CI/CD lite: one pipeline path they can copy (git → image → cluster).
- How the PHP/IIS app should not be lifted blindly. Full rewrite of computer-assisted ordering is out of scope.

**Track C — Cursor and Claude Code on this cluster**

- Safe kubeconfig / context setup.
- What the tools may change vs what they must not (no cluster-admin from a laptop agent; use a constrained service account).
- Prompt patterns to generate manifests, troubleshoot, and open PRs instead of applying blind.
- Guardrails: secrets stay out of chat and git; production apply is human-approved.

Week 2 success: named KVAT people have deployed a workload, performed a day-2 task, and used Cursor or Claude Code against the cluster under the guardrails.

## 5. Deliverables

1. Target architecture (one page) and as-built (updated at end of week 1).
2. Production-ready NKP + NAI cluster on the five G10 nodes.
3. Handoff checklist and Day-1 operations sheet.
4. Week-2 session outline and attendee list.
5. Recorded sessions if KVAT wants them (KVAT provides the recorder / Plaud).
6. Short “Windows admin to NKP operator” cheat sheet plus Cursor/Claude Code guardrails.

## 6. Out of scope

- Physical install, AOS, or Prism work (AHEAD / KVAT).
- License purchase or Nutanix commercial negotiation.
- Custom NKP modules, second CNI, ODF/Ceph, or non-blueprint add-ons.
- Full migration or rewrite of computer-assisted ordering or production-forecasting models.
- 24×7 managed services, on-call, or SLA after week 2.
- Multi-cluster fleet, EKS/AKS attach, or features not in the purchased edition.
- Writing production application code for merchandising.

Those can be a phase-2 enablement retainer. They are not this two-week package.

## 7. KVAT and AHEAD responsibilities

**AHEAD**

- Five-node G10 / AOS ready date.
- Existing Nutanix managed-service coverage during and after the sprint.
- Access path and joint troubleshooting on HCI/storage.

**KVAT**

- Licenses, IP space, DNS, identity, change windows.
- Named trainees who show up in week 2.
- A decision maker for blueprint lock on day 1–2 (Craig or delegate).
- CFO / CEO commercial path is KVAT’s.

## 8. Acceptance

Week 1 is accepted when the handoff checklist is signed and the smoke-test workload is running.

Week 2 is accepted when at least two KVAT staff have deployed a workload and completed a documented day-2 task, and the Cursor/Claude Code guardrails have been walked through with the developer lead.

## 9. Risks (priced in)

- Edition mismatch: GPU, GitOps, backup, or NAI features missing from Starter. Confirm edition before day 1.
- AOS or license delay consumes calendar, not the 10 days.
- Identity not ready: cluster goes live on local admin; SSO is a follow-on.
- Week-2 no-shows: training is not transferable to recordings later without a change order.
- First app is still IIS/PHP: Kubernetes success is the platform, not merchandising go-live.

## 10. Next step

Stone Door will send a ROM range by **26 August 2026** for Craig’s CFO discussion. A priced version of this SOW follows within 48 hours of the 25 August scoping call (by 27 August 2026).

## Related Course & Workshop Pages (Notion)

- [Track A — 3-hour course: Operate (Infrastructure & Security)](https://app.notion.com/p/42b67f2860a181c794aae8970c2d18e1)

- [Track B — 3-hour course: Deploy (Application Development, GitOps)](https://app.notion.com/p/42b67f2860a1810f9b1ee7cfdeb9c194)

- [Track C — 3-hour course: AI-Assisted Development with Cursor and Claude Code](https://app.notion.com/p/42b67f2860a18123ab7cdcd5cf04e70f)

- [KVAT Classes & Workshops: Master Outline (DRAFT)](https://app.notion.com/p/43167f2860a1811ab9cdf70e770b5205)
