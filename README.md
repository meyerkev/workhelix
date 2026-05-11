# tenant-isolation

A Terraform module that provisions the AWS network + IAM scaffolding for **one tenant** in a multi-tenant SaaS environment. Call it once per tenant; outputs feed downstream tenant-team Terraform that creates the actual workloads.

> This is a **code sample**, not production infrastructure. The "What I would add with more time" section spells out the gap.

## Module focus: tenant isolation foundation

I chose to build the **tenant isolation foundation** module: one tenant VPC, tenant-scoped security groups, required tags, and an IAM permissions boundary that downstream workload modules consume.

I chose this focus because multi-tenant isolation is a platform boundary problem before it is an application deployment problem. Compute, databases, queues, and tenant workloads can be layered on top later, but they need a consistent network placement, tagging contract, and IAM boundary first. This module is intentionally the producer side of that contract.

## Evaluation notes

- **Module structure and reusability:** the module exposes a small required surface (`tenant_id`) with optional VPC, subnet, NAT, DNS, egress, naming, and tagging controls for advanced callers.
- **Variable design:** every input has an explicit type, description, default where appropriate, and validation for high-risk values such as tenant IDs, prefixes, CIDRs, connectivity modes, and AZ counts.
- **Security considerations:** the module includes private-by-default networking, self-referencing tenant security groups, explicit required tags, and a permissions boundary. The README also calls out what is not fully enforced without SCPs or service-specific policies.
- **Code organization and naming:** interview-required files are kept at the module root; examples are self-contained; names default to `tenant-<tenant_id>-...` and can be overridden through `name_prefix`.
- **Documentation quality:** this README explains the module focus, usage, examples, producer/consumer contract, threat model, trade-offs, future work, and assumptions.

## Usage

```hcl
module "tenant_acme" {
  source = "./modules/tenant-isolation"

  tenant_id    = "acme"
  name_prefix  = "tenant-acme"
  vpc_cidr     = "10.10.0.0/16"
  connectivity = "egress_only"

  additional_tags = {
    cost_center = "eng-platform"
    owner       = "platform-team@example.com"
  }
}
```

Runnable examples are in [`examples/basic`](examples/basic), [`examples/generated`](examples/generated), and [`examples/complete`](examples/complete). Each example is self-contained:

```shell
cd examples/basic
terraform init
terraform plan
terraform apply
```

All examples configure AWS provider `default_tags` from a `local.shared_tags` map. The complete example passes only `local.additional_tags` to the module because the module already owns its required `tenant`, `managed_by`, and `module` tags. Terraform does not expose provider `default_tags` for a child module to read or enforce, so the module still composes explicit tags for the resources it owns.

The module now also creates a tenant CMK, VPC Flow Logs, dedicated NACLs, and the default VPC endpoint set for S3 plus the AWS API endpoints tenant workloads usually need in `isolated` mode: ECR API, ECR DKR, STS, Secrets Manager, SSM, SSMMessages, and EC2Messages.

An illustrative AWS Organizations SCP companion file is included at [`organization_policies.tf.example`](organization_policies.tf.example). It is not applied by this module; my personal AWS account does not have an Organization to attach those policies to.

## Inputs

