#!/usr/bin/env bash
# 非対話の論文調査・リサーチ用 Claude Code ラッパー（agmsg フック・10分watch・常駐監視ツール完全抑制）。
# 使い方: sh discussion/claude-research-turn.sh <low|medium|high> <prompt_file> <out_md_file> [extra claude args...]
set -euo pipefail
EFFORT="${1:-medium}"
PROMPT_FILE="${2:?prompt_file required}"
OUT_MD="${3:?out_md_file required}"
shift 3 || true
case "$EFFORT" in low|medium|high) ;; *) echo "effort は low|medium|high" >&2; exit 1;; esac
[ -f "$PROMPT_FILE" ] || { echo "prompt_file がない: $PROMPT_FILE" >&2; exit 1; }

unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_USE_FOUNDRY
claude auth status 2>/dev/null | grep -q '"authMethod": *"claude.ai"' \
  || { echo "claude.ai のサブスクでログインしていないため走らせない。" >&2; exit 1; }

LAB="$HOME/bridge-agency-lab"
LOG="$LAB/discussion/.claude-turns"; mkdir -p "$LOG"
TS="$(date +%Y%m%d-%H%M%S)"
JSONL="$LOG/$TS-research-$EFFORT.jsonl"
ERR="$LOG/$TS-research-$EFFORT.err"

BP_BEFORE="$(git -C "$HOME/bridge-protocol" status --porcelain)"
EXP_BEFORE="$(git -C "$LAB" status --porcelain -- experiments/)"

# agmsg の SessionStart フック・10 分 watch・常駐監視・他セッション送信を物理遮断
DISALLOWED="NotebookEdit,Monitor,CronCreate,CronDelete,CronList,ScheduleWakeup,RemoteTrigger,SendMessage,ListAgents,EnterWorktree,ExitWorktree"

set +e
(cd "$LAB" && claude -p --model opus --effort "$EFFORT" \
  --settings '{"disableAllHooks":true}' \
  --permission-mode bypassPermissions --no-session-persistence \
  --disallowedTools "$DISALLOWED" \
  --output-format stream-json --verbose "$@" < "$PROMPT_FILE") > "$JSONL" 2> "$ERR"
RC=$?
set -e

BP_AFTER="$(git -C "$HOME/bridge-protocol" status --porcelain)"
if [ "$BP_BEFORE" != "$BP_AFTER" ]; then
  echo "ERROR: ~/bridge-protocol status changed during claude-research-turn!" >&2
  exit 99
fi
EXP_AFTER="$(git -C "$LAB" status --porcelain -- experiments/)"
if [ "$EXP_BEFORE" != "$EXP_AFTER" ]; then
  echo "ERROR: experiments/ status changed during claude-research-turn!" >&2
  exit 98
fi

python3 - "$JSONL" "$OUT_MD" "$RC" <<'PY'
import json, sys
jsonl, out_md, rc = sys.argv[1:]
hooks, tools, results = [], [], []
for line in open(jsonl):
    line = line.strip()
    if not line:
        continue
    d = json.loads(line)
    t = d.get("type")
    if t == "system" and "hook" in str(d.get("subtype")):
        hooks.append(d.get("subtype"))
    elif t == "assistant":
        for c in d.get("message", {}).get("content", []):
            if c.get("type") == "tool_use":
                tools.append(c.get("name"))
    elif t == "result" and d.get("result"):
        results.append(d["result"])
if not results:
    print(f"claude-research-turn 失敗 (rc={rc}, hooks={hooks}, tools={tools}) ログ {jsonl}", file=sys.stderr)
    sys.exit(1)
body = results[0].strip()
open(out_md, "w").write(body + "\n")
print(f"claude-research-turn 完了: hooks={len(hooks)} tools={len(tools)} ({tools[:15]}) chars={len(body)} -> {out_md}")
PY
