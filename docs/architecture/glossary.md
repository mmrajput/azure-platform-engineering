# Glossary

*Owner: Mahmood Rajput · Status: built*

The ID schemes, step names and acronyms used across this repository, in one place. Each entry says what the term means and where to find the full definition. For the design itself, start with the [architecture index](README.md).

## Requirement prefixes

Defined in [00-requirements.md](00-requirements.md), the traceability yardstick. Every design decision, ADR and fix traces to one of these IDs.

| Prefix | Meaning | Example | Section |
| --- | --- | --- | --- |
| FR | Functional requirement: what the platform does for application teams | FR-04 secrets reach workloads without credentials in Git | 4 |
| NFR | Non-functional requirement: a measurable target such as availability, recovery time, load, latency or data residency | NFR-06 data residency | 5 |
| CR | Compliance requirement: a regulation or standard the platform must support | CR-03 DORA | 6 |
| OR | Operating model requirement: how the platform is run, supported and changed | OR-03 change management | 8 |
| CON | Constraint: a fixed boundary on the design | CON-03 the €500 hard budget | 9 |

Two related ID schemes live in the same file: `A-nn` marks an assumption decided by the engineer (section 11), and the Gaps table (section 10) lists open questions.

## Other ID schemes

| Scheme | Meaning | Where |
| --- | --- | --- |
| ADR nnnn | Architecture decision record. Each holds a Decision and its Consequences, and is decided by the engineer | [`docs/adr/`](../adr/) |
| TB-nn | Trust boundary: a place where data or control crosses between zones of different trust | [22-threat-model.md](22-threat-model.md), section 4 |
| TM-nn | Threat model entry: one threat on a trust boundary, with its STRIDE category, rating, disposition and control | [22-threat-model.md](22-threat-model.md), section 6 |
| SA-nn | Finding from the independent 2026-12 SA review (the source doc does not expand "SA"), triaged against the two-Edition model | [`2026-12-azure-sa-triage.md`](../review/2026-12-azure-sa-triage.md) |
| AB#nn | Azure DevOps work item. A branch is named `feature/AB<id>-name` and its PR says `Fixes AB#<id>` | [09-delivery-workflow.md](09-delivery-workflow.md) |
| Phase 1a to 6 | Delivery phases, each released as a version tag | [19-delivery-plan.md](19-delivery-plan.md) |

## Bootstrap steps

Steps `B1` to `B10` are the first-time order on a fresh tenant. They are defined in [bootstrap.md](bootstrap.md).

| Step | What happens | Who runs it |
| --- | --- | --- |
| B1 | Azure sign-up, owner account, two break-glass accounts with passkeys | Engineer, by hand |
| B2 | `az login` and export of the subscription ID | Engineer, by hand |
| B3 | Claude Code configuration (`CLAUDE.md`, `.claude/`, `.mcp.json`) | Engineer, by hand |
| B4 | `terraform/bootstrap`: plain Terraform with local state creates the state storage account | Engineer |
| B5 | Migrate the bootstrap state into the new account | Engineer |
| B6 | `_global/foundation` through Terragrunt | Engineer |
| B7 | `_global/monitoring`: Log Analytics workspace with its daily cap | Engineer |
| B8 | `_global/governance`: management groups, Azure Policy, exemption, Entra groups, PIM eligibilities, break-glass | Engineer |
| B9 | Wait about 30 minutes for policy to take effect | Engineer |
| B10 | Phases 1a to 2 are complete; normal sessions can start | — |

## Platform terms

| Term | Meaning |
| --- | --- |
| Base Edition | The small but faithful slice of the full design that this repository builds. Resources carry `edition = base`. See [ADR 0001](../adr/0001-base-and-enterprise-editions.md) |
| Enterprise Edition | Components added one at a time for a real customer requirement. Documented here, not built. See [enterprise-components.md](enterprise-components.md) |
| Seam | A module input or setting that an Enterprise Edition component will plug into, tested in the Base Edition module |
| Creation-time decision | A choice that cannot change after a resource exists, such as the AKS pod CIDR. Recorded in the register in [enterprise-components.md](enterprise-components.md) |
| Persistent layer | The `_global` stacks (`foundation`, `governance`, `monitoring`), the Key Vaults and the state account. They survive teardown. See [05-iac-terragrunt.md](05-iac-terragrunt.md) |
| Session | One period of running the platform. The hub and spokes are built at the start and destroyed at the end. See [06-deployment-control.md](06-deployment-control.md) |
| Hub and spoke | The network layout: a shared hub network peered with one spoke network per environment. See [03-networking.md](03-networking.md) |
| Stack | One folder with a `terragrunt.hcl`, such as `network`. Whether it deploys is decided in `env.hcl`. Terragrunt calls this a "unit" and uses "stack" for a set of units; these docs say "stack" for the single folder, and the design does not use `terragrunt.stack.hcl` files |
| GitOps Bridge | The pattern that passes Azure values to Kubernetes as annotations on the ArgoCD cluster secret. See [08-deployment-workflow.md](08-deployment-workflow.md) |

