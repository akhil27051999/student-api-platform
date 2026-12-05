# Architecture

<!--
Copy to docs/architecture.md. Describe what is deployed TODAY. Planned work belongs
in ROADMAP.md. Keep one diagram per view, and keep each view to one screen.
-->

## Context
<!-- One paragraph: what the system does, for whom, and what it depends on outside itself. -->

## Components
| Component | Runs as | Namespace / node | Purpose | Source |
|---|---|---|---|---|
| | Deployment / StatefulSet / DaemonSet | | | `helm/...` |

## Request path
<!-- Diagram + numbered steps: client → ingress/service → pod → DB, and what happens at each hop. -->

## Delivery path
<!-- Commit → CI → registry → Git tag bump → ArgoCD → cluster. Who or what has write access at each step. -->

## Secrets path
<!-- Where each secret lives, how it reaches the pod, and how it gets rotated. -->

## Observability path
<!-- Metrics, logs (and traces): what scrapes or ships what, where it's stored, and where alerts go. -->

## Failure domains
| If this fails | Impact | Detected by | Recovery |
|---|---|---|---|
| | | | |

## Known limitations
<!-- The honest list. Interviewers respect it; it also keeps the README truthful. -->
- 

## Decisions
<!-- Links to the ADRs that shaped this design. -->
- 