| Name | Type | Default | Purpose |
|---|---|---|---|
| `tenant_id` | `string` | required | Stable tenant identifier used for tags and IAM boundary conditions |
| `name_prefix` | `string` | `null` | Optional resource name prefix; defaults to `tenant-<tenant_id>` |
| `vpc_cidr` | `string` | `"10.0.0.0/16"` | Tenant VPC CIDR; must be `/20` or larger |
| `availability_zone_count` | `number` | `3` | Number of standard AZs to use when `availability_zones` is not set |
| `availability_zones` | `list(string)` | `null` | Explicit 2-6 AZ names for callers that do not want automatic selection |
| `default_subnet_bits` | `number` | `null` | Integer additional CIDR bits for generated subnets; defaults to `4`, which splits the generated space into four equal quarters |
| `vpc_ipam_pool_id` | `string` | `null` | Optional IPAM pool ID; when set, the VPC CIDR is previewed from IPAM using the prefix length from `vpc_cidr` |
| `public_subnet_cidrs` | `list(string)` | `null` | Explicit public subnet CIDRs; must be `/24` or larger; calculated from `vpc_cidr` when null |
| `private_subnet_cidrs` | `list(string)` | `null` | Explicit private subnet CIDRs; must be `/24` or larger; calculated from `vpc_cidr` when null |
| `database_subnet_cidrs` | `list(string)` | `null` | Explicit database subnet CIDRs; must be `/24` or larger; calculated from `vpc_cidr` when null |
| `enable_dns_hostnames` | `bool` | `true` | VPC DNS hostname support |
| `enable_dns_support` | `bool` | `true` | VPC DNS resolution support |
| `single_nat_gateway` | `bool` | `true` | Cost-oriented NAT default for `egress_only` mode |
| `one_nat_gateway_per_az` | `bool` | `false` | HA-oriented NAT option for `egress_only` mode |
| `map_public_ip_on_launch` | `bool` | `false` | Keeps workloads private by default |
| `vpc_endpoints` | `object` | all supported endpoints enabled | Per-service VPC endpoint selection for `s3`, `ecr_api`, `ecr_dkr`, `sts`, `secretsmanager`, `ssm`, `ssmmessages`, and `ec2messages` |
| `enable_vpc_flow_logs` | `bool` | `true` | Enables VPC Flow Logs for the tenant VPC |
| `vpc_flow_log_destination_type` | `string` | `"cloud-watch-logs"` | Flow log destination type; use `s3` for a cross-account archive |
| `vpc_flow_log_destination_arn` | `string` | `null` | Optional flow-log destination ARN; required when `vpc_flow_log_destination_type = "s3"` |
| `vpc_flow_log_retention_in_days` | `number` | `30` | CloudWatch retention for the default flow-log log group |
| `enable_network_acls` | `bool` | `true` | Enables dedicated NACLs for the public, private, and database subnets |
| `egress_prefix_list_ids` | `list(string)` | `[]` | Optional prefix list IDs allowed by the egress SG in addition to CIDRs |
| `connectivity` | `string` | `"egress_only"` | Either `isolated` or `egress_only` |
| `egress_cidr_blocks` | `list(string)` | `["0.0.0.0/0"]` | IPv4 destinations for the optional egress SG |
| `egress_ipv6_cidr_blocks` | `list(string)` | `["::/0"]` | IPv6 destinations for the optional egress SG |
| `publish_permissions_boundary_ssm_parameter` | `bool` | `false` | Publishes the permissions boundary ARN to SSM Parameter Store for downstream consumers |
| `permissions_boundary_ssm_parameter_name` | `string` | `null` | Optional SSM parameter path; defaults to `/tenant-isolation/<tenant_id>/permissions-boundary-arn` |
| `additional_tags` | `map(string)` | `{}` | Additional business tags; cannot include module-owned `tenant`, `managed_by`, or `module` keys |

## What this creates

