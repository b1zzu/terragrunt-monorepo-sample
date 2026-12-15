# terragrunt-explicit-stacks

Sample Terragrunt monorepo where every component is an explicit stack: a `terragrunt.stack.hcl` generates one
unit per account and region, each with its own state.

## Layout

```
├── root.hcl                     backend, provider and default tags of every unit
├── accounts.hcl                 account name -> account id and environment
├── catalog/units/component/     template of every generated unit
└── systems/
    ├── network/
    │   ├── system.hcl           hub account and VPC CIDR of each account per region
    │   ├── hub/
    │   │   ├── terragrunt.stack.hcl
    │   │   ├── component.hcl    module source and inputs of the hub units
    │   │   ├── module/
    │   │   └── nethub-prod/<region>/            generated
    │   └── spoke/
    │       ├── terragrunt.stack.hcl
    │       ├── component.hcl
    │       ├── module/
    │       └── <account>/<region>/              generated
    └── iam/
        ├── system.hcl           Vault OIDC issuer
        └── trust/
            ├── terragrunt.stack.hcl
            ├── component.hcl
            ├── module/
            └── <account>/global/                generated
```

A component lives at `systems/<system>/<component>`. Its stack generates the units at
`<account>/<region | global>`, all from `catalog/units/component`, which includes `root.hcl` and the
`component.hcl` of the component. The generated directories are not committed.

| Account | Environment | Role |
|---|---|---|
| `nethub-prod` | prod | network hub |
| `orders-prod` | prod | spoke |
| `payments-nonprod` | nonprod | spoke |

## Systems

### network

Hub and spoke network per region, `eu-central-1` and `eu-north-1`.

- **hub**: VPC with public subnets, one NAT gateway per AZ and one transit gateway per environment, so prod and
  nonprod spokes cannot reach each other. Every transit gateway sends `0.0.0.0/0` to the hub VPC (central egress)
  and is shared through RAM with the spokes of its environment.
- **spoke**: VPC with private subnets, attached to the transit gateway of its environment. A spoke depends on the
  hub of its own region only.

| Account | eu-central-1 | eu-north-1 |
|---|---|---|
| `nethub-prod` | `10.0.0.0/22` | `10.64.0.0/22` |
| `orders-prod` | `10.1.0.0/20` | `10.65.0.0/20` |
| `payments-nonprod` | `10.128.0.0/20` | `10.192.0.0/20` |

The RAM shares do not allow external principals: the accounts must be in one AWS Organization with resource
sharing enabled.

### iam

- **trust**: IAM OIDC identity provider for the Vault issuer of each region (`eu-central-1`, `eu-north-1`) in every
  account. A job gets its token from the Vault of its own region, so either region can run without the other.

## Usage

State is local, under `.state/` in the repository root. The provider uses the AWS profile named after the account
directory, e.g. `orders-prod`.

Run Terragrunt with `--working-dir systems`: from the repository root it would also pick up the unit template in
`catalog/`. `terragrunt run` generates the units of every stack before it runs.

```bash
terragrunt run --all --working-dir systems -- validate
terragrunt run --all --working-dir systems --filter './network/*/*/eu-north-1' -- plan
```

Add a region by adding its CIDR to `systems/network/system.hcl`, an account by adding it to `accounts.hcl`.

## Local test

The units can be deployed to [Floci](https://github.com/floci-io/floci), a local AWS emulator. Floci uses a 12-digit
access key id as the account id, so the three accounts of `accounts.hcl` exist side by side.

### Start Floci

```bash
make floci-up
```

Starts the Floci container on port 4566 and creates one organization: `nethub-prod` is the management account,
`orders-prod` and `payments-nonprod` join it, and RAM sharing within the organization is enabled, so the hub can
share its transit gateways with the spokes. Floci runs with `podman`; set `PODMAN=docker` to use Docker.

`make floci-down` removes the container and the state of the units deployed to it.

### Test one scope

```bash
make test-global
make test-central
make test-north
```

Each target applies the units of one scope: `global`, `eu-central-1` or `eu-north-1`. The scopes do not depend on
each other, so each one can run alone.

### Run Terragrunt against Floci

`root.hcl` deploys to Floci when `FLOCI_ENDPOINT` is set: the provider uses the account id as access key and sends
its requests to that endpoint, and the state goes to `.state-floci/` instead of `.state/`. Keep the Terragrunt cache
apart from the one used for AWS as well, otherwise Terraform asks to migrate the backend.

`make envs` prints both variables:

```bash
source <(make --silent envs)   # bash, zsh
make --silent envs | source    # fish

terragrunt run --all --working-dir systems --filter './network/*/*/eu-north-1' -- plan
```
