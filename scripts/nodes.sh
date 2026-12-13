# shellcheck shell=bash
# Helpers to run commands on the lab machines. Source it.
# OLCL_TARGET=local (docker exec) or aws (SSM send-command; see scripts/cloud.sh)
OLCL_TARGET="${OLCL_TARGET:-local}"
# shellcheck source=scripts/cloud.sh
[[ "$OLCL_TARGET" == aws && -z "${NODES_JSON:-}" ]] && source "$(dirname "${BASH_SOURCE[0]}")/cloud.sh"

on() {  # on <node> <command...>
  local node=$1; shift
  if [[ "$OLCL_TARGET" == local ]]; then
    docker exec "olcl-$node" bash -lc "$*"
  else
    ssm_run "$node" "$*"
  fi
}

# Jenkins REST calls run on node1. POSTs with a password need a CSRF crumb tied
# to a session cookie, so each call fetches one first.
_jenkins_curl() {  # _jenkins_curl <curl args...>
  local auth="admin:${LAB_ADMIN_PASSWORD}" base=http://127.0.0.1:8080
  on node1 "j=\$(mktemp); crumb=\$(curl -fsS -c \$j -u '$auth' '$base/crumbIssuer/api/xml?xpath=concat(//crumbRequestField,\":\",//crumb)'); \
    curl -gfsS -b \$j -u '$auth' -H \"\$crumb\" $*; rc=\$?; rm -f \$j; exit \$rc"
}

jenkins_api() {  # jenkins_api <method> <path> [curl args]
  local method=$1 path=$2; shift 2
  _jenkins_curl -X "$method" "'http://127.0.0.1:8080$path'" "$@"
}

jenkins_build() {  # jenkins_build KEY=VALUE ... ; prints the queue item URL
  local params="" kv
  for kv in "$@"; do params+=" --data-urlencode '$kv'"; done
  _jenkins_curl -o /dev/null -w "'%header{location}'" -X POST http://127.0.0.1:8080/job/sample-ci/buildWithParameters "$params"
}

last_build() {  # number of the last sample-ci build (empty if none)
  jenkins_api GET "/job/sample-ci/api/json?tree=lastBuild[number]" | sed -n 's/.*"number":\([0-9]*\).*/\1/p'
}
