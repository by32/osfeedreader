# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is an infrastructure deployment repository for [FreshRSS](https://freshrss.org/) (self-hosted RSS feed reader) running on Oracle Cloud Infrastructure's Always-Free tier. The project contains Terraform IaC, deployment automation shell scripts, and operational documentation. There is no application source code -- FreshRSS runs from the official Docker image.

## Repository Structure

```
.
├── CLAUDE.md                          # AI assistant guidance (this file)
├── LICENSE                            # MIT license
├── .gitignore                         # Ignores .terraform/, tfstate, tfvars, .oci/
├── fresh_rss_oracle_deployment.md     # Complete step-by-step deployment guide
└── terraform/
    ├── main.tf                        # Core OCI resources (VCN, subnet, instance, block volume)
    ├── variables.tf                   # Input variables (compartment_id, ssh_public_key, availability_domain, region)
    ├── outputs.tf                     # Outputs (public IP, instance ID, iSCSI IQN/IP, compartment ID)
    ├── .terraform.lock.hcl            # Provider lock file
    ├── README.md                      # Terraform-specific deployment docs
    ├── terraform-capacity-checker.sh  # Polls OCI API across 12 US region/AD combos; auto-deploys on capacity
    ├── capacity-checker.sh            # Lightweight API polling variant with embedded SSH key
    ├── simple-capacity-checker.sh     # Uses `terraform plan` instead of API to check capacity
    ├── ashburn-only-checker.sh        # Ashburn-region-only checker (workaround for auth issues)
    ├── smart-deploy.sh               # Continuous deploy with dynamic AD discovery via OCI CLI
    ├── smart-deploy-fixed.sh          # Continuous deploy cycling through 4 hardcoded US regions
    ├── retry-deploy.sh               # Simple retry loop (20 attempts, 5-min interval, single region)
    └── debug-images.sh               # Diagnostic: lists available Ubuntu images for A1.Flex
```

## Architecture

```
Internet -> Cloudflare (DNS/CDN, free plan)
         -> Traefik (Docker, TLS/ACME on ports 80/443)
         -> FreshRSS (Docker, internal port 80)
         -> 50GB Block Volume (iSCSI, /srv/freshrss)
```

Host services:
- **Systemd keep-alive timer**: Runs `stress-ng` + network burst every 90 min to prevent OCI idle reclaim
- **Watchtower**: Auto-updates Docker containers daily at 3 AM
- **OCI snapshots**: Block volume backups with 3-day retention (cron)
- **Restic backups**: Optional off-site to Wasabi S3 (cron)

## Terraform Resources (main.tf)

The Terraform config provisions:
- **VCN** with internet gateway, route table, and security list (ports 22, 80, 443)
- **Subnet** (10.0.1.0/24) in the first availability domain
- **Compute Instance**: VM.Standard.A1.Flex (ARM), 1 OCPU, 6GB RAM, 50GB boot volume, Ubuntu 22.04
- **Block Volume**: 50GB persistent storage, attached via iSCSI

### Key Variables (variables.tf)

| Variable              | Required | Description                          |
|-----------------------|----------|--------------------------------------|
| `compartment_id`      | Yes      | OCI tenancy/compartment OCID         |
| `ssh_public_key`      | Yes      | SSH public key for instance access   |
| `availability_domain` | Yes      | Target AD (e.g., `JpyD:US-ASHBURN-AD-1`) |
| `region`              | No       | OCI region (default: `us-ashburn-1`) |

## Common Commands

### Terraform Deployment
```bash
cd terraform
terraform init
terraform plan
terraform apply               # Deploy infrastructure
terraform destroy             # Tear down all resources
```

### Capacity Checker Scripts

A1 instances frequently have capacity issues. These scripts retry across regions/ADs:

```bash
cd terraform
./terraform-capacity-checker.sh    # API-based, checks 12 region/AD combos every 5 min
./smart-deploy-fixed.sh            # Destroy/apply cycle across 4 US regions, 3-min intervals
./smart-deploy.sh                  # Dynamic AD discovery variant
./simple-capacity-checker.sh       # Uses terraform plan to check capacity
./ashburn-only-checker.sh          # Ashburn-only (3 ADs), for auth issues with other regions
./retry-deploy.sh                  # Simple 20-attempt retry, single region
```

### Post-Deployment (on the VM)
```bash
cd /opt/freshrss && docker compose up -d      # Start services
docker compose logs -f                         # View logs
sudo systemctl status oci-keepalive.timer      # Check keep-alive
/usr/local/bin/oci-snap.sh                     # Manual snapshot backup
```

## Development Conventions

- **No application code**: Changes are to Terraform configs, shell scripts, or documentation
- **Sensitive values**: Never commit `terraform.tfvars`, `.tfstate` files, or OCI credentials (enforced by `.gitignore`)
- **Shell scripts**: All capacity checker scripts are in `terraform/` and use bash; they embed region/AD lists and SSH keys
- **Documentation**: `fresh_rss_oracle_deployment.md` is the canonical deployment reference; keep it in sync with any Terraform or script changes
- **Free tier constraints**: All resources must stay within OCI Always-Free limits (1 A1 OCPU, 6GB RAM, 200GB storage, 5 backups)

## Important Notes

- The capacity checker scripts contain hardcoded SSH keys and compartment OCIDs -- treat them as templates, not secrets-safe code
- Block volume size in `main.tf` is 50GB (not 20GB as mentioned in older docs)
- The deployment guide references Docker Compose v2 syntax (`docker compose`, not `docker-compose`)
- Traefik v3 is used for the reverse proxy
- The OCI provider version is locked in `.terraform.lock.hcl`