## Acronyms

**Azure and Kubernetes**

| Acronym | Meaning |
| --- | --- |
| ACR | Azure Container Registry |
| AGC | Application Gateway for Containers, the ingress for the clusters |
| ALB controller | The in-cluster controller that manages AGC |
| AKS | Azure Kubernetes Service |
| AMG | Azure Managed Grafana |
| ARM | Azure Resource Manager, the control plane API |
| CNI | Container Network Interface; AKS uses Azure CNI Overlay for pod networking |
| CSI | Container Storage Interface; the Secrets Store CSI driver mounts Key Vault secrets into pods |
| KEDA | Kubernetes Event-driven Autoscaling |
| LAW | Log Analytics workspace |
| NSG | Network security group |
| PIM | Privileged Identity Management: just-in-time elevation of Entra roles |
| RBAC | Role-based access control |
| UDR | User-defined routing, used to force egress through a firewall |
| WAF | Web application firewall |

**Networking**

| Acronym | Meaning |
| --- | --- |
| ACL | Access control list |
| BYO | Bring your own, as in a customer-supplied virtual network |
| CIDR | Classless inter-domain routing, the `10.0.0.0/16` address notation |
| DNS | Domain Name System |
| FQDN | Fully qualified domain name |
| NAT | Network address translation; the NAT Gateway gives clusters a fixed outbound address |
| SNAT | Source network address translation |
| TLS | Transport Layer Security |
| VPN | Virtual private network |

**Identity, security and supply chain**

| Acronym | Meaning |
| --- | --- |
| CMK | Customer-managed key |
| CSPM | Cloud security posture management |
| MFA | Multi-factor authentication |
| OIDC | OpenID Connect; GitHub Actions uses it to sign in to Azure without stored secrets |
| SBOM | Software bill of materials |
| SIEM | Security information and event management |
| SLSA | Supply-chain Levels for Software Artifacts |
| SSO | Single sign-on |
| STRIDE | The threat categories used in the threat model: spoofing, tampering, repudiation, information disclosure, denial of service, elevation of privilege |

**Operations and data**

| Acronym | Meaning |
| --- | --- |
| APQ | Automatic Persisted Queries, a GraphQL feature that lets catalog requests be cached |
| FTS | Full-text search |
| LRS, ZRS, GZRS | Storage redundancy: locally, zone, and geo-zone redundant |
| MTTR | Mean time to recover |
| PITR | Point-in-time restore |
| RPO | Recovery point objective: how much data loss is acceptable |
| RTO | Recovery time objective: how long recovery may take |
| SLA | Service level agreement |
| SLO | Service level objective |
| SKU | Stock keeping unit: the size or tier of an Azure resource |
| SRE | Site reliability engineering |
| WAL | Write-ahead log |

**Tooling**

| Acronym | Meaning |
| --- | --- |
| MCP | Model Context Protocol; how Claude Code talks to Azure DevOps |
| OCI | Open Container Initiative; the format for images and Helm charts in a registry |
| OPA | Open Policy Agent; Conftest runs its Rego policies |

**Regulation and standards**

| Acronym | Meaning |
| --- | --- |
| BAIT, VAIT | BaFin's IT requirements for banks and for insurers; DORA replaced them for DORA-regulated firms from 17 January 2025 (see CR-03, CR-04) |
| BSI | The German Federal Office for Information Security |
| DORA | Digital Operational Resilience Act (EU 2022/2554) |
| DSGVO | The German name for the GDPR (EU 2016/679) |
| ICT | Information and communication technology |
| ISO | International Organization for Standardization; ISO 27001 is the information security standard |
| KRITIS | German critical infrastructure rules |
| NIS2 | EU directive on network and information security |
