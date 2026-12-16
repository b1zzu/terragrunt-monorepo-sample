# terragrunt-explicit-stacks

Sample Terragrunt monorepo where every component is an explicit stack: a `terragrunt.stack.hcl` generates one
unit per account and region, each with its own state.

## Layout

```
├── root.hcl                     backend, provider and default tags of every unit
├── accounts.hcl                 account name -> account id and environment, environments and regions
├── state.hcl                    state account of each environment, state buckets and the region of the state of
│                                the global units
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
    │       └── nethub-<environment>/<region>/   generated
    ├── network/
    │   ├── system.hcl           hub account of each environment and VPC CIDR of each account per region
    │   ├── hub/
    │   │   ├── terragrunt.stack.hcl
    │   │   ├── component.hcl    module source and inputs of the hub units
    │   │   ├── module/
    │   │   └── nethub-<environment>/<region>/   generated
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

| Account | Id | Environment | Role |
|---|---|---|---|
| `nethub-prod` | `100000000001` | prod | network hub, state buckets |
| `orders-prod` | `100000000002` | prod | spoke |
| `payments-prod` | `100000000003` | prod | spoke |
| `nethub-nonprod` | `200000000001` | nonprod | network hub, state buckets |
| `orders-nonprod` | `200000000002` | nonprod | spoke |
| `payments-nonprod` | `200000000003` | nonprod | spoke |

Every environment has the same setup: its own hub account, which holds its network hub and its state buckets, and
the same spokes.

## Systems

### state

- **buckets**: the S3 buckets that hold the state of every unit, in the hub account of each environment: one per
  environment and region, `tfstate-<hub id>-<environment>-<region>`. Each bucket is versioned, encrypted, blocks public
  access, denies requests without TLS and replicates both ways with the bucket of the same environment in the other
  region. There is one unit per region, which manages the buckets of its region and their replication, and keeps
  its state in its own region.

### network

Hub and spoke network per region, `eu-central-1` and `eu-north-1`.

- **hub**: one per environment and region, in the hub account of the environment: VPC with public subnets, one NAT
  gateway per AZ and one transit gateway. The transit gateway sends `0.0.0.0/0` to the hub VPC (central egress) and
  is shared through RAM with the spokes of its environment only, so prod and nonprod spokes cannot reach each other.
- **spoke**: VPC with private subnets, attached to the transit gateway of the hub of its environment. A spoke depends
  on the hub of its own environment and region only.

| Account | eu-central-1 | eu-north-1 |
|---|---|---|
| `nethub-prod` | `10.0.0.0/22` | `10.0.128.0/22` |
| `orders-prod` | `10.1.0.0/20` | `10.1.128.0/20` |
| `payments-prod` | `10.2.0.0/20` | `10.2.128.0/20` |
| `nethub-nonprod` | `10.16.0.0/22` | `10.16.128.0/22` |
| `orders-nonprod` | `10.17.0.0/20` | `10.17.128.0/20` |
| `payments-nonprod` | `10.18.0.0/20` | `10.18.128.0/20` |

Each environment has its own `/12`: prod `10.0.0.0/12`, nonprod `10.16.0.0/12`. Each account has the next free `/16`
of the `/12` of its environment, the hub first. The first `/17` of the account is for `eu-central-1`, the second for
`eu-north-1`. A hub VPC is a `/22`, a spoke VPC a `/20`, at the start of its `/17`. No CIDR overlaps, within an
environment or across environments.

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
buckets units.

Add an account:

1. Add it to `accounts` in `accounts.hcl`, named `<account>-<environment>`, with its id and environment.
2. For a spoke, add its VPC CIDRs to `vpc_cidrs` in `systems/network/system.hcl`: the next free `/16` of its
   environment. The hub of each region of its environment then shares the transit gateway with it.
3. For the local test, add it to `ACCOUNTS` in the `Makefile`, as `<account>:<id>`. `make floci-up` invites it to
   the organization of its environment.

Add an environment by adding it to `environments` in `accounts.hcl`, its hub account to `hub_accounts` in
`systems/network/system.hcl` and to `accounts` in `state.hcl`, and to `ENVIRONMENTS` and its hub to `MANAGEMENT` in
the `Makefile`.

### State

A unit keeps its state in the bucket of its environment and region, under the key of its path, e.g.
`systems/network/spoke/orders-prod/eu-north-1/terraform.tfstate`. A global unit uses the bucket of `global_region` in
`state.hcl`, `eu-central-1` by default. The backend uses the AWS profile of the hub account of the environment, e.g.
`nethub-nonprod`, and locks with a lock file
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
access key id as the account id, so the six accounts of `accounts.hcl` exist side by side.

### Start Floci

```bash
make floci-up
```

1. `make floci-profiles` writes one AWS profile per account in `ACCOUNTS` of the `Makefile`.
2. Starts the Floci container on port 4566.
3. Creates one organization per environment, whose management account is the hub of the environment in
   `MANAGEMENT`, and invites the other accounts of the environment. RAM sharing within each organization is enabled,
   so each hub shares its transit gateways with the spokes of its environment without invitations. On AWS one
   organization holds every account: Floci 2.7.0 enables sharing for the management account only, not for the whole
   organization, so a hub outside the management account would have to invite its spokes.
4. Creates the state buckets with `make test-state`.

Floci runs with `podman`; set `PODMAN=docker` to use Docker. Set `FLOCI_PORT` to run more than one Floci: each port
has its own container, profiles and Terragrunt cache, so pass the same `FLOCI_PORT` to every target.

`make floci-down` removes the container, and with it the state buckets, and the profiles and the Terragrunt cache of
that port.

### Test one scope

```bash
make test-prod-global
make test-nonprod-eu-central-1
```

`make test-<environment>-<scope>` applies the units of the accounts of one environment, `prod` or `nonprod`, in one
scope, `global`, `eu-central-1` or `eu-north-1`. The environments and scopes do not depend on each other, so each
target can run alone. `make test-global`, `make test-central` and `make test-north` apply one scope in both
environments.

The `floci` workflow in `.github/workflows/floci.yml` runs on every pull request and every push to `main`. It starts
one Floci with `make floci-up` and deploys to it one step per environment and scope, from `prod-global` to
`nonprod-eu-north-1`, as every deployment goes to the same AWS.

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
