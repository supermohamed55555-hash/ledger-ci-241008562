#!/usr/bin/env bash

# Configuration
maintainer_id="241008562"
high_value_limit=600
target_dir="${1:-batches}"

# Initialize counters
total_tx=0
approved_volume=0
issues=0
high_value_tx=0

# Initialize associative arrays
declare -A cat_tx
declare -A cat_approved
declare -A cat_issues

# Validate target directory
if [[ ! -d "$target_dir" ]]; then
    echo "ERROR: Directory does not exist: $target_dir" >&2
    exit 1
fi

# Check if CSV files exist
shopt -s nullglob
csv_files=("$target_dir"/*.csv)

if [[ ${#csv_files[@]} -eq 0 ]]; then
    echo "ERROR: No CSV files found in $target_dir" >&2
    exit 1
fi

# Process CSV files
for file in "${csv_files[@]}"; do

    while IFS=',' read -r tx_id category status amount; do

        # Skip empty lines
        [[ -z "$tx_id" ]] && continue

        # Count transactions
        ((total_tx++))
        ((cat_tx["$category"]++))

        # Process approved transactions
        if [[ "$status" == "APPROVED" ]]; then
            ((approved_volume += amount))
            ((cat_approved["$category"] += amount))
        fi

        # Process flagged or declined transactions
        if [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
            ((issues++))
            ((cat_issues["$category"]++))
        fi

        # Check high-value transactions
        if (( amount > high_value_limit )); then
            ((high_value_tx++))
        fi

    done < "$file"

done

# Generate Markdown report
echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"

# Print categories alphabetically
while IFS= read -r category; do

    tx_count=${cat_tx["$category"]}
    approved=${cat_approved["$category"]:-0}
    category_issues=${cat_issues["$category"]:-0}

    if (( category_issues > 0 )); then
        result="REVIEW"
    else
        result="CLEAR"
    fi

    echo "-$category: $tx_count transactions (\$$approved approved, $category_issues issues) [$result]"

done < <(printf '%s\n' "${!cat_tx[@]}" | sort)
