#!/bin/bash

# Oracle A1 Capacity Checker - lightweight API polling
set -e

CHECK_INTERVAL=300  # 5 minutes between checks
COMPARTMENT_ID="ocid1.tenancy.oc1..aaaaaaaak4ekwoxt2okh44shl7e2e42wbrkq4oyht72bvvzihnb3sogpt53a"

# Region/AD combinations to check
REGIONS_ADS="
us-ashburn-1:JpyD:US-ASHBURN-AD-1
us-ashburn-1:JpyD:US-ASHBURN-AD-2  
us-ashburn-1:JpyD:US-ASHBURN-AD-3
us-phoenix-1:PHX-AD-1
us-phoenix-1:PHX-AD-2
us-phoenix-1:PHX-AD-3
us-chicago-1:ORD-AD-1
us-chicago-1:ORD-AD-2
us-chicago-1:ORD-AD-3
us-sanjose-1:SJC-AD-1
us-sanjose-1:SJC-AD-2
us-sanjose-1:SJC-AD-3
"

echo "=== Oracle A1 Capacity Checker ==="
echo "Checking A1.Flex capacity across US regions..."
echo "Check interval: ${CHECK_INTERVAL}s"
echo ""

get_ubuntu_image_id() {
    local region=$1
    # Use the same logic as our working Terraform config
    oci compute image list \
        --region "$region" \
        --compartment-id "$COMPARTMENT_ID" \
        --operating-system "Canonical Ubuntu" \
        --shape "VM.Standard.A1.Flex" \
        --query "data | sort_by(@, &\"time-created\") | reverse(@) | [0].id" \
        --raw-output 2>/dev/null || echo ""
}

check_a1_capacity() {
    local region=$1
    local ad=$2
    local check_num=$3
    
    echo "[$check_num] Checking $region / $ad"
    
    # Get Ubuntu 22.04 image for this region
    image_id=$(get_ubuntu_image_id "$region")
    if [ -z "$image_id" ] || [ "$image_id" = "null" ]; then
        echo "  ⚠️  Could not find Ubuntu 22.04 image"
        return 1
    fi
    
    # Try to get shape availability
    local temp_file=$(mktemp)
    cat > "$temp_file" <<EOF
{
    "availabilityDomain": "$ad",
    "compartmentId": "$COMPARTMENT_ID",
    "imageId": "$image_id",
    "shape": "VM.Standard.A1.Flex",
    "shapeConfig": {
        "ocpus": 1,
        "memoryInGBs": 6
    }
}
EOF

    # Check if we can launch an instance (dry run)
    if oci compute instance launch \
        --region "$region" \
        --from-json "file://$temp_file" \
        --dry-run \
        --query "data.id" \
        --raw-output >/dev/null 2>&1; then
        
        echo "  ✅ CAPACITY AVAILABLE!"
        echo ""
        echo "🎉 Found A1 capacity in $region / $ad!"
        echo "Run this command to deploy:"
        echo ""
        echo "cd terraform"
        echo "terraform apply -var region=$region -var availability_domain=$ad"
        echo ""
        rm -f "$temp_file"
        return 0
    else
        echo "  ❌ No capacity"
        rm -f "$temp_file"
        return 1
    fi
}

# Main loop
CHECK_NUM=0
CYCLE=0

while true; do
    CYCLE=$((CYCLE + 1))
    echo "=== CYCLE $CYCLE - $(date) ==="
    
    for region_ad in $REGIONS_ADS; do
        if [ -z "$region_ad" ]; then
            continue
        fi
        
        region=$(echo "$region_ad" | cut -d: -f1)
        ad=$(echo "$region_ad" | cut -d: -f2-)
        
        CHECK_NUM=$((CHECK_NUM + 1))
        
        if check_a1_capacity "$region" "$ad" "$CHECK_NUM"; then
            # Found capacity, update terraform config and deploy
            echo "Updating Terraform configuration..."
            cat > terraform.tfvars <<EOF
compartment_id = "$COMPARTMENT_ID"
availability_domain = "$ad"
region = "$region"
ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDg9d+NkYxwT4kNlLd4uWNlmwIttJscC5N+ifYKsQVdzJE3aqXa8glBef722kmZG+1AdR79nkjmxQoCTCUFtv1XzDgJHE/KfR2aeHQ6eab9SQKhBZYrbHRCvcorZagfk7+19n56O7Tvx+nNXIZgkXzisKnq4e0rtJAJcEH1rVU9KJGs/p9KRT9cx5w9uRf6nN9+oMqQCj/xH171dMY6nVw5KFGrdzqQasOicl/OWCOVRO3+Yi2kZ5ev8n3XBcg90c9CvK2vzN3hFMwjn5DlfbQN7emX+DVr5A1M1I2+RF30zBgHdOAtJHlr9KWvgy2/72fUXsZ3xr7cPF3lXbBm+Q/h1LGyA6zHF/4mjWXx2TrX1JaYMd5RsLp/iGFbyb2ANfVfun48Iww/7mB8E6rVZRzUQYAtWaksGj7Sx01wGucWeRte8HBGhnGZ04DuOnr5QNJK0gIOEB265TWXEc/9XRm9yaAJpdgXqKEau4A1QVTcgHw7mE54DBiZiNhp8QaHx1N7EVIROJ6HNsacTD5ebsmQXL3yN3L39AzcMjj6OgV6M6Ca7B8AYG1CerAjQnO88lYHvzPH1vz7fHOWB1/17CkwBX4qrsYswz1lDKmgtPxrhoB2BRZ8IdTEy6siBQCRmkT3Bbzg3ZGf9Q== freshrss-oracle"
EOF
            
            echo ""
            echo "Deploying infrastructure with Terraform..."
            if terraform apply -auto-approve; then
                echo ""
                echo "🎉 SUCCESS! A1 instance deployed successfully!"
                terraform output
                exit 0
            else
                echo "❌ Terraform deployment failed (capacity might have been claimed)"
                echo "Continuing to monitor..."
            fi
        fi
        
        sleep 30  # Short delay between region checks
    done
    
    echo ""
    echo "=== Completed cycle $CYCLE - no capacity found ==="
    echo "=== Next check in ${CHECK_INTERVAL}s... ==="
    sleep $CHECK_INTERVAL
    echo ""
done