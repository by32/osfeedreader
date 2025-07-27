#!/bin/bash

# Smart A1 deployment script - tries multiple regions and ADs
set -e

SLEEP_TIME=180  # 3 minutes between attempts
MAX_REGION_ATTEMPTS=3  # Try each region/AD combo 3 times

# Backup original tfvars
cp terraform.tfvars terraform.tfvars.backup

echo "=== Oracle A1 Smart Deployment Script ==="
echo "Trying multiple US regions and availability domains..."
echo ""

update_tfvars() {
    local region=$1
    local ad=$2
    
    cat > terraform.tfvars <<EOF
compartment_id = "ocid1.tenancy.oc1..aaaaaaaak4ekwoxt2okh44shl7e2e42wbrkq4oyht72bvvzihnb3sogpt53a"
availability_domain = "$ad"
region = "$region"
ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDg9d+NkYxwT4kNlLd4uWNlmwIttJscC5N+ifYKsQVdzJE3aqXa8glBef722kmZG+1AdR79nkjmxQoCTCUFtv1XzDgJHE/KfR2aeHQ6eab9SQKhBZYrbHRCvcorZagfk7+19n56O7Tvx+nNXIZgkXzisKnq4e0rtJAJcEH1rVU9KJGs/p9KRT9cx5w9uRf6nN9+oMqQCj/xH171dMY6nVw5KFGrdzqQasOicl/OWCOVRO3+Yi2kZ5ev8n3XBcg90c9CvK2vzN3hFMwjn5DlfbQN7emX+DVr5A1M1I2+RF30zBgHdOAtJHlr9KWvgy2/72fUXsZ3xr7cPF3lXbBm+Q/h1LGyA6zHF/4mjWXx2TrX1JaYMd5RsLp/iGFbyb2ANfVfun48Iww/7mB8E6rVZRzUQYAtWaksGj7Sx01wGucWeRte8HBGhnGZ04DuOnr5QNJK0gIOEB265TWXEc/9XRm9yaAJpdgXqKEau4A1QVTcgHw7mE54DBiZiNhp8QaHx1N7EVIROJ6HNsacTD5ebsmQXL3yN3L39AzcMjj6OgV6M6Ca7B8AYG1CerAjQnO88lYHvzPH1vz7fHOWB1/17CkwBX4qrsYswz1lDKmgtPxrhoB2BRZ8IdTEy6siBQCRmkT3Bbzg3ZqHt0IAPX08wbw4QfrGBfZG9hTTAPxhL7Gf9Q== freshrss-oracle"
EOF
}

get_ads_for_region() {
    local region=$1
    case $region in
        "us-ashburn-1")
            echo "JpyD:US-ASHBURN-AD-1 JpyD:US-ASHBURN-AD-2 JpyD:US-ASHBURN-AD-3"
            ;;
        "us-phoenix-1")
            # Get actual ADs for Phoenix
            oci iam availability-domain list --region "$region" --query "data[].name" --raw-output 2>/dev/null | tr '\n' ' ' || echo "PHX-AD-1 PHX-AD-2 PHX-AD-3"
            ;;
        "us-chicago-1")
            # Get actual ADs for Chicago
            oci iam availability-domain list --region "$region" --query "data[].name" --raw-output 2>/dev/null | tr '\n' ' ' || echo "ORD-AD-1 ORD-AD-2 ORD-AD-3"
            ;;
        "us-sanjose-1")
            # Get actual ADs for San Jose
            oci iam availability-domain list --region "$region" --query "data[].name" --raw-output 2>/dev/null | tr '\n' ' ' || echo "SJC-AD-1 SJC-AD-2 SJC-AD-3"
            ;;
    esac
}

try_deployment() {
    local region=$1
    local ad=$2
    local attempt=$3
    
    echo "[$attempt] Trying $region / $ad"
    
    # Update configuration
    update_tfvars "$region" "$ad"
    
    # Clean up any partial deployment
    echo "  Cleaning up any existing resources..."
    terraform destroy -auto-approve >/dev/null 2>&1 || true
    
    # Try to deploy
    echo "  Attempting deployment..."
    if terraform apply -auto-approve >/dev/null 2>&1; then
        echo ""
        echo "🎉 SUCCESS! A1 instance deployed successfully!"
        echo "Region: $region"
        echo "Availability Domain: $ad"
        echo "Attempt: $attempt"
        echo ""
        terraform output
        return 0
    else
        echo "  ❌ Failed (likely capacity issue)"
        return 1
    fi
}

# Clean up function
cleanup() {
    echo ""
    echo "Restoring original configuration..."
    mv terraform.tfvars.backup terraform.tfvars 2>/dev/null || true
}
trap cleanup EXIT

# Main execution - infinite loop until success
TOTAL_ATTEMPTS=0
REGION_LIST="us-ashburn-1 us-phoenix-1 us-chicago-1 us-sanjose-1"
CYCLE=0

while true; do
    CYCLE=$((CYCLE + 1))
    echo "=== CYCLE $CYCLE - Starting new round through all regions ==="
    
    for region in $REGION_LIST; do
        echo "=== Trying region: $region ==="
        
        # Get ADs for this region
        ads=$(get_ads_for_region "$region")
        
        for ad in $ads; do
            TOTAL_ATTEMPTS=$((TOTAL_ATTEMPTS + 1))
            
            if try_deployment "$region" "$ad" "$TOTAL_ATTEMPTS"; then
                echo "SUCCESS after $CYCLE cycles and $TOTAL_ATTEMPTS total attempts!"
                exit 0
            fi
            
            echo "  Waiting ${SLEEP_TIME}s before next attempt..."
            sleep $SLEEP_TIME
        done
        
        echo ""
    done
    
    echo "=== Completed cycle $CYCLE (tried all regions/ADs) ==="
    echo "=== Starting over with cycle $((CYCLE + 1))... ==="
    echo ""
done