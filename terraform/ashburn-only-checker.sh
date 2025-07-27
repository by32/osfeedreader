#!/bin/bash

# A1 Capacity Checker - US-ASHBURN-1 only (where CLI auth works)
set -e

CHECK_INTERVAL=180  # 3 minutes between cycles
COMPARTMENT_ID="ocid1.tenancy.oc1..aaaaaaaak4ekwoxt2okh44shl7e2e42wbrkq4oyht72bvvzihnb3sogpt53a"

# Only check us-ashburn-1 ADs where CLI auth works
ASHBURN_ADS="JpyD:US-ASHBURN-AD-1 JpyD:US-ASHBURN-AD-2 JpyD:US-ASHBURN-AD-3"

echo "=== Oracle A1 Capacity Checker (US-ASHBURN-1 Only) ==="
echo "Checking all 3 availability domains in us-ashburn-1..."
echo "Check interval: ${CHECK_INTERVAL}s between cycles"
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

check_capacity_with_terraform() {
    local region=$1
    local ad=$2
    local check_num=$3
    
    echo "[$check_num] Checking $region / $ad"
    
    # Update config for this region/AD
    update_tfvars "$region" "$ad"
    
    # Clean any existing state
    echo "  Cleaning up any existing resources..."
    terraform destroy -auto-approve >/dev/null 2>&1 || true
    
    # Try to deploy
    echo "  Attempting deployment..."
    if terraform apply -auto-approve >/dev/null 2>&1; then
        echo ""
        echo "🎉 SUCCESS! A1 instance deployed successfully!"
        echo "Region: $region"
        echo "Availability Domain: $ad"
        echo "Check: $check_num"
        echo ""
        terraform output
        return 0
    else
        echo "  ❌ Failed (likely capacity issue)"
        return 1
    fi
}

cleanup() {
    echo ""
    echo "Restoring original configuration..."
    mv terraform.tfvars.backup terraform.tfvars 2>/dev/null || true
}
trap cleanup EXIT

# Main loop - focus on us-ashburn-1 where auth works
CHECK_NUM=0
CYCLE=0

while true; do
    CYCLE=$((CYCLE + 1))
    echo "=== CYCLE $CYCLE - $(date) - US-ASHBURN-1 ==="
    
    for ad in $ASHBURN_ADS; do
        CHECK_NUM=$((CHECK_NUM + 1))
        
        if check_capacity_with_terraform "us-ashburn-1" "$ad" "$CHECK_NUM"; then
            echo "SUCCESS after $CYCLE cycles and $CHECK_NUM checks!"
            exit 0
        fi
        
        sleep 60  # 1 minute between AD checks
    done
    
    echo ""
    echo "=== Completed cycle $CYCLE (tried all 3 Ashburn ADs) ==="
    echo "=== Next cycle in ${CHECK_INTERVAL}s... ==="
    sleep $CHECK_INTERVAL
    echo ""
done