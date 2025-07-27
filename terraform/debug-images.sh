#!/bin/bash

# Debug script to see what Ubuntu images are available
COMPARTMENT_ID="ocid1.tenancy.oc1..aaaaaaaak4ekwoxt2okh44shl7e2e42wbrkq4oyht72bvvzihnb3sogpt53a"

echo "=== Available Ubuntu images in us-phoenix-1 ==="
oci compute image list \
    --region "us-phoenix-1" \
    --compartment-id "$COMPARTMENT_ID" \
    --operating-system "Canonical Ubuntu" \
    --query "data[].{name:\"display-name\", id:id, created:\"time-created\"}" \
    --output table

echo ""
echo "=== Checking if any are A1.Flex compatible ==="
oci compute image list \
    --region "us-phoenix-1" \
    --compartment-id "$COMPARTMENT_ID" \
    --operating-system "Canonical Ubuntu" \
    --shape "VM.Standard.A1.Flex" \
    --query "data[].{name:\"display-name\", id:id}" \
    --output table