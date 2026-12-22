# AGENTS.md — Start Here

Onboarding and working agreement for anyone making changes in **CloudGuard — Secure Cloud Platform Engineering**
(`cloud-secops-lab`), a reusable, security-first, multi-account AWS platform. It applies equally to
human contributors and to any automated tooling used against this repository.

**The repository is the source of project context.** Everything needed to understand the
project and resume work is in version control. Do not rely on context, history, or
discussion held outside the repository.

---

## 1. Required reading order

Read these before making any change:

1. [README.md](README.md) — what the project is, current vs. target at a glance
2. [docs/PROJECT_CHARTER.md](docs/PROJECT_CHARTER.md) — purpose, scope, MVP, non-goals
3. [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md) — **development handoff: phase, blockers, exact next task**
4. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — current vs. target architecture + diagrams
5. [docs/ROADMAP.md](docs/ROADMAP.md) — phased plan and status labels
6. [docs/DECISIONS.md](docs/DECISIONS.md) — accepted architectural decisions
7. [docs/RUNBOOK.md](docs/RUNBOOK.md) — validated Phase 1 procedures and Phase 2A discovery scope

Then inspect the live repository:

```bash
git status
git log --oneline -10
git diff            # understand any existing working-tree changes before touching them
```

To set up a workstation, follow [docs/WORKSTATION_SETUP.md](docs/WORKSTATION_SETUP.md) and run
`scripts/check_workstation.sh` (read-only; no AWS call without `--aws`).

And read the implementation files relevant to your task, primarily under
[terraform/wazuh-project/](terraform/wazuh-project/) and [packer/](packer/).

---

## 2. Source-of-truth precedence

When sources disagree, trust them in this order:

1. **Actual code / implementation** — for what currently exists.
2. **Git history / working tree** — for recent development state.
3. **[docs/CURRENT_STATE.md](docs/CURRENT_STATE.md)** — for project handoff / status / next task.
4. **[docs/PROJECT_CHARTER.md](docs/PROJECT_CHARTER.md)** — for purpose / scope.
5. **[docs/DECISIONS.md](docs/DECISIONS.md)** — for accepted architectural decisions.
6. **[docs/ROADMAP.md](docs/ROADMAP.md)** — for intended future sequencing.

**Do not assume a roadmap or architecture item is implemented just because it is written
down.** Verify against code. Documentation describes intent and known state; code is the
truth for what exists.

---

## 3. Rules of engagement

- **Verify current repository state before implementing.** Re-run `git status` / `git diff`;
  do not rely on a stale mental model.
- **Preserve existing unrelated working-tree changes.** If `git status` shows edits you did
  not make, do not discard, revert, or overwrite them. If they conflict with your task, stop
  and ask.
- **Stay in phase.** Work only on the current phase's next task in
  [CURRENT_STATE.md](docs/CURRENT_STATE.md) unless explicitly told otherwise. Check
  [ROADMAP.md](docs/ROADMAP.md) for dependencies before advancing. Agents may run AWS CLI
  commands only when the operator explicitly authorizes Phase 2A.1 discovery, only
  read-only commands, and only under the read-only discovery profiles
  (`cloudguard-readonly-mgmt`, `cloudguard-readonly-security`, `cloudguard-readonly-lab`,
  each backed by the `CloudGuardReadOnly` permission set). All other AWS
  commands stay forbidden unless explicitly requested.
- **Do not silently reverse an Accepted decision** in [DECISIONS.md](docs/DECISIONS.md). To
  change one, add a superseding entry and update affected docs.
- **Distinguish implementation from planned architecture** in everything you write.
- **Respect lifecycle and cost boundaries.** Persist governance, IAM, shared security
  infrastructure, retained logs, production monitoring, and production workloads.
  Use temporary resources for Lab and where practical for Development and QA. Keep
  Lab teardown scoped to the runtime root. Favor on-demand services and preserve the
  no-NAT design for the Phase 1 runtime.
- **Keep administration private.** Use SSM for the Wazuh host and dashboard. Public
  production website entry points follow the approved workload design.
- **Avoid unnecessary abstractions.** Add a Terraform root only when there's a concrete
  reason (the four that exist — `terraform/wazuh-project/` (Lab runtime, disposable),
  `terraform/wazuh-runtime-identity/` (Lab EC2 IAM identity, persistent),
  `terraform/packer-build/` (Security build network, persistent),
  `terraform/wazuh-artifacts/` (Security ECR/S3, persistent) — are justified by materially
  different lifecycles and account ownership: [docs/DECISIONS.md](docs/DECISIONS.md) D-012,
  D-016, D-018. The run-once-per-account `terraform/bootstrap/state-backend/` root is justified
  by D-026. The two persistent organization-trail roots, `terraform/org-trail/log-bucket/`
  (Security) and `terraform/org-trail/trail/` (Management), are justified by D-025 and their
  different owning accounts. The persistent `terraform/organization/structure/` root
  (Management: OUs and member-account placement) is justified by D-027). No speculative modules/wrappers, no provider-alias "apply everything at
  once" refactor, and no circular dependency between roots (D-018) — each root's inputs come
  only from roots applied strictly before it.
