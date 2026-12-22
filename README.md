# LearningSteps on AWS

A rebuild of the **LearningSteps** learning-journal API (FastAPI + PostgreSQL) on Amazon Web
Services, as a translation exercise: take an architecture that was designed for Azure and
rebuild it with the AWS services that correspond to it — then write down what changed, what did
not, and why.

The two source projects are the earlier stages of the same course:

| Source project | Stage | What it was |
|---|---|---|
| `learningsteps-terraform` | Lockdown | One Ubuntu VM behind NPMplus, CrowdSec and oauth2-proxy; private PostgreSQL; Key Vault; Log Analytics + Sentinel with an automatic IP-block playbook; VNet flow logs. 17 security findings, F-01…F-17. |
| `evolution` | Evolution | AKS with Entra ID authentication and workload identity; ACR; Key Vault through the CSI driver; PostgreSQL; Prometheus + Grafana; GitHub Actions deploying with an OIDC federated credential. |

This project takes the **structure of Evolution** and the **security posture of Lockdown**, and
expresses both in AWS.

---

## Status

| Phase | Content | State |
|---|---|---|
| 0 | Foundations: state bucket, budget, anomaly detection, audit trail | done |
| 1 | Network baseline: VPC, subnets, security groups, flow logs | planned |
| 2 | Identity and secrets: IAM roles, KMS, Secrets Manager, Cognito | planned |
| 3 | Data layer: RDS PostgreSQL, least-privilege role, migration | planned |
| 4 | Compute and edge: EC2, Elastic IP, Caddy with a real TLS certificate, CrowdSec | planned |
| 5 | Observability and detection: CloudWatch logs, metrics, alarms | planned |
| 6 | Response automation: automatic containment of an attacking IP | planned |
| 7 | CI/CD: build, scan, push to ECR, deploy with OIDC | planned |
| 8 | Documentation: this file, completed | in progress |

---

## Architecture

The target architecture; the status table above shows which parts exist already.

```mermaid
flowchart TB
    user(["Browser"])
    gha(["GitHub Actions"])
    entra(["Microsoft Entra ID"])

    subgraph aws["AWS account (shared cohort), eu-central-1"]
        subgraph vpc["VPC 10.20.0.0/16, two availability zones"]
            subgraph public["Public subnet"]
                subgraph ec2["EC2 t3.micro + Elastic IP"]
                    caddy["Caddy<br/>TLS, rate limits"]
                    waf["CrowdSec + OWASP CRS<br/>WAF"]
                    api["LearningSteps API<br/>127.0.0.1 only"]
                    agent["CloudWatch Agent"]
                end
            end
            subgraph private["Private subnet, no internet route"]
                rds[("RDS PostgreSQL")]
            end
        end

        cognito["Cognito user pool"]
        secrets["Secrets Manager + KMS"]
        ecr["ECR"]
        logs["CloudWatch<br/>logs, metrics, alarms"]
        block["EventBridge + Lambda<br/>auto-block"]
    end

    user -->|"HTTPS 443, HTTP 80"| caddy
    caddy --> waf --> api
    api -->|"5432, edge security group only"| rds
    api -->|"OIDC sign-in"| cognito
    cognito -->|"federation"| entra
    api -->|"database credentials"| secrets
    agent --> logs
    vpc -.->|"flow logs"| logs
    logs -->|"alarm"| block
    block -.->|"deny the attacking address"| public
    gha -->|"OIDC role, push image"| ecr
    ecr -->|"pull image"| ec2
```

The application layer is the FastAPI service from the source projects. The authentication module
is the one thing that changes in the code: `api/entra.py` (Microsoft Entra ID) becomes an OIDC
client for Amazon Cognito, and everything else — sessions, roles, throttling, the audit log, the
metrics endpoint — stays as it was.

---

## Azure → AWS: what maps onto what

