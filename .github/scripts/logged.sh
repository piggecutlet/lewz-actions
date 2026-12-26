start_logged() {
  local fn=$1
  local suffix=${2:+_$2}
  local wf
  wf=$(basename "${GITHUB_WORKFLOW_REF%%@*}" .yml)
  mkdir -p logs
  LOG="logs/$(TZ=Asia/Tokyo date +%Y/%m/%d/%H%M%S)_${wf}${suffix}_${GITHUB_RUN_ID}.log"
  mkdir -p "$(dirname "$LOG")"
  echo "LOG=$LOG" >> "$GITHUB_ENV"
  export RUN_STARTED_AT
  RUN_STARTED_AT=$(date +%s)
  echo "RUN_STARTED_AT=$RUN_STARTED_AT" >> "$GITHUB_ENV"
  set +e
  set -m
  ( "$fn" ) >> "$LOG" 2>&1 &
  local pid=$!
  set +m
  echo "RUN_PGID=$pid" >> "$GITHUB_ENV"
  local n=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 10
    n=$((n + 1))
    if [ "$n" -eq 6 ] || [ $((n % ${LOG_EVERY:-30})) -eq 0 ]; then
      echo
      echo "----- $(TZ=Asia/Tokyo date +%H:%M:%S) -----"
      { grep -aE '[0-9]+ / [0-9]+ [^ ]+$' "$LOG" | tail -n 1; tail -n 30 "$LOG"; } | openssl enc -aes-256-cbc -pbkdf2 -salt -pass env:LOG_KEY | base64 -w 1000
      echo
    fi
  done
  wait "$pid"
  CODE=$?
  echo "CODE=$CODE" >> "$GITHUB_ENV"
  echo "RUN_CODE=$CODE" >> "$GITHUB_ENV"
  set -e
}

finish_logged() {
  if [ -f src/scripts/core/_ci.mjs ] && [ -f src/web_local/data/accounts.json ]; then
    (
      cd src
      timeout 180 node -e "import('./scripts/core/_ci.mjs').then((m) => m.finishRun())"
    ) >> "$LOG" 2>&1 || true
  fi
  openssl enc -aes-256-cbc -pbkdf2 -salt -pass env:LOG_KEY -in "$LOG" -out "${LOG%.log}"
  rm "$LOG"
  git add logs
  git commit -m "logs"
  for i in 1 2 3 4 5; do
    git pull --rebase && git push && break
    sleep $((RANDOM % 20 + 5))
  done
  exit "${CODE:-1}"
}

run_logged() {
  start_logged "$@"
  finish_logged
}