| Layer | Resource | Purpose |
|---|---|---|
| Network | 1× VPC sized to `var.vpc_cidr` | L3 boundary - hardest isolation AWS gives short of separate accounts |
| Network | N× public + N× private + N× database subnets across AZs | Three-tier; workloads and databases avoid public subnets |
| Network | NAT gateway (when `connectivity = egress_only`) | Outbound-only internet for private workloads |
| Network | VPC endpoints for S3, ECR, STS, Secrets Manager, and SSM-family services | Lets isolated workloads reach common AWS APIs without traversing NAT or the public internet |
| Network | Dedicated NACLs for public, private, and database subnets | Subnet-level guardrail if an SG is too open |
| Network | VPC Flow Logs | Baseline audit trail for VPC traffic, with CloudWatch Logs or an S3 archive destination |
| Security | Tenant CMK | Encrypts the flow-log log group and optional SSM parameter |
| Security | `internal` security group, self-referenced | Tenant-internal mesh - the actual SG-level isolation primitive |
| Security | `egress` security group | Compose with `internal` for workloads needing internet egress |
| IAM | `tenant_create_tags_policy_arn` | Denies create calls that do not carry the required tenant request tag |
| IAM | `tenant_tag_mutation_policy_arn` | Denies retagging existing resources across tenant boundaries |
| IAM | Permissions boundary policy | Caps every tenant principal's effective permissions to tenant-tagged resources |
| Integration | Optional SSM parameter | Publishes the permissions boundary ARN for downstream Terraform or CI/CD consumers |
| Tags | `tenant`, `managed_by`, `module` on every resource | Tag-based ABAC for the boundary; cost allocation; blast-radius traceback |

## Producer / consumer contract

This module deliberately splits responsibilities. **Read this section before reading the code.**

### What this module produces

- The VPC, subnets, NAT, security groups (the network boundary).
- The **permissions boundary policy** itself - exposed via `output.permissions_boundary_arn`.
- The attachable create-time tag guardrail policy - exposed via `output.tenant_create_tags_policy_arn`.
- The attachable tag-mutation guardrail policy - exposed via `output.tenant_tag_mutation_policy_arn`.
- Optionally, an SSM parameter containing the permissions boundary ARN - exposed via `output.permissions_boundary_ssm_parameter_name`.
- The **required tag map** - exposed via `output.required_resource_tags`.

### What the tenant team consumes

When the tenant team writes their own Terraform to create workloads inside the tenant scope:

1. They MUST attach `module.tenant_X.permissions_boundary_arn` as the `permissions_boundary` on every `aws_iam_role` and `aws_iam_user` they create.
2. They SHOULD attach `module.tenant_X.tenant_create_tags_policy_arn` and `module.tenant_X.tenant_tag_mutation_policy_arn` to the identities that create and mutate tenant resources.
3. They MUST tag every resource with `module.tenant_X.required_resource_tags` (or at minimum the `tenant` key).
4. They place workloads in `module.tenant_X.private_subnet_ids`, stateful services in `module.tenant_X.database_subnet_ids`, and attach `module.tenant_X.internal_security_group_id` as the default SG.

### What the platform team enforces (out of scope for this module)

The producer/consumer contract is voluntary unless **the platform team enforces** it via mechanisms outside this module:

- **SCP** at the org level: `Deny iam:CreateRole/iam:CreateUser` unless `iam:PermissionsBoundary` matches a tenant-boundary ARN.
- **SCP / IAM policy**: `Deny *Create*` unless `aws:RequestTag/tenant` is set and matches the principal's own `aws:PrincipalTag/tenant`.
- **SCP**: `Deny iam:DeleteRolePermissionsBoundary` org-wide as belt-and-suspenders (the boundary itself denies this for tenant principals; the SCP catches platform-admin mistakes).

Without these enforcement mechanisms, this module is *advisory*, not load-bearing. That is intentional - the module is designed to be the **producer half** of a contract that lives larger than itself.

We have also built a sample file for a second organization-level module that could be used to enforce these things.  

## Threat model

### What this defends against

- **Cross-tenant network reachability via SG misconfiguration** - the `internal` SG self-references rather than allowlisting CIDRs, so members of tenant A's SG cannot accidentally allow tenant B in by editing a CIDR.
- **IAM scope creep** - the boundary's tag-conditioned ALLOW means a tenant principal granted `AdministratorAccess` (by mistake or compromise) still cannot touch resources outside its tenant.
- **IAM self-escalation** - explicit DENY on `iam:Put*PermissionsBoundary`, `iam:UpdateAssumeRolePolicy`, etc., so a compromised principal cannot remove its own boundary.
- **Account-wide actions** that bypass tag conditioning (org / billing / support) - explicit DENY.