| Concept | Azure (source) | AWS (this project) |
|---|---|---|
| Resource grouping | Resource Group | *No equivalent.* Account-wide namespaces, a name prefix (`ls-<owner>-<env>`) and mandatory tags instead |
| Virtual network | VNet + subnets + NSG | VPC + subnets + security groups |
| Virtual machine | Azure VM | EC2 `t3.micro` |
| Container registry | ACR | Amazon ECR |
| Workload identity | Managed identity / Workload Identity | IAM role + EC2 instance profile |
| Human sign-in | Microsoft Entra ID | Amazon Cognito (app-side OIDC) |
| SSH | Entra ID SSH extension | EC2 Instance Connect / SSM Session Manager — no inbound port at all |
| Secrets | Key Vault | Secrets Manager + customer-managed KMS key |
| Database | PostgreSQL Flexible Server, delegated subnet | RDS for PostgreSQL, DB subnet group, no public IP |
| Private DNS | Private DNS zone + VNet link | *Not needed* — RDS resolves by its own endpoint |
| TLS | NPMplus + Let's Encrypt | Caddy + Let's Encrypt **IP** certificate (`shortlived` profile, 160 h) |
| WAF | CrowdSec AppSec + OWASP CRS | CrowdSec + OWASP CRS (self-hosted, as before) |
| Load balancing | *none* — Caddy in front of the app | *none* — Caddy in front of the app |
| Monitoring | Log Analytics + Azure Monitor Agent | CloudWatch Logs + CloudWatch Agent |
| Detection | Sentinel analytic rules (KQL) | CloudWatch metric filters + alarms |
| Response | Logic App playbook (ARM template) | Lambda + EventBridge |
| Network visibility | VNet flow logs + Traffic Analytics | VPC Flow Logs → CloudWatch Logs / S3 |
| CI/CD identity | GitHub OIDC → Entra federated credential | GitHub OIDC → IAM OIDC provider + role |

### Where AWS has no counterpart

These are the differences that cost the most thought, and they belong in the final write-up:

| Azure construct | AWS reality |
|---|---|
| Resource Group | No container object. The scope is the account; names are global and tags carry the attribution |
| Subnet delegation (`Microsoft.DBforPostgreSQL/flexibleServers`) | RDS does not delegate. It uses a DB subnet group plus a security group |
| NSG priority order, "deny wins" | Security groups are unordered: any allow wins. A deny cannot be expressed at all, so an automatic block needs a network ACL or the CrowdSec decision list |
| Service endpoints (`Microsoft.KeyVault`) | VPC interface endpoints — an ENI per AZ, billed per AZ, where the Azure service endpoint was free |
| Key Vault firewall | None. Network restriction is an IAM condition on the secret policy plus the endpoint's security group |
| Entra ID group → app role | IAM groups, or a Cognito group mapped to a role in the application |
| Azure Monitor workspace with per-table retention | CloudWatch log groups with per-group retention |
| Sentinel incident severity taxonomy | Alarm state, and Incident Manager if it is ever needed |
| Resource health / Advisor | AWS Health + Trusted Advisor, both tied to the support plan |

---

## Security findings

The 17 findings of the Lockdown project, restated for AWS. This table is the project's spine:
every control is implemented, and every implementation is verified against a live deployment.

| ID | Finding | AWS control that closes it |
|---|---|---|
| F-01 | SSH open to the internet | No inbound SSH at all: SSM Session Manager. The security group has no rule for port 22 |
| F-02 | Static SSH key only | IAM and SSO for humans, OIDC federation for CI, no long-lived credentials anywhere |
| F-03 | Public database, firewall allows every IP | RDS in private subnets, `publicly_accessible = false`, security group from the instance only |
| F-04 | Database reached over the public internet | RDS inside the VPC; the database has no public endpoint to reach |
| F-05 | API without authentication | App-side OIDC against Cognito; the session and role model of the application is preserved |
| F-06 | No TLS | Let's Encrypt IP certificate on Caddy, HTTP→HTTPS redirect, HSTS |
| F-07 | No WAF | CrowdSec AppSec with the OWASP CRS, plus Caddy rate limits |
| F-08 | API bound to `0.0.0.0` | The container binds to `127.0.0.1`; only Caddy can reach it |
| F-09 | Database password in plaintext | Secrets Manager, `manage_master_user_password`, the least-privilege role's secret fetched at start-up and never written to disk |
| F-10 | Application used the database admin account | A dedicated role with DML rights on `entries` only, created by the migration step |
| F-11 | Default proxy credentials | Caddy's admin API off, probe endpoints answer 404, Cognito's password policy instead of a default account |
| F-12 | Host key verification disabled | No SSH; where it is used, pinned `known_hosts` and `StrictHostKeyChecking=yes` |
| F-13 | Unpinned images and dependencies | Base images pinned by digest, dependencies pinned, Trivy in CI, Dependabot |
| F-14 | No detection or response | Metric filters → alarms → EventBridge → Lambda that blocks the offending address |
| F-15 | Local, unencrypted Terraform state | S3 backend encrypted with SSE-S3, versioning, public access blocked, native S3 locking |
| F-16 | Flat network, machine with a public IP | The database has no public endpoint; the instance is the intentional entry point and its security group admits only what is needed |
| F-17 | Any tenant user could sign in | Cognito app client restricted to the Cybersteps tenant, explicit group→role mapping, per-action authorisation in the application |

---

## Decisions and why

**No Kubernetes.** The EKS control plane is billed at $0.10/hour — $73/month — and cannot be
stopped, only deleted. A managed node group adds at least $35.04/month, because `t3.micro` is
not offered for EKS and the smallest managed instance is `t3.medium`. The k3s alternative costs the
same as this project but makes the student the owner of an unpatched control plane and forces
workload identity to be done by hand. Option A — one EC2 instance — was chosen on its merits.

**No ALB, no CloudFront, no AWS WAF.** There is no domain name, and none will be provided.
ACM issues certificates only for DNS names you own, so an ALB HTTPS listener cannot be configured;
ACM's IP-address certificates are supported only by CloudFront. A self-signed certificate would
put a warning in the browser on every visit, and an ALB in front of Caddy would cost $17.50/month
and perform no function. What remains is exactly what the Azure projects had: Caddy in front of
the application, with a Let's Encrypt certificate. Since there is no domain, the certificate has to
cover the IP address — Let's Encrypt has made short-lived IP certificates generally available
(valid 160 hours), and Caddy requests the `shortlived` profile and renews it automatically.

**The WAF stays self-hosted.** The WAF in the Azure project was CrowdSec, not a managed Azure
WAF, so there is nothing to translate. AWS WAF is the managed alternative and is priced and
documented in the write-up; it can only sit behind an ALB or CloudFront, both of which the missing
domain makes impossible or uneconomic.

**Cognito brokers Entra ID, it does not replace it.** The application signs in through an Amazon
Cognito user pool, and Cognito federates to Microsoft Entra ID as its external identity provider.
The students keep the accounts they already have, and the identity broker is an AWS service. The
Entra app registration is created once, by hand; its client secret goes into Secrets Manager —
in the Azure project the equivalent secret sat in a world-readable environment file, which was
one of that project's findings. Cognito's Amazon-provided domain means no custom domain is
needed, the same way the Let's Encrypt certificate avoids one.

**A shared account changes the rules.** The Cybersteps account holds the whole cohort: five VPCs,
31 IAM roles and a stopped machine belonging to another student already. Every name carries the
owner, every resource carries the mandatory tags, the budget filters on the tag so that it follows
this project and not the cohort, and the teardown script filters by tag rather than by name.

---

## Cost

About **$37 per month** at list price, from a project that does not use a free tier (the account
has none). The single biggest decision was to keep the environment small and stop what can be
stopped.