- **Do not deploy or spend without being asked.** No `terraform apply`/`destroy`, Packer
  build, ECR push, or other AWS mutation unless the task explicitly calls for it.

---

## 4. End-of-work requirement (continuity)

Before you finish a **substantial** development task, you **must** update
[docs/CURRENT_STATE.md](docs/CURRENT_STATE.md) so that whoever picks the work up next — with
no context beyond this repository — is not misled. Update its Snapshot plus:

- work completed;
- work left incomplete;
- new or resolved blockers;
- relevant changed files;
- the next logical task and its prerequisites;
- any assumptions worth recording for whoever continues.

Also update, when applicable:

| If you changed... | Update |
| --- | --- |
| An architectural decision (or made a new one) | [docs/DECISIONS.md](docs/DECISIONS.md) |
| The architecture materially (new components, changed data flow) | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Phase scope or item status | [docs/ROADMAP.md](docs/ROADMAP.md) |
| Operational steps (a step became operational, commands changed) | [docs/RUNBOOK.md](docs/RUNBOOK.md) |
| The high-level project summary or current/target split | [README.md](README.md) |

You do **not** need doc updates for trivial edits (typos, formatting, comments). You **do**
need them whenever skipping the update could cause the next person to misunderstand project
state.

Do not commit unless explicitly asked. When you do, keep documentation updates in the same
commit/PR as the implementation change they describe.

---

## 5. Fast facts

Stable facts only. **Volatile state — current phase, exact next task, active blockers, open
decisions — lives solely in [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md); do not copy it
here.**

| | |
| --- | --- |
| Project | CloudGuard — Secure Cloud Platform Engineering / `cloud-secops-lab` |
| Region | `us-east-2` · runtime VPC `10.0.0.0/16` / subnet `10.0.1.0/24` · build VPC `10.10.0.0/24` |
| Accounts | Six-account target (D-020). Existing Phase 1 Terraform roots use their owning account's SSO profile. See [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md) for deployed state. |
| Access model | IAM Identity Center permission sets; AWS Systems Manager (Session Manager + port forwarding) for host admin; no public admin |
| Lifecycle | Disposable Lab runtime runs deploy → test → validate → document → destroy. Persistent governance, production, and shared security resources have independent lifecycles (D-021). |
| Terraform roots | [terraform/wazuh-project/](terraform/wazuh-project/) (disposable Wazuh runtime — **Lab**) · [terraform/wazuh-runtime-identity/](terraform/wazuh-runtime-identity/) (persistent Lab EC2 IAM identity — **Lab**, D-018) · [terraform/packer-build/](terraform/packer-build/) (persistent Packer build network — **Security**, D-012) · [terraform/wazuh-artifacts/](terraform/wazuh-artifacts/) (persistent ECR/S3 — **Security**, D-016) · [terraform/bootstrap/state-backend/](terraform/bootstrap/state-backend/) (per-account state bucket, run once per account, D-026; applied in Security, Lab and Management) · [terraform/org-trail/log-bucket/](terraform/org-trail/log-bucket/) (persistent organization trail log bucket — **Security**, D-025, applied) · [terraform/org-trail/trail/](terraform/org-trail/trail/) (persistent organization trail — **Management**, D-025, applied) · [terraform/organization/structure/](terraform/organization/structure/) (persistent OUs and imported member-account placement — **Management**, D-023/D-027, applied; the organization resource itself stays out of Terraform). Apply order for the interdependent ones: identity → artifacts → runtime, and log-bucket → trail → organization structure (D-018, one-directional). |
| Current phase / next task / blockers / open decisions | **See [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md)** |
| Roadmap + status model | [docs/ROADMAP.md](docs/ROADMAP.md) |
| Not part of the MVP at all | malware-analysis pipeline, vulnerability-management platform ([charter non-goals](docs/PROJECT_CHARTER.md#11-non-goals-and-deferred-scope)) |
| Deferred for the current phase (may return later) | public Wazuh dashboard (ALB/ACM), multi-AZ/HA Wazuh — [docs/DECISIONS.md](docs/DECISIONS.md) |

---

## 6. Tool-specific instruction files

Some editors and assistant tools look for their own instruction file at the repository root.
Any such file (for example `CLAUDE.md`) should do nothing more than point back to this
document and hold setup details specific to that one tool. Shared project guidance stays
here and in `docs/`; it is not duplicated into tool files.
