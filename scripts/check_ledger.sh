#!/usr/bin/env bash
set -uo pipefail

failures=0

check_structure() {
  local required_dirs=("batches" "scripts" "tests" "tests/sample_batches")
  local dir
  for dir in "${required_dirs[@]}"; do
    if [[ ! -d "$dir" ]]; then
      echo "FAIL [structure]: Missing required directory '$dir'." >&2
      (( failures++ ))
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "FAIL [structure]: Missing required file 'tests/expected_output.txt'." >&2
    (( failures++ ))
  fi
}

check_scripts() {
  local scripts=("scripts/generate_ledger.sh" "scripts/check_ledger.sh")
  local script first_line
  for script in "${scripts[@]}"; do
    if [[ ! -f "$script" ]]; then
      echo "FAIL [scripts]: Missing script '$script'." >&2
      (( failures++ ))
      continue
    fi

    IFS= read -r first_line < "$script" || true
    first_line="${first_line%$'\r'}"
    if [[ "$first_line" != "#!/usr/bin/env bash" ]]; then
      echo "FAIL [scripts]: '$script' must start with '#!/usr/bin/env bash'." >&2
      (( failures++ ))
    fi

    if [[ ! -x "$script" ]]; then
      echo "FAIL [scripts]: '$script' is not executable." >&2
      (( failures++ ))
    fi

    if ! bash -n "$script"; then
      echo "FAIL [scripts]: Syntax check failed for '$script'." >&2
      (( failures++ ))
    fi
  done
}

check_secrets() {
  local matches
  if matches=$(grep -rnE 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ --exclude='check_ledger.sh' 2>/dev/null); then
    echo "FAIL [secrets]: Potential secret detected:" >&2
    echo "$matches" >&2
    (( failures++ ))
  fi
}

check_batches() {
  shopt -s nullglob
  local csv_files=(batches/*.csv tests/sample_batches/*.csv)
  shopt -u nullglob

  if (( ${#csv_files[@]} == 0 )); then
    echo "FAIL [batches]: No CSV files found to validate." >&2
    (( failures++ ))
    return
  fi

  local file line_num line comma_count tx_id category status amount
  for file in "${csv_files[@]}"; do
    if [[ ! -s "$file" ]]; then
      echo "FAIL [batches]: CSV file '$file' is empty." >&2
      (( failures++ ))
      continue
    fi

    line_num=0
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      (( line_num++ ))

      if [[ -z "$line" ]]; then
        echo "FAIL [batches]: Empty line at $file:$line_num." >&2
        (( failures++ ))
        continue
      fi

      comma_count=$(printf '%s' "$line" | tr -cd ',' | wc -c)
      if (( comma_count != 3 )); then
        echo "FAIL [batches]: Expected 4 columns at $file:$line_num." >&2
        (( failures++ ))
        continue
      fi

      IFS=',' read -r tx_id category status amount <<< "$line"

      if [[ -z "$tx_id" || -z "$category" ]]; then
        echo "FAIL [batches]: Empty transaction ID or category at $file:$line_num." >&2
        (( failures++ ))
      fi

      case "$status" in
        APPROVED|DECLINED|FLAGGED) ;;
        *)
          echo "FAIL [batches]: Invalid status '$status' at $file:$line_num." >&2
          (( failures++ ))
          ;;
      esac

      if [[ ! "$amount" =~ ^[1-9][0-9]*$ ]]; then
        echo "FAIL [batches]: Amount must be a positive integer ('$amount') at $file:$line_num." >&2
        (( failures++ ))
      fi
    done < "$file"
  done
}

check_functional_test() {
  local tmp_out
  tmp_out=$(mktemp)
  if ! ./scripts/generate_ledger.sh tests/sample_batches > "$tmp_out"; then
    echo "FAIL [functional]: generate_ledger.sh failed on tests/sample_batches." >&2
    rm -f "$tmp_out"
    (( failures++ ))
    return
  fi

  if ! diff -u tests/expected_output.txt "$tmp_out"; then
    echo "FAIL [functional]: Output does not match tests/expected_output.txt." >&2
    (( failures++ ))
  fi
  rm -f "$tmp_out"
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
