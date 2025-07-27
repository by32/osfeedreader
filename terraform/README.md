# Terraform Oracle Cloud Infrastructure for FreshRSS

This directory contains Terraform configuration and helper scripts for deploying FreshRSS on Oracle Cloud Infrastructure's Always-Free tier.

## Prerequisites

- Oracle Cloud account with free tier enabled
- OCI CLI installed and configured (`oci setup config`)
- Terraform installed (`brew install terraform`)
- SSH key pair generated (`ssh-keygen -t rsa -b 4096`)

## Configuration

Edit `terraform.tfvars` with your values:
- `compartment_id`: Your OCI tenancy OCID
- `availability_domain`: Target AD (e.g., "JpyD:US-ASHBURN-AD-1")
- `region`: OCI region (e.g., "us-ashburn-1")
- `ssh_public_key`: Your SSH public key

## Manual Deployment

```bash
terraform init
terraform plan
terraform apply
```

## Capacity Checker Scripts

Due to high demand for Oracle's free A1 instances, capacity is often unavailable. Use these scripts to automatically find and deploy when capacity becomes available:

### terraform-capacity-checker.sh
- **Purpose**: Checks capacity using `terraform plan`, then deploys when available
- **Coverage**: All US regions and availability domains
- **Usage**: `./terraform-capacity-checker.sh`

### smart-deploy-fixed.sh  
- **Purpose**: Continuously tries deployment across multiple regions
- **Coverage**: All US regions (Ashburn, Phoenix, Chicago, San Jose)
- **Usage**: `./smart-deploy-fixed.sh`

### Running in Background

Use tmux to run capacity checkers in the background:

```bash
tmux new-session -s oracle-capacity
./terraform-capacity-checker.sh
# Detach: Ctrl+B, D
# Reattach: tmux attach -t oracle-capacity
```

## Resources Created

- VCN with Internet Gateway
- Public subnet with security rules (22, 80, 443)
- A1.Flex instance (1 OCPU, 6GB RAM)
- 50GB boot volume
- 50GB block volume for data persistence

## Known Issues

1. **A1 Capacity**: Very limited availability, may take hours/days to find capacity
2. **Cross-Region CLI Auth**: OCI CLI may have authentication issues with regions other than your default
3. **Minimum Volume Size**: Block volumes must be at least 50GB (not 20GB as originally planned)

## Cleanup

To destroy all resources:
```bash
terraform destroy
```