### What this DOES NOT defend against

- **Data exfiltration through legitimate channels.** A tenant-tagged S3 bucket whose bucket policy allows public read will leak; the IAM boundary doesn't see bucket policies.
- **Services without tag-based ABAC support.** Parts of KMS, S3 object operations, RDS, Secrets Manager, etc. don't fully support `aws:ResourceTag` in their condition keys. A real boundary would also need ARN-allowlist statements for those.
- **Cross-tenant connectivity at higher layers.** SGs prevent IP-level reachability; they don't prevent a tenant workload from calling a public API run by another tenant.
- **Resource enumeration via list operations.** Many `*:Describe*` and `*:List*` actions don't take per-resource conditions; they return the whole account's view.
- **Compromise of the tenant-team Terraform itself.** If the tenant team's CI/CD principal is breached, the boundary still applies, but the attacker can do anything that boundary allows (which is broad - "AdministratorAccess scoped to tenant tag").

## Module structure

```
tenant-isolation/
├── main.tf                     # core resources
├── variables.tf                # input variables with descriptions and types
├── outputs.tf                  # key resource identifiers
├── versions.tf                 # provider version constraints
├── organization_policies.tf.example # illustrative SCP guardrails, not loaded by Terraform
├── README.md                   # what it does, how to use it, design decisions
└── examples/
    ├── basic/                  # easiest possible usage
    │   ├── main.tf
    │   └── outputs.tf
    ├── generated/              # generated subnets with an explicit sizing override
    │   ├── main.tf
    │   └── outputs.tf
    └── complete/               # every input set explicitly
        ├── main.tf
        └── outputs.tf
```

## What I would add with more time

All of these would belong in a real-world version of this module. Each is omitted with prejudice for the code sample:

- **Cross-tenant connectivity primitives** - Transit Gateway attachment, shared-services VPC peering, Route53 Resolver rules. Belongs in a sibling `tenant-connectivity` module, not here.
- **Applied org-level SCPs** that enforce the producer/consumer contract. An illustrative example is included, but this module does not attach SCPs because that belongs in an AWS Organizations management workspace.
- **Service-specific ARN allowlists** for the AWS services that still do not fully support `aws:ResourceTag` in every action path, especially higher-risk object and secret operations.
- **README cleanup**: Codex and Claude are quite good at generating README's based on code and conversations, and this is a technically correct README which I have read end to end to ensure it was not incorrect.  But it is also in the house style of Claude and Codex, a house style that people strongly dislike.   Take 20 minutes and reword some things to provide a more personal touch.  

## Key design decisions and trade-offs

These are the choices the interviewer is likely to probe; the code comments call them out, and they are summarized here for ease of reference:

