# Docs structure

How this repo's documentation is organized, and where each kind of content belongs.

## Principles
1. **Document what runs today.** Plans go in `ROADMAP.md`. Nothing describes a feature that isn't in the code.
2. **One purpose per page.** A page is a how-to, a reference or an explanation. Don't mix them (see [Diátaxis](https://diataxis.fr)).
3. **Operate first.** A stranger should be able to deploy, roll back, debug an alert and restore the DB using only these docs.
4. **Evidence over adjectives.** Back every claim with a number, a command output or a link.
5. **No interview prep in the repo.** Q&A and STAR stories live in private notes.

## Layout
```
README.md                  What it is · status · known limitations · quick start · links
docs/
├── STRUCTURE.md           This file
├── ROADMAP.md             Phases, proofs, status
├── JOURNAL.md             Session log
├── architecture.md        What is deployed and how the pieces connect   ← templates/architecture.md
├── operations.md          Routine procedures (deploy, rollback, restore, rebuild) ← templates/operations.md
├── slo.md                 SLIs, targets, burn-rate alerts, budget policy ← templates/slo.md
├── components/            One short page per component: how it's set up HERE + troubleshooting
├── adr/                   Architecture Decision Records                ← templates/adr.md
├── runbooks/              One page per alert; linked from runbook_url  ← templates/runbook.md
├── experiments/           Chaos experiments (hypothesis before injection) ← templates/chaos-experiment.md
├── postmortems/           Incidents and failed experiments             ← templates/postmortem.md
├── evidence/              Proof per phase (see evidence/README.md)
└── templates/             Blank templates; copy, don't edit
```
Create each file or folder when the first real content for it exists. Don't add empty pages.

### What a `components/*.md` page contains (1–3 screens)
1. **How it's set up here**: files, key settings and *why* (link the ADR).
2. **How to verify it works**: commands + expected output.
3. **Troubleshooting**: only issues actually hit, written as symptom → cause → fix.
4. **Known gaps**: link the roadmap phase that closes each one.

## Definition of done for a roadmap phase (docs side)
- [ ] The `components/` page for that area reflects the new state
- [ ] An ADR exists for each non-obvious choice made in the phase
- [ ] Every new alert has a runbook, and its `runbook_url` points to it
- [ ] `operations.md` has any new procedure, with "last run" filled in
- [ ] Evidence is captured and linked from `ROADMAP.md`
