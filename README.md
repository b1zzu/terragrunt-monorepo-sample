# terragrunt-explicit-stacks

Sample Terragrunt monorepo where every component is an explicit stack: a `terragrunt.stack.hcl` generates one
unit per account and region, each with its own state.

## Layout

```
├── root.hcl                     backend, provider and default tags of every unit
├── accounts.hcl                 account name -> account id and environment, environments and regions
├── state.hcl                    state buckets and the region of the state of the global units
├── hack/
│   ├── bootstrap-state-bucket.sh
│   └── switch-global-state-region.sh
├── catalog/units/component/     template of every generated unit
└── systems/
    ├── state/
    │   └── buckets/
    │       ├── terragrunt.stack.hcl
    │       ├── component.hcl
    │       ├── module/
    │       └── nethub-prod/<region>/            generated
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

A unit never has resources in two regions: Terraform could not plan it while one of the regions is unavailable.

| Account | Environment | Role |
|---|---|---|
| `nethub-prod` | prod | network hub, state buckets |
| `orders-prod` | prod | spoke |
| `payments-nonprod` | nonprod | spoke |

## Systems

### state

- **buckets**: the S3 buckets that hold the state of every unit, all in `nethub-prod`: one per environment and
  region, `tfstate-<nethub-prod id>-<environment>-<region>`. Each bucket is versioned, encrypted, blocks public
  access, denies requests without TLS and replicates both ways with the bucket of the same environment in the other
  region. There is one unit per region, which manages the buckets of its region and their replication, and keeps
  its state in its own region.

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

The provider uses the AWS profile named after the account directory, e.g. `orders-prod`.

Run Terragrunt with `--working-dir systems`: from the repository root it would also pick up the unit template in
`catalog/`. `terragrunt run` generates the units of every stack before it runs.

```bash
terragrunt run --all --working-dir systems -- validate
terragrunt run --all --working-dir systems --filter './network/*/*/eu-north-1' -- plan
```

Add a region by adding it to `regions` in `accounts.hcl` and its CIDR to `systems/network/system.hcl`, then apply the
buckets units. An account is added to `accounts.hcl`, and for the local test to `ACCOUNTS` and the organization in
the `Makefile`.

### State

A unit keeps its state in the bucket of its environment and region, under the key of its path, e.g.
`systems/network/spoke/orders-prod/eu-north-1/terraform.tfstate`. A global unit uses the bucket of `global_region` in
`state.hcl`, `eu-central-1` by default. The backend uses the `nethub-prod` AWS profile and locks with a lock file
in the bucket.

Create the buckets before the first run of any other unit:

```bash
hack/bootstrap-state-bucket.sh
```

The script applies the buckets units with `--backend-bootstrap`, so Terragrunt first creates the bucket that holds
the state of each unit, which the module then adopts. It applies twice: first the versioned buckets only, because
replication needs the replica in the other region to exist.

### Failover of the global state

When a region is down, do not run its regional units, the buckets unit included: the units of the other region do
not depend on it. When the buckets of `global_region` are down, move the global units to the replica of the other
region:

```bash
hack/switch-global-state-region.sh eu-north-1
```

The script sets `global_region` in `state.hcl` and runs `init -reconfigure` on the global units of the checkout,
which changes nothing in AWS. Commit `state.hcl` and open a merge request: apply the global units only after it is
merged, so every checkout and pipeline writes to the same bucket. Switch back the same way once the region is up.

Replication is asynchronous: writes made just before the outage may be missing from the replica. A lock file
replicated from the old region blocks the unit: remove it with `terragrunt run -- force-unlock <lock id>` in the
unit before an apply.

## Local test

The units can be deployed to [Floci](https://github.com/floci-io/floci), a local AWS emulator. Floci uses a 12-digit
access key id as the account id, so the three accounts of `accounts.hcl` exist side by side.

### Start Floci

```bash
make floci-up
```

1. `make floci-profiles` writes one AWS profile per account in `ACCOUNTS` of the `Makefile`.
2. Starts the Floci container on port 4566.
3. Creates one organization: `nethub-prod` is the management account, `orders-prod` and `payments-nonprod` join it.
   RAM sharing within the organization is enabled, so the hub can share its transit gateways with the spokes.
4. Creates the state buckets with `make test-state`.

Floci runs with `podman`; set `PODMAN=docker` to use Docker. Set `FLOCI_PORT` to run more than one Floci: each port
has its own container, profiles and Terragrunt cache, so pass the same `FLOCI_PORT` to every target.

`make floci-down` removes the container, and with it the state buckets, and the profiles and the Terragrunt cache of
that port.

### Test one scope

```bash
make test-global
make test-central
make test-north
```

Each target applies the units of one scope: `global`, `eu-central-1` or `eu-north-1`. The scopes do not depend on
each other, so each one can run alone.

The `floci` workflow in `.github/workflows/floci.yml` runs `make floci-up` and the three targets on every pull
request and every push to `main`.

### Run Terragrunt against Floci

Terragrunt and Terraform do not know about Floci: they use the AWS profile named after each account, as on AWS.
`make floci-up` writes those profiles to `.floci/<port>/config` and `.floci/<port>/credentials`. Each profile sends
its requests to Floci with `endpoint_url` and uses the account id as access key. The Terragrunt cache is
kept apart from the one used for AWS, in `.floci/<port>/terragrunt-cache/`.

`make envs` points the shell at the files and the cache of `FLOCI_PORT`:

```bash
source <(make --silent envs)   # bash, zsh
make --silent envs | source    # fish

terragrunt run --all --working-dir systems --filter './network/*/*/eu-north-1' -- plan
```