| Decision | Reasoning |
|---|---|
| Use `terraform-aws-modules/vpc/aws` instead of handwritten primitives | I had prior art in another Github repo that used that |
| VPC knobs are variables with opinionated defaults | Basic callers only provide `tenant_id`; advanced callers can bring explicit AZs, subnet CIDRs, DNS settings, NAT topology, and egress destinations. |
| Examples use provider `default_tags` plus module tags | Provider defaults catch resources created by the example root module; explicit module tags keep the reusable module self-contained because provider defaults cannot be looked up from inside it. |
| Tenant CMK is created once and reused for module-owned encryption | The same key encrypts the tenant flow-log log group and the optional SSM parameter, which keeps the sample coherent without overfitting to a single service. |
| VPC Flow Logs are on by default | The module keeps a baseline audit trail in place, while still allowing the destination to be a CloudWatch log group or a cross-account S3 archive. |
| Dedicated NACLs are on by default | SGs remain the primary control, but subnet ACLs give a second layer of deny that stays on the module boundary. |
| Inline `ingress`/`egress` blocks on the SGs (not the newer `aws_vpc_security_group_*_rule` resources) | The newer pattern doesn't take ownership of the AWS-default allow-all-egress that AWS auto-creates on SG creation, which would silently undermine isolation. Inline blocks let me explicitly remove it. |
| `internal` SG self-references rather than CIDR-allowlists | Self-reference IS the isolation primitive. CIDR allowlists drift over time as VPC CIDRs change; SG self-references don't. |
| Three IAM statements instead of one big `Allow * if tenant tag` | Defense in depth. A misconfigured tag (`tenant=*`) shouldn't grant org-wide access. |
| Attachably separate create-time and tag-mutation policies | The module produces IAM policies for mandatory request tags and tag mutation defense, so the tenant team can attach them where they make sense without bloating the permissions boundary. |
| `additional_tags` cannot include module-owned tag keys | Failing fast is clearer than silently overriding caller input, and it protects the `tenant` tag used by the IAM boundary. |
| `name_prefix` defaults to `tenant-<tenant_id>` | Callers can override naming when they need to fit an existing convention, while default callers keep predictable tenant-scoped names. |
| Module produces the boundary policy but does NOT attach it | Producer/consumer split. The module has no view of *which* roles need it; the tenant team does. SCP enforcement closes the loop. |
| SSM publishing is optional | Some downstream pipelines prefer lookup by stable parameter path instead of Terraform remote state. It is disabled by default to avoid creating integration resources unless requested. |
| IPAM preview is supported as an input path | The module can preview the VPC CIDR from an IPAM pool and then derive subnets from that preview. `vpc_cidr` remains the source of truth for requested VPC size, so `10.0.0.0/16` means "allocate any available /16 from IPAM." |
| `default_subnet_bits` controls generated subnet size and tier spacing | The module divides the generated subnet space into quarters: public starts at `0`, private at `2^default_subnet_bits / 4`, database at `2 * (2^default_subnet_bits / 4)`, leaving the final quarter reserved. The default is `4`, which gives three AZs room to consume the first three slots in each quarter and leaves one spare slot per tier. Explicit subnet CIDR lists bypass this calculation. |
| `vpc_cidr` validated `/20` or larger; subnets validated `/24` or larger | The default generated layout uses `/20` subnets when `vpc_cidr` is the default `/16`. Callers may choose larger generated subnets with `default_subnet_bits`, but the module rejects any generated or explicit subnet smaller than `/24`. |
| `egress_prefix_list_ids` is the tightening path for outbound internet | When you need egress, the module lets you use AWS-managed or custom prefix lists instead of raw CIDR allowlists. |
| Final subnet CIDRs are guarded after defaults resolve | Explicit input validations catch bad caller values; a module-level precondition also checks the final public/private/database subnet lists so generated defaults cannot drift below `/24`. |
| `availability_zone_count` defaults to 3, capped at 6 | 2 is the EKS / RDS multi-AZ minimum; 6 is the current AWS limit. |
| `tenant_id` regex-validated DNS-safe | The id ends up in IAM policy SIDs, resource names, tag values, ARNs, etc. Stricter than necessary on purpose. |

## Assumptions

- This module is called once per tenant by a platform-owned Terraform workspace.
- The caller has already selected an AWS account and region; the examples use `us-east-2`.
- `tenant_id` is stable for the tenant lifetime. Renaming it would intentionally recreate or rename tenant-scoped resources.
- The caller owns global CIDR allocation unless `vpc_ipam_pool_id` is set, in which case the module previews the next CIDR from that pool using the prefix length from `vpc_cidr`.
- Workloads are private by default. Public subnets exist primarily for internet-facing load balancers or managed service attachments.
- Tenant workload modules will consume this module's outputs and attach `permissions_boundary_arn`, `required_resource_tags`, private/database subnet IDs, and the internal security group.
- Organization-level SCPs or equivalent guardrails will still enforce permissions-boundary attachment and mandatory tenant tagging outside this module.
- Provider `default_tags` are helpful in root examples, but the module still sets explicit tags because child modules cannot read provider default tags.