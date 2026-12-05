#!/usr/bin/env bash
# GAMP-ID: FS-173-HDS-010-SDS-010-SMS-020
# GAMP-SCOPE: software-module-test
#
# SPEC:   GAMP/SMS/FS-173-HDS-010-SDS-010-SMS-020.md
# OWNER:  network-forwarding-model
# MODULE: the forwarding-model row of the FS-173 layer boundary contract
#
# positive   compiler output builds a forwarding model that carries the
#            compiler's source audit unchanged and names each derivation source
# negative 1 a raw intent is rejected with E_NFM_INPUT_CLASS
# negative 2 a raw inventory is rejected with E_NFM_INPUT_CLASS
# negative 3 a renderer artifact is rejected with E_NFM_INPUT_CLASS
set -euo pipefail

repo_root="${SMS_TEST_REPO_ROOT:-$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)}"
case_dir="${repo_root}/tests/lib/FS-173-HDS-010-SDS-010-SMS-020"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

fail() {
  printf 'FAIL forwarding-model-boundary: %s\n' "$*" >&2
  exit 1
}

system="$(nix eval --no-write-lock-file --impure --raw --expr 'builtins.currentSystem')"

eval_case() {
  local expr="$1"
  shift
  nix eval --no-write-lock-file --impure --json --expr "${expr}" "$@"
}

report="${tmp_dir}/report.json"
if ! NFM_REPO="${repo_root}" NFM_SYSTEM="${system}" eval_case '
  import "'"${case_dir}"'/report.nix" {
    repoRoot = builtins.getEnv "NFM_REPO";
    system = builtins.getEnv "NFM_SYSTEM";
  }
' >"${report}" 2>"${tmp_dir}/positive.err"; then
  fail "compiler output did not build a forwarding model:
$(cat "${tmp_dir}/positive.err")"
fi

jq -e '.compilerAuditLength > 0 and .carriedAuditEqualsCompilerAudit' "${report}" >/dev/null \
  || fail "the forwarding model did not carry the compiler source audit unchanged"

jq -e '.normalizationCount > 0 and all(.normalizationSources[]; . != "")' "${report}" >/dev/null \
  || fail "a derived normalization entry names no source"

run_negative() {
  local class="$1"
  local name="$2"
  local out="${tmp_dir}/${name}.out"
  local err="${tmp_dir}/${name}.err"

  set +e
  NFM_REPO="${repo_root}" NFM_SYSTEM="${system}" NFM_CLASS="${class}" eval_case '
    import "'"${case_dir}"'/negative.nix" {
      repoRoot = builtins.getEnv "NFM_REPO";
      system = builtins.getEnv "NFM_SYSTEM";
      class = builtins.getEnv "NFM_CLASS";
    }
  ' >"${out}" 2>"${err}"
  local rc=$?
  set -e

  ((rc != 0)) || fail "${name}: the foreign input built a forwarding model instead of failing closed"
  grep -Fq 'E_NFM_INPUT_CLASS' "${err}" || fail "${name}: the rejection did not carry E_NFM_INPUT_CLASS
$(cat "${err}")"
  [[ ! -s "${out}" ]] || fail "${name}: the rejected input still produced a model"
}

run_negative intent raw-intent
run_negative inventory raw-inventory
run_negative renderer renderer-output

recovery_report="${tmp_dir}/recovery.json"
if ! NFM_REPO="${repo_root}" NFM_SYSTEM="${system}" eval_case '
  import "'"${case_dir}"'/recovery.nix" {
    repoRoot = builtins.getEnv "NFM_REPO";
    system = builtins.getEnv "NFM_SYSTEM";
  }
' >"${recovery_report}" 2>"${tmp_dir}/recovery.err"; then
  fail "wrapping the same intent as compiler output did not build:
$(cat "${tmp_dir}/recovery.err")"
fi
jq -e '. > 0' "${recovery_report}" >/dev/null || fail "the recovery build produced no enterprise"

echo "PASS forwarding-model-boundary"
