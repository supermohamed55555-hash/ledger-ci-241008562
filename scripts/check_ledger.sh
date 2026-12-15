#!/usr/bin/env bash

# Global configuration
failures=0

# Phase 1: Structure Check
check_structure() {
    echo ""
    echo "=== Phase 1: Structure Check ==="

    local required_dirs=("batches" "scripts" "tests/sample_batches")

    for dir in "${required_dirs[@]}"; do
        if [[ -d "$dir" ]]; then
            echo "[PASS] Directory exists: $dir"
        else
            echo "[FAIL] Missing directory: $dir"
            ((failures+=1))
        fi
    done

    if [[ -f "tests/expected_output.txt" ]]; then
        echo "[PASS] Expected output file exists"
    else
        echo "[FAIL] Missing tests/expected_output.txt"
        ((failures+=1))
    fi
}

# Phase 2: Script Hygiene & Syntax
check_scripts() {
    echo ""
    echo "=== Phase 2: Script Hygiene & Syntax ==="

    shopt -s nullglob
    local scripts_list=(scripts/*.sh)

    if [[ ${#scripts_list[@]} -eq 0 ]]; then
        echo "[FAIL] No shell scripts found"
        ((failures+=1))
        return
    fi

    for script in "${scripts_list[@]}"; do

        local first_line
        first_line=$(head -n 1 "$script")

        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            echo "[PASS] Valid shebang: $script"
        else
            echo "[FAIL] Invalid shebang: $script"
            ((failures+=1))
        fi

        if [[ -x "$script" ]]; then
            echo "[PASS] Executable: $script"
        else
            echo "[FAIL] Not executable: $script"
            ((failures+=1))
        fi

        if bash -n "$script"; then
            echo "[PASS] Syntax valid: $script"
        else
            echo "[FAIL] Syntax error: $script"
            ((failures+=1))
        fi

    done
}

# Phase 3: Secret Scan
check_secrets() {
    echo ""
    echo "=== Phase 3: Secret Scan ==="

    local matches

    matches=$(grep -r -n -E \
        --exclude=check_ledger.sh \
        'CARD_NUMBER|CVV|SECRET_KEY' \
        batches/ scripts/ 2>/dev/null || true)

    if [[ -z "$matches" ]]; then
        echo "[PASS] No sensitive keywords detected"
    else
        echo "[FAIL] Potential secrets detected:"
        echo "$matches"
        ((failures+=1))
    fi
}

# Phase 4: CSV Schema Validation

check_batches() {
    echo ""
    echo "=== Phase 4: CSV Schema Validation ==="

    shopt -s nullglob
    local csv_files=(batches/*.csv)

    if [[ ${#csv_files[@]} -eq 0 ]]; then
        echo "[FAIL] No production CSV files found"
        ((failures+=1))
        return
    fi

    for file in "${csv_files[@]}"; do

        if [[ ! -s "$file" ]]; then
            echo "[FAIL] Empty CSV file: $file"
            ((failures+=1))
            continue
        fi

        local line_number=0
        local file_failed=0

        while IFS= read -r row || [[ -n "$row" ]]; do

            ((line_number++))

            # Check exactly 4 columns
            local column_count
            column_count=$(awk -F',' '{print NF}' <<< "$row")

            if [[ "$column_count" -ne 4 ]]; then
                echo "[FAIL] Invalid column count: $file line $line_number"
                ((failures+=1))
                file_failed=1
                continue
            fi

            # Split CSV columns
            IFS=',' read -r tx_id category status amount <<< "$row"

            # Check empty fields
            if [[ -z "$tx_id" || -z "$category" || -z "$status" || -z "$amount" ]]; then
                echo "[FAIL] Empty field: $file line $line_number"
                ((failures+=1))
                file_failed=1
                continue
            fi

            # Validate status
            if [[ "$status" != "APPROVED" && "$status" != "DECLINED" && "$status" != "FLAGGED" ]]; then
                echo "[FAIL] Invalid status: $file line $line_number"
                ((failures+=1))
                file_failed=1
                continue
            fi

            # Validate positive integer amount
            if [[ ! "$amount" =~ ^[0-9]+$ ]] || (( amount <= 0 )); then
                echo "[FAIL] Invalid amount: $file line $line_number"
                ((failures+=1))
                file_failed=1
                continue
            fi

        done < "$file"

        if (( file_failed == 0 )); then
            echo "[PASS] CSV schema valid: $file"
        fi

    done
}


# Phase 5: Automated Functional Test
check_functional_test() {
    echo ""
    echo "=== Phase 5: Functional Test ==="

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "[PASS] Generated report matches expected output"
    else
        echo "[FAIL] Generated report does not match expected output"
        ((failures+=1))
    fi
}

# Execute all five phases
check_structure
check_scripts
check_secrets
check_batches
check_functional_test

# Final result
echo ""
echo "================================"

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!"
    exit 1
fi
