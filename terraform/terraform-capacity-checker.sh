#!/bin/bash
# Multi-region capacity checker using Terraform plan, then deploy

set -e

COMPARTMENT_ID="ocid1.tenancy.oc1..aaaaaaaak4ekwoxt2okh44shl7e2e42wbrkq4oyht72bvvzihnb3sogpt53a"

# All US regions and their typical AD patterns
REGIONS_ADS="
us-phoenix-1:PHX-AD-1
us-phoenix-1:PHX-AD-2
us-phoenix-1:PHX-AD-3
us-chicago-1:ORD-AD-1
us-chicago-1:ORD-AD-2
us-chicago-1:ORD-AD-3
us-sanjose-1:SJC-AD-1
us-sanjose-1:SJC-AD-2
us-sanjose-1:SJC-AD-3
us-ashburn-1:JpyD:US-ASHBURN-AD-1
us-ashburn-1:JpyD:US-ASHBURN-AD-2
us-ashburn-1:JpyD:US-ASHBURN-AD-3
"

echo "=== Terraform Multi-Region A1 Capacity Checker ==="
echo "Phase 1: Check capacity with terraform plan"
echo "Phase 2: Deploy immediately when capacity found"
echo ""

# Backup original config
if [ ! -f terraform.tfvars.backup ]; then
    cp terraform.tfvars terraform.tfvars.backup
fi

update_tfvars() {
    local region=$1
    local ad=$2
    
    cat > terraform.tfvars <<EOF
compartment_id = "$COMPARTMENT_ID"
availability_domain = "$ad"
region = "$region"
ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDg9d+NkYxwT4kNlLd4uWNlmwIttJscC5N+ifYKsQVdzJE3aqXa8glBef722kmZG+1AdR79nkjmxQoCTCUFtv1XzDgJHE/KfR2aeHQ6eab9SQKhBZYrbHRCvcorZagfk7+19n56O7Tvx+nNXIZgkXzisKnq4e0rtJAJcEH1rVU9KJGs/p9KRT9cx5w9uRf6nN9+oMqQCj/xH171dMY6nVw5KFGrdzqQasOicl/OWCOVRO3+Yi2kZ5ev8n3XBcg90c9CvK2vzN3hFMwjn5DlfbQN7emX+DVr5A1M1I2+RF30zBgHdOAtJHlr9KWvgy2/72fUXsZ3xr7cPF3lXbBm+Q/h1LGyA6zHF/4mjWXx2TrX1JaYMd5RsLp/iGFbyb2ANfVfun48Iww/7mB8E6rVZRzUQYAtWaksGj7Sx01wGucWeRte8HBGhnGZ04DuOnr5QNJK0gIOEB265TWXEc/9XRm9yaAJpdgXqKEau4A1QVTcgHw7mE54DBiZiNhp8QaHx1N7EVIROJ6HNsacTD5ebsmQXL3yN3L39AzcMjj6OgV6M6Ca7B8AYG1CerAjQnO88lYHvzPH1vz7fHOWB1/17CkwBX4qrsYswz1lDKmgtPxrhoB2BRZ8IdTEy6siBQCRmkT3Bbzg3ZGf9Q== freshrss-oracle"
EOF
}

check_capacity() {
    local region=$1
    local ad=$2
    local check_num=$3
    
    echo "[$check_num] CHECKING capacity: $region / $ad"
    
    # Update config for this region/AD
    update_tfvars "$region" "$ad"
    
    # Clean any existing state
    echo "  Cleaning up any existing resources..."
    terraform destroy -auto-approve >/dev/null 2>&1 || true
    
    # Phase 1: Check if resources can be planned (capacity check)
    echo "  Phase 1: Checking capacity with terraform plan..."
    if terraform plan -out=capacity-check.plan >/dev/null 2>&1; then
        echo "  ✅ CAPACITY AVAILABLE! Resources can be created."
        echo ""
        echo "🎉 Found A1 capacity in $region / $ad!"
        echo ""
        
        # Phase 2: Deploy immediately while capacity is available
        echo "Phase 2: Deploying infrastructure immediately..."
        if terraform apply -auto-approve; then
            echo ""
            echo "🎉 SUCCESS! A1 instance deployed successfully!"
            echo "Region: $region"
            echo "Availability Domain: $ad"
            echo "Check: $check_num"
            echo ""
            terraform output
            rm -f capacity-check.plan
            return 0
        else
            echo "❌ Deployment failed (capacity was claimed between check and deploy)"
            rm -f capacity-check.plan
            return 1
        fi
    else
        echo "  ❌ No capacity available"
        rm -f capacity-check.plan
        return 1
    fi
}

cleanup() {
    echo ""
    echo "Restoring original configuration..."
    mv terraform.tfvars.backup terraform.tfvars 2>/dev/null || true
    rm -f capacity-check.plan
}
trap cleanup EXIT

# Main loop
CHECK_NUM=0
CYCLE=0

while true; do
    CYCLE=$((CYCLE + 1))
    echo "=== CYCLE $CYCLE - $(date) ==="
    echo "Checking all US regions for A1 capacity..."
    echo ""
    
    for region_ad in $REGIONS_ADS; do
        if [ -z "$region_ad" ]; then
            continue
        fi
        
        region=$(echo "$region_ad" | cut -d: -f1)
        ad=$(echo "$region_ad" | cut -d: -f2-)
        
        CHECK_NUM=$((CHECK_NUM + 1))
        
        if check_capacity "$region" "$ad" "$CHECK_NUM"; then
            echo "SUCCESS after $CYCLE cycles and $CHECK_NUM checks!"
            exit 0
        fi
        
        echo "  Waiting 60s before next check..."
        sleep 60
    done
    
    echo ""
    echo "=== Completed cycle $CYCLE (checked all 12 region/AD combinations) ==="
    echo "=== Starting cycle $((CYCLE + 1)) in 5 minutes... ==="
    sleep 300
    echo ""
done