# Infrastructure deployment workflow

*Overview diagrams · Status: planned, nothing past phase 1a is built · Sources: [06-deployment-control.md](../architecture/06-deployment-control.md), [08-deployment-workflow.md](../architecture/08-deployment-workflow.md), [bootstrap.md](../architecture/bootstrap.md), [11-security.md](../architecture/11-security.md), [ADR 0010](../adr/0010-delivery-scope.md), [ADR 0019](../adr/0019-global-state-and-plan-access.md)*

**Base Edition only.** The diagrams show one subscription, session-based hub and dev environments, and prod as design plus one recorded walkthrough ([ADR 0010](../adr/0010-delivery-scope.md)). Enterprise Edition changes values, not the workflow: one subscription and state account per environment, continuous prod, a QA environment. Those components are described in [enterprise-components.md](../architecture/enterprise-components.md) and are not drawn here.

These diagrams show how infrastructure gets from a Git change to Azure and Kubernetes. They summarize the design and copy no facts of their own: if a diagram and an architecture file disagree, the architecture file wins.

## 1. End to end

Three paths: a one-time bootstrap by the engineer, the pull request path every change takes, and the session path that builds and tears down the environments.

```mermaid
flowchart TB
    subgraph ONCE["Once per tenant, by the engineer, locally"]
        direction TB
        B1["Tenant, break-glass accounts,<br/>Claude Code config"]
        B2["terraform/bootstrap<br/>state account and four containers"]
        B3["_global stacks<br/>foundation, monitoring, github, governance<br/>persistent, never destroyed"]
        B1 --> B2 --> B3
    end

    subgraph CHANGE["Every change, through GitHub"]
        direction TB
        C1["Branch feature/AB id-name<br/>PR with Fixes AB id"]
        C2["Checks: fmt, validate, TFLint, Checkov,<br/>terraform test, Conftest, check-units"]
        C3["Plan on the PR<br/>CI for hub, dev, prod<br/>local summary for _global"]
        C4["Self-review, engineer merges to main"]
        C1 --> C2 --> C3 --> C4
    end

    subgraph SESSION["Each working session"]
        direction TB
        S1["up.sh starts the up workflow"]
        S2["hub network, shared-services<br/>GitHub-hosted runner"]
        S3["hub mgmt-cluster, alerts<br/>hub runner"]
        S4["dev stacks: network, aks, ingress,<br/>postgres, storage<br/>hub runner"]
        S5["dev argocd-registration<br/>writes the cluster secret"]
        S6["ArgoCD syncs add-ons and workload"]
        S7["Smoke tests"]
        S8["down.sh: drift plan,<br/>then destroy in reverse order"]
        S1 --> S2 --> S3 --> S4 --> S5 --> S6 --> S7 --> S8
    end

    PROD["Prod: apply workflow, one stack per job<br/>gated GitHub environment<br/>design and one recorded walkthrough, ADR 0010"]

    B3 -->|"CI identities, resource groups,<br/>Log Analytics, Key Vaults"| SESSION
    C4 -->|"terraform/** changes"| S1
    C4 -->|"gitops/** changes"| S6
    C4 -->|"apply workflow, one stack"| PROD

    classDef manual fill:#fef3c7,stroke:#b45309
    classDef git fill:#e6f1fb,stroke:#185fa5
    classDef tg fill:#efedff,stroke:#7c3aed
    classDef cd fill:#e1f5ee,stroke:#0f6e56
    class B1,B2,B3 manual
    class C1,C2,C3,C4 git
    class S1,S2,S3,S4,S5,S7,S8,PROD tg
    class S6 cd
```

## 2. Who applies what, and with which identity

```mermaid
flowchart LR
    ENG["Engineer<br/>own Azure login"]
    GHA["GitHub Actions<br/>OIDC token, no stored secret"]
    CLAUDE["Claude Code<br/>sp-claude-reader, read only"]

    G["terraform/bootstrap and _global/*<br/>state: tfstate-global"]
    HUB["hub stacks<br/>state: tfstate-hub"]
    DEV["dev stacks<br/>state: tfstate-dev"]
    PRD["prod stacks<br/>state: tfstate-prod"]
    K8S["Kubernetes objects in gitops/<br/>owned by ArgoCD"]

    ENG -->|"plan and apply"| G
    GHA -->|"mi-ci-hub, mi-ci-hub-plan"| HUB
    GHA -->|"mi-ci-dev, mi-ci-dev-plan"| DEV
    GHA -->|"mi-ci-prod gated, mi-ci-prod-plan"| PRD
    CLAUDE -.->|"local plan, read only"| HUB
    CLAUDE -.->|"local plan, read only"| DEV
    HUB -->|"cluster secret annotations<br/>GitOps Bridge"| K8S
    DEV -->|"cluster secret annotations<br/>GitOps Bridge"| K8S

    classDef manual fill:#fef3c7,stroke:#b45309
    classDef tg fill:#efedff,stroke:#7c3aed
    classDef cd fill:#e1f5ee,stroke:#0f6e56
    class ENG,G manual
    class GHA,HUB,DEV,PRD tg
    class K8S cd
```

Also in CI: `mi-ci-integration` (module tests that really apply, in `rg-ci-test`), `mi-ci-release` (signs and pushes images to ACR) and `mi-ci-leftover` (reads resources and costs). None of the three applies Terraform stacks.

## 3. One session, in order

```mermaid
sequenceDiagram
    actor E as Engineer
    participant GH as GitHub Actions
    participant HR as Hub runner
    participant AZ as Azure
    participant AC as ArgoCD

    E->>GH: scripts/up.sh all
    GH->>AZ: apply hub network and shared-services, GitHub-hosted runner
    AZ-->>GH: network, ACR, Key Vault endpoint, hub runner exist
    GH->>HR: remaining stacks run on the hub runner
    HR->>AZ: apply hub mgmt-cluster, installs ArgoCD once
    HR->>AZ: apply dev network, aks, ingress, postgres, storage
    HR->>AZ: apply dev argocd-registration
    AZ-->>AC: cluster secret with annotations
    AC->>AC: ApplicationSets deploy add-ons and workload
    HR->>AZ: smoke tests
    E->>GH: scripts/down.sh all
    GH->>HR: drift plan, then destroy in reverse order
    HR->>AZ: registration first, wait for ArgoCD cleanup, then the rest
    AZ-->>E: down workflow fails if any resource is left
```

## Notes

- **Not built yet.** Phase 1a built the state account, the base workflows and the Claude Code setup. Everything else in these diagrams is design.
- **Open design points.** Whether the apply path through the hub runner works reliably is untested; a spike at the start of phase 3 is suggested. Plan jobs use the separate `mi-ci-<env>-plan` identities with Reader rights, decided in ADR 0020.
- **Phase 1b** builds the `_global` foundation and monitoring stacks, the GitHub stack, the network module and the Conftest test data. No session runs yet.
