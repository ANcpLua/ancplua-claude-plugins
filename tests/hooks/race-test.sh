#!/usr/bin/env bash
# Behaviour of three guard hooks: metacognitive-guard/bin/epistemic-guard, metacognitive-guard/bin/ralph-loop and
# exodia/scripts/smart/check-hades-idle.sh. Feeds each small inputs for every pattern and inputs of about 470 KB, far
# past the pipe buffer, and prints one normalized line per case. Each large early-match case runs 5 times: before
# f9da190 (ShellCheck SC2337), grep -q fed from a pipe under pipefail exited on the early match, the writer died of
# SIGPIPE and the match read as a miss in most such runs.
#
# Usage: tests/hooks/race-test.sh [DIR]
#   DIR holds the three scripts to test (default: this checkout's), for example the f9da190^ versions.
# CI compares the output with tests/hooks/expected.txt:
#   diff -u tests/hooks/expected.txt <(bash tests/hooks/race-test.sh)
set -u
# Byte semantics for grep, cut and ${var:0:n}, so macOS (bash 3.2, BSD tools) and Linux (bash 5, GNU tools) agree.
export LC_ALL=C
REPO=$(cd "$(dirname "$0")/../.." && pwd -P)
MG="$REPO/plugins/metacognitive-guard"
EG="${1:-$MG/bin}/epistemic-guard"
RL="${1:-$MG/bin}/ralph-loop"
HI="${1:-$REPO/plugins/exodia/scripts/smart}/check-hades-idle.sh"
W=$(mktemp -d "${TMPDIR:-/tmp}/race-test.XXXXXX")
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/cwd" "$W/root0/scripts/smart" "$W/root3/scripts/smart" "$W/rootnone"
printf '#!/usr/bin/env bash\necho "count: 0"\n' > "$W/root0/scripts/smart/ledger.sh"
printf '#!/usr/bin/env bash\necho "count: 3"\n' > "$W/root3/scripts/smart/ledger.sh"
chmod +x "$W/root0/scripts/smart/ledger.sh" "$W/root3/scripts/smart/ledger.sh"

FILLER=$(for i in $(seq 1 20000); do echo "int x$i = 1; // filler"; done)

# The content goes in through stdin: Linux limits one command-line argument to 128 KiB.
tool_input() { # file_path content
  printf '%s' "$2" | jq -Rs --arg f "$1" '{tool_input:{file_path:$f,content:.}}'
}
eg() { # name file_path content
  local out
  out=$(cd "$W/cwd" && tool_input "$2" "$3" | CLAUDE_PLUGIN_ROOT="$MG" bash "$EG"; echo "exit=$?")
  if [[ "$out" == exit=* ]]; then echo "EG $1: allow ($out)"
  else echo "EG $1: $(printf '%s' "${out%exit=*}" | jq -r '.hookSpecificOutput.permissionDecisionReason' | cut -c1-58) (${out##*$'\n'})"; fi
}
rl() { # name file_path content
  local out
  out=$(cd "$W/cwd" && tool_input "$2" "$3" | bash "$RL"; echo "exit=$?")
  if [[ "$out" == exit=* ]]; then echo "RL $1: silent ($out)"
  else echo "RL $1: $(printf '%s' "${out%exit=*}" | jq -r '.hookSpecificOutput.additionalContext' | cut -c1-48) (${out##*$'\n'})"; fi
}
hi() { # name root teammate
  local err rc
  err=$(cd "$W/cwd" && printf '%s' "$3" | jq -Rs '{teammate_name:.}' \
    | CLAUDE_PLUGIN_ROOT="$W/$2" bash "$HI" 2>&1 >/dev/null); rc=$?
  echo "HI $1: exit=$rc stderr=${err:0:40}"
}

# --- small inputs: every pattern, matching and not matching ---
eg small-datetime      src/Foo.cs   'var t = DateTime.Now;'
eg small-dto-utcnow    src/Foo.cs   'var t = DateTimeOffset.UtcNow;'
eg small-net9          src/Foo.csproj '<TargetFramework>net9.0</TargetFramework>'
eg small-net10-preview docs/x.md    '.NET 10 is still in preview'
eg small-net10-case    src/a.cs     '// .net 10 preview build'
eg small-objlock       src/Foo.cs   'private readonly object _lock = new();'
eg small-newtonsoft    src/Foo.cs   'using Newtonsoft.Json;'
eg small-delay-literal src/Foo.cs   'await Task.Delay(1000);'
eg small-delay-named   src/Foo.cs   'await Task.Delay(millisecondsDelay: 50);'
eg small-delay-ok      src/Foo.cs   'await Task.Delay(TimeSpan.FromSeconds(1), TimeProvider.System);'
eg small-clean         src/Foo.cs   'public sealed class Foo { }'
eg small-docs-datetime README.md    'DateTime.Now is banned'
eg small-dash-n        src/Foo.cs   '-n'
eg small-backslash     src/Foo.cs   'var p = "C:\\new\\DateTime.Now";'
rl small-todo          src/a.py     '# TODO: fix'
rl small-todo-lower    src/a.py     'x = 1  # todo later'
rl small-pragma        src/a.cs     '#pragma warning disable CS0168'
rl small-except        src/a.py     $'try:\n    f()\nexcept:\n    log()'
rl small-catch-ex      src/a.cs     $'try { F(); }\ncatch (Exception e) { Log(e); }'
rl small-rescue-eol    src/a.rb     $'begin\n  f\nrescue\n  g\nend'
rl small-empty-catch   src/a.cs     'try { F(); } catch (IOException e) {}'
rl small-clean         src/a.py     $'def f():\n    return 1'
rl small-docs-todo     README.md    'TODO: write docs'
rl small-151-lines     src/a.py     "$(seq 1 151)"
hi small-auditor       root0  smart-auditor-1
hi small-elim-0        root0  smart-elim-1
hi small-elim-3        root3  smart-elim-1
hi small-empty         root0  ''
hi small-elim-noledger rootnone smart-elim-1

# --- large inputs (~470 KB, far above the pipe buffer) ---
for n in 1 2 3 4 5; do
  eg "large-early-datetime#$n" src/Foo.cs "var t = DateTime.Now;"$'\n'"$FILLER"
  rl "large-early-todo#$n"     src/a.cs   "// TODO fix later"$'\n'"$FILLER"
  rl "large-early-pragma#$n"   src/a.cs   "#pragma warning disable CS0168"$'\n'"$FILLER"
  hi "large-early-elim-0#$n"   root0      "smart-elim-1"$'\n'"$FILLER"
done
eg large-late-datetime src/Foo.cs "$FILLER"$'\n'"var t = DateTime.Now;"
eg large-clean         src/Foo.cs "$FILLER"
rl large-late-todo     src/a.cs   "$FILLER"$'\n'"// TODO fix later"
rl large-clean         src/a.cs   "$FILLER"
hi large-late-elim-0   root0      "$FILLER"$'\n'"smart-elim-1"
hi large-noelim        root0      "$FILLER"
