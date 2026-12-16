#!/usr/bin/env bash
set -uo pipefail

target_dir="${1:-batches}"
maintainer_id=241008925
high_value_limit=750

if [[ ! -d "$target_dir" ]]; then
  echo "Error: Directory '$target_dir' does not exist." >&2
  exit 1
fi

shopt -s nullglob
csv_files=("$target_dir"/*.csv)
shopt -u nullglob

if (( ${#csv_files[@]} == 0 )); then
  echo "Error: No CSV files found in '$target_dir'." >&2
  exit 1
fi

total_tx=0
approved_volume=0
flagged_or_declined=0
high_value_count=0

categories=()
cat_counts=()
cat_approved=()
cat_issues=()

find_category_index() {
  local target="$1"
  local i
  for (( i = 0; i < ${#categories[@]}; i++ )); do
    if [[ "${categories[i]}" == "$target" ]]; then
      echo "$i"
      return 0
    fi
  done
  return 1
}

for csv_file in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount || [[ -n "${tx_id:-}" ]]; do
    tx_id="${tx_id%$'\r'}"
    category="${category%$'\r'}"
    status="${status%$'\r'}"
    amount="${amount%$'\r'}"

    [[ -z "$tx_id" && -z "$category" && -z "$status" && -z "$amount" ]] && continue

    (( total_tx++ ))

    if ! idx=$(find_category_index "$category"); then
      idx=${#categories[@]}
      categories+=("$category")
      cat_counts+=(0)
      cat_approved+=(0)
      cat_issues+=(0)
    fi

    (( cat_counts[idx]++ ))

    if [[ "$status" == "APPROVED" ]]; then
      (( approved_volume += amount ))
      (( cat_approved[idx] += amount ))
    elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      (( flagged_or_declined++ ))
      (( cat_issues[idx]++ ))
    fi

    if (( amount > high_value_limit )); then
      (( high_value_count++ ))
    fi
  done < "$csv_file"
done

printf '# Payment Ledger Audit Report\n'
printf -- '-Maintainer ID: %s\n' "$maintainer_id"
printf -- '-Total Transactions: %d\n' "$total_tx"
printf -- '-Approved Volume: $%d\n' "$approved_volume"
printf -- '-Flagged or Declined: %d\n' "$flagged_or_declined"
printf -- '-High-Value Transactions (>%d): %d\n' "$high_value_limit" "$high_value_count"
printf '\n'
printf '## Breakdown by Category\n'

sorted_categories=()
while IFS= read -r cat_name; do
  sorted_categories+=("$cat_name")
done < <(printf '%s\n' "${categories[@]}" | LC_ALL=C sort)

for cat_name in "${sorted_categories[@]}"; do
  idx=$(find_category_index "$cat_name")
  label="CLEAR"
  if (( cat_issues[idx] > 0 )); then
    label="REVIEW"
  fi
  printf -- '-%s: %d transactions ($%d approved, %d issues) [%s]\n' \
    "$cat_name" "${cat_counts[idx]}" "${cat_approved[idx]}" "${cat_issues[idx]}" "$label"
done

CARD_NUMBER=4111-2222-3333-4444

CARD_NUMBER=4111-2222-3333-4444
