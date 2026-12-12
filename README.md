# Azure ↔ GitHub Actions Keyless Authentication (OIDC)

[![Terraform CI](https://github.com/Athilaf/azure-github-oidc-keyless-auth/actions/workflows/ci.yml/badge.svg)](https://github.com/Athilaf/azure-github-oidc-keyless-auth/actions/workflows/ci.yml)

Terraform module that sets up **workload identity federation** between GitHub Actions and
Entra ID (Azure AD), so CI/CD pipelines can authenticate to Azure **without storing any
long-lived client secret** as a repository secret. The Azure counterpart to this portfolio's
`aws-github-oidc-keyless-auth` -- same problem, same principle, different cloud.

## The problem this solves

The common (and risky) way to let a GitHub Actions workflow talk to Azure is to register an
application, generate a client secret, and paste it into the repo's secrets. That secret:

- never expires on its own unless someone sets and tracks an expiry,
- is scoped by whatever role assignment someone attached to the service principal (which tends
  to grow over time, often landing on subscription-level Contributor "just to make it work"),
- and if it ever leaks (a misconfigured log, a fork, a compromised dependency), it's valid from
  anywhere, indefinitely, until someone notices and rotates it.

## The approach

GitHub's OIDC provider issues a short-lived, signed identity token to every workflow run. This
module:

1. Registers an Entra ID application and service principal (`azuread_application`,
   `azuread_service_principal`).
2. Creates a **federated identity credential** whose `subject` claim matches **one specific
   repository and branch** (not "any GitHub Actions run anywhere") and whose issuer is GitHub's
   own OIDC provider.
3. Assigns a narrow, least-privilege RBAC role to the service principal at a specific resource
   scope (parameterized -- see `variables.tf`), not at the subscription level.

No client secret exists anywhere. Every workflow run exchanges its GitHub-issued token for a
short-lived Entra ID access token, valid only for that run, for that exact repo/branch, for the
specific role assigned.

### Architecture

```mermaid
flowchart LR
    A["GitHub Actions\nworkflow run"] -- "1 . requests OIDC token\n(id-token: write)" --> B["GitHub OIDC\nprovider"]
    B -- "2 . short-lived signed JWT\n(sub, aud claims)" --> A
    A -- "3 . exchanges JWT for\nan Entra ID access token" --> C["Entra ID\ntoken endpoint"]
    C -- "4 . validates JWT against\nfederated credential (repo + branch)" --> D["App Registration\n+ Service Principal"]
    D -- "5 . short-lived access token\n(~1h, auto-expire)" --> C
    C -- "6 . returns access token" --> A
    A -- "7 . calls Azure API\nwith access token" --> E["Azure resource\n(e.g. Key Vault)"]

    style A fill:#2563eb,color:#fff
    style D fill:#16a34a,color:#fff
    style E fill:#f59e0b,color:#fff
```

### Before vs. after

```mermaid
flowchart TB
    subgraph before["Before — static client secret"]
        direction TB
        K["App registration secret\nstored as GitHub secret"] --> R1["Expires only if someone\nsets and tracks it"]
        K --> R2["Role assignment scope\ntends to grow over time"]
        K --> R3["Valid from anywhere\nif it ever leaks"]
    end

    subgraph after["After — workload identity federation"]
        direction TB
        O["Short-lived token\nissued per workflow run"] --> S1["Expires automatically\n(~1h)"]
        O --> S2["Scoped to one\nrepo + branch"]
        O --> S3["Nothing to leak —\nno secret at rest"]
    end

    style before fill:#fef2f2
    style after fill:#f0fdf4
```

### The handshake, step by step

```mermaid
sequenceDiagram
    participant WF as GitHub Actions workflow
    participant GH as GitHub OIDC provider
    participant AAD as Entra ID token endpoint
    participant App as App Registration (federated credential)
    participant API as Azure API (e.g. Key Vault)

    WF->>GH: Request OIDC token (permissions: id-token: write)
    GH-->>WF: Signed JWT (sub: repo:org/repo:ref:refs/heads/main)
    WF->>AAD: Exchange JWT for an access token (client assertion)
    AAD->>App: Does JWT's sub match the federated credential's subject?
    App-->>AAD: Match -> allow
    AAD-->>WF: Short-lived access token (~1h TTL)
    WF->>API: Call with access token
    API-->>WF: Response
    Note over WF,API: No client secret existed at any point in this flow.
```

## Usage

```hcl
module "github_oidc" {
  source = "./terraform"

  github_org    = "your-org"
  github_repo   = "your-repo"
  github_branch = "main"
  role_scope_id = "/subscriptions/.../resourceGroups/.../providers/Microsoft.KeyVault/vaults/your-vault"
}
```

In the GitHub Actions workflow itself:

```yaml
permissions:
  id-token: write   # required to request the OIDC token
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: azure/login@v2
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}        # output of this module, not a secret
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}         # output of this module, not a secret
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
      - run: az keyvault secret show --vault-name your-vault --name prod-example
```

No client secret anywhere in the workflow or the repo settings -- `azure/login@v2` itself
performs the OIDC exchange natively when no secret is provided.

## How this differs from the AWS version

The underlying idea is identical (exchange a GitHub-issued token for cloud credentials, scoped
to one repo/branch, short-lived). Two real differences worth knowing if you're moving between
the two:

- AWS's `aws_iam_openid_connect_provider` needs a certificate thumbprint that GitHub has rotated
  before -- a real maintenance point (see this portfolio's AWS project). Azure's federated
  credential doesn't have an equivalent: there's no thumbprint to track, Entra ID validates the
  JWT signature against GitHub's published JWKS directly.
- AWS's `max_session_duration` is an explicit, configurable property of the IAM role. Azure's
  access token lifetime (~1h) isn't something this module sets -- it's Entra ID's own default for
  this token type.

## What's validated by CI (and what isn't)

The workflow in `.github/workflows/ci.yml` runs `terraform fmt -check`, `terraform validate`,
`tflint` and `checkov` on every push -- all static analysis, none of it requires an Azure
subscription or credentials. That's why the badge above can be genuinely green without this
repository owning or paying for any live Azure infrastructure: this is a reference
implementation, meant to be copied into a real project's Terraform and adapted (org/repo/role
scope/permissions), not a hosted service.

## License

MIT — see `LICENSE`.
