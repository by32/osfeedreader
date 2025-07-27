#!/bin/bash

# Retry deployment script for A1 instances
# Oracle frequently runs out of capacity, so we retry every few minutes

MAX_ATTEMPTS=20
ATTEMPT=0
SLEEP_TIME=300  # 5 minutes between attempts

echo "Starting A1 deployment retry script..."
echo "Will try up to $MAX_ATTEMPTS times with $SLEEP_TIME second intervals"

while [ $ATTEMPT -lt $MAX_ATTEMPTS ]; do
    ATTEMPT=$((ATTEMPT + 1))
    echo ""
    echo "=== Attempt $ATTEMPT of $MAX_ATTEMPTS ==="
    echo "$(date): Trying to deploy A1 instance..."
    
    # Try to apply
    if terraform apply -auto-approve; then
        echo "SUCCESS! A1 instance deployed successfully on attempt $ATTEMPT"
        terraform output
        exit 0
    else
        echo "FAILED: Attempt $ATTEMPT failed"
        if [ $ATTEMPT -lt $MAX_ATTEMPTS ]; then
            echo "Waiting $SLEEP_TIME seconds before next attempt..."
            sleep $SLEEP_TIME
        fi
    fi
done

echo ""
echo "All $MAX_ATTEMPTS attempts failed. A1 capacity might be exhausted."
echo "Try again later or consider using a different region."
exit 1