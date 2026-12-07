# Automated Remediation

**Enterprise Edition component: documented, built per customer requirement.** When something breaks, the platform fixes simple problems by itself, and an AI agent investigates the rest and suggests a fix. A human approves anything risky. The core platform's alerting (see [Observability](12-observability.md)) is designed so this can be added without changing it: every alert already goes to a webhook receiver.

```mermaid
%%{init: {"theme": "base", "themeVariables": {"fontSize": "16px", "lineColor": "#64748b"}}}%%
flowchart LR
    DATA[Prometheus · Loki · Tempo]
    AM[Alertmanager]
    ROUTER{Known problem?}
    RUN[Runbook automation<br/>fixes it]
    AGENT[AI agent<br/>investigates]
    HUMAN([Engineer approves<br/>in Teams])
    TICKET[(Azure DevOps ticket<br/>+ postmortem draft)]

    DATA -->|alert| AM --> ROUTER
    ROUTER -->|yes| RUN
    ROUTER -->|no| AGENT
    AGENT -->|safe fix| RUN
    AGENT -->|risky fix| HUMAN --> RUN
    RUN --> TICKET

    classDef obs fill:#1d4ed8,stroke:#1e3a8a,stroke-width:2px,color:#ffffff,font-weight:bold
    classDef act fill:#15803d,stroke:#14532d,stroke-width:2px,color:#ffffff,font-weight:bold
    classDef ai fill:#6d28d9,stroke:#4c1d95,stroke-width:2px,color:#ffffff,font-weight:bold
    classDef hum fill:#b45309,stroke:#78350f,stroke-width:2px,color:#ffffff,font-weight:bold
    class DATA,AM,ROUTER obs
    class RUN,TICKET act
    class AGENT ai
    class HUMAN hum
```

## How it works

1. **Detect:** Prometheus and Loki rules raise an alert when users are affected, for example slow checkout or many errors; Azure Monitor alerts do the same for Azure resources such as PostgreSQL (see [Observability](12-observability.md)).
2. **Route:** a known problem goes straight to a runbook; an unknown one goes to the AI agent.
3. **Investigate:** the agent (HolmesGPT or Claude) reads metrics, logs, traces and recent deployments, and writes down the likely cause.
4. **Fix:** safe fixes run automatically; risky ones wait for one click from an engineer.
5. **Record:** every action becomes a ticket with the evidence and the result.

## What the agent may do

| Level | Examples |
| --- | --- |
| Automatic | Restart a stuck pod, scale within fixed limits, move work off a broken node, refresh a secret |
| Needs approval | Roll back a release (as a Git pull request, so ArgoCD keeps control); restart the built-in PgBouncer (an Azure operation, run by a runbook with its own scoped identity). **PostgreSQL failover is not on this list:** zone-redundant HA (Enterprise Edition component) handles zone failover automatically and a forced manual failover is a drill, not a reactive remediation. |
| Never | Delete data, change the database schema, run Terraform, change access rights |

## Database connection problems

The agent checks the usual causes in order:

1. **Name lookup:** does the database address resolve to its private IP?
2. **Network:** is port 5432 (or 6432 for PgBouncer) reachable, or is a network policy or the firewall blocking it?
3. **Login:** did a password or identity token expire? If so, reload the secret from Key Vault and restart the pods.
4. **Too many connections:** is the pool full? If so, propose scaling down the busiest service or restarting PgBouncer, for approval.
5. **Database itself:** is Azure doing a failover? If so, wait and retry — the agent never *triggers* a failover, it only observes. Zone-redundant HA (Enterprise) does its own failover; otherwise call an engineer.

**Safety rules:** the agent has read-only access except for the listed actions, may act only a few times per hour, stops if errors rise after a fix, and can be switched off with one setting. Start in read-only mode and allow automatic fixes only once its diagnoses prove reliable.

**Prompt injection:** the agent reads logs, and logs contain text an attacker controls, such as request paths, user agents and form input. Every proposed action is checked by a policy outside the model (OPA) against the table above before it runs, and no action is ever derived from log content alone. See [Security](11-security.md).

**Cost:** for this project the agent runs only during sessions, so its cost is the few incidents triggered on purpose, roughly €0.50–5 of model usage each. A customer running it continuously should budget for extra compute, model usage and the engineering time to tune alerts and runbooks; that estimate belongs in a customer proposal, not here.
