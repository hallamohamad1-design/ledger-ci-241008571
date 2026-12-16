#!/usr/bin/env bash

failures=0

pass() {
  echo "[PASS] $1"
}

fail() {
  echo "[FAIL] $1" >&2
  failures=$((failures + 1))
}

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then
      pass "Directory $dir exists"
    else
      fail "Missing directory: $dir"
    fi
  done

  if [[ -f tests/expected_output.txt ]]; then
    pass "tests/expected_output.txt exists"
  else
    fail "Missing file: tests/expected_output.txt"
  fi
}

check_scripts() {
  local script first_line
  for script in scripts/*.sh; do
    if [[ ! -e "$script" ]]; then
      fail "No scripts found in scripts/"
      return
    fi

    first_line=$(head -n 1 "$script")
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "$script has a valid shebang"
    else
      fail "$script has an invalid shebang: $first_line"
    fi

    if [[ -x "$script" ]]; then
      pass "$script is executable"
    else
      fail "$script is not executable"
    fi

    if bash -n "$script"; then
      pass "$script passes syntax check"
    else
      fail "$script has syntax errors"
    fi
  done
}

check_secrets() {
  if grep -rnE --exclude="check_ledger.sh" "(CARD_NUMBER=|CVV=|SECRET_KEY=)" batches scripts; then
    fail "Secret pattern found in batches/ or scripts/"
  else
    pass "No secrets found"
  fi
}

check_batches() {
  local file line_num tx_id category status amount extra
  for file in batches/*.csv; do
    if [[ ! -s "$file" ]]; then
      fail "$file is empty or missing"
      continue
    fi

    line_num=0
    while IFS=, read -r tx_id category status amount extra; do
      line_num=$((line_num + 1))

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        fail "$file line $line_num: expected exactly 4 columns"
      elif [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$file line $line_num: invalid status '$status'"
      elif [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$file line $line_num: invalid amount '$amount'"
      fi
    done < "$file"

    if (( line_num > 0 )); then
      pass "$file schema is valid"
    fi
  done
}

check_functional_test() {
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    pass "Functional test matches expected output"
  else
    fail "Functional test output differs from tests/expected_output.txt"
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
fi

echo "RESULT: $failures CHECK(S) FAILED!" >&2
exit 1