| Item | $/month |
|---|---|
| EC2 `t3.micro`, running ~22 h/day | 8.03 |
| EBS gp3, 20 GB | 1.90 |
| Elastic IP | 3.65 |
| RDS `db.t4g.micro` + 20 GB storage | 16.61 |
| Secrets Manager (2 secrets) + 3 KMS keys (CloudTrail, flow logs, secrets) | 3.80 |
| CloudWatch logs, metrics, 3 alarms | 2.50 |
| S3 (flow logs, state, artifacts) | 1.00 |
| **Total** | **≈ 37** |

Two things keep billing when the instance is stopped: the **Elastic IP** (charged for as long as it
is allocated) and the **RDS instance** (it can be stopped, but AWS starts it again after 7 days, and
its storage is charged throughout). The budget is set to $40 with notifications at 50 %, 80 % and 100 %, filtered
on the owner tag.

---

## What this repository deliberately does not contain

The repository is **public**, so it is worth being explicit about what stays out of it:

| Not in the repository | Where it lives instead |
|---|---|
| The AWS account id | Masked (`0621…9903`). The real value is in the console and in the state bucket's name |
| The notification e-mail address | `infra/terraform.tfvars`, which is git-ignored. The variable has **no default** on purpose: a default would publish the address of everyone who clones the repository |
| The state backend configuration | `infra/backend.hcl`, git-ignored — it names a bucket that identifies the account |
| Terraform state | The S3 bucket, encrypted and versioned |
| Any AWS credential | There is none. Access is through SSO, and CI authenticates with an OIDC token |
| Secrets, `.env` files, keys | `app/.env-sample` and `app/.env.db-sample` are templates; the real files are git-ignored |

---

## Deploying

```bash
# 1. one-off: the bucket that holds the Terraform state
scripts/bootstrap-state.sh cybersteps          # prints the backend.hcl content

cp infra/backend.hcl.example infra/backend.hcl # then paste the bucket name
terraform -chdir=infra init -backend-config=backend.hcl

# 2. local values that must not be committed
cp infra/terraform.tfvars.example infra/terraform.tfvars   # student_email, owner

# 3. the infrastructure
terraform -chdir=infra plan
terraform -chdir=infra apply

# 4. the application image
aws ecr create-repository --repository-name learningsteps --profile cybersteps
```

Tearing it down:

```bash
scripts/teardown.sh cybersteps               # destroys the database with its data
scripts/teardown.sh --keep-data cybersteps   # takes a database snapshot first
```

The script runs `terraform destroy`, which asks for confirmation and touches only what is in our
state, and then lists anything still tagged as ours — in an account shared with a cohort, "delete
everything" is not a safe instruction.

---

## Repository layout

```
├── README.md            this file — the project documentation
├── app/                 the LearningSteps API and its web frontend
├── caddy/               Caddy built from source, with the rate_limit module
├── infra/               Terraform
│   ├── modules/         one module per concern
│   ├── backend.hcl      state backend configuration (git-ignored)
│   └── *.tf
├── scripts/             bootstrap and teardown
└── docker-compose.yml   local development stack
```

The application runs locally with `docker compose up -d --build`; the Terraform in `infra/` is the
only thing that talks to AWS.

---

## Notes on the working method

The environment is a shared account with real money behind it, so the project keeps three habits:

1. **Everything is tagged.** `Project`, `Owner`, `Environment`, `ManagedBy`, `Course`. It is what
   makes the bill attributable and the teardown safe.
2. **Nothing is created without a reason and a price.** Every line of the estimate in the table
   above was checked against the AWS price list before it was written down.
3. **Every control is verified against the live deployment**, not against the plan. The Azure
   projects found real bugs that way — a playbook that could only ever block one attacker, a
   `terraform apply` that silently un-blocked a real attacker — and those lessons are part of the
   architecture, not just of the write-up.
