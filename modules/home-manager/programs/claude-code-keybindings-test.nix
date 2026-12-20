# Runs the activation entry that merges `programs.claude-code.keybindings` on
# sample files.
# Run it with `nix build .#checks.x86_64-linux.claude-keybindings`.
{
  pkgs,
  # The Home Manager configuration of a host that declares key bindings.
  homeConfig,
}:
let
  inherit (pkgs) lib;
  cfg = homeConfig.programs.claude-code;

  # The entry with the path of a file in the build folder.
  merge = pkgs.writeText "merge-keybindings" (
    lib.replaceStrings [ "${cfg.configDir}/keybindings.json" ] [ "keybindings.json" ]
      homeConfig.home.activation.claudeCodeKeybindings.data
  );

  # Sorted by context. The entry uses its own order.
  declared = pkgs.writeText "declared.json" (
    builtins.toJSON (
      lib.mapAttrsToList (context: bindings: { inherit context bindings; }) cfg.keybindings
    )
  );
in
pkgs.runCommand "claude-keybindings-test" { nativeBuildInputs = [ pkgs.jq ]; } ''
  fail() {
    echo "FAIL: $*" >&2
    if [[ -e keybindings.json ]]; then cat keybindings.json >&2; fi
    exit 1
  }

  merge() {
    (
      set -eu
      errorEcho() { echo "$*" >&2; }
      source ${merge}
    )
  }

  # usage: expect <name> <jq filter that must be true>
  expect() {
    jq -e --slurpfile declared ${declared} "$2" keybindings.json > /dev/null || fail "$1"
    echo "ok: $1"
  }

  # usage: merge_twice <name>
  merge_twice() {
    merge || fail "$1: the merge failed"
    cp keybindings.json once.json
    merge || fail "$1: the second merge failed"
    cmp keybindings.json once.json || fail "$1: the second merge changed the file"
  }

  grep -q keybindings.json ${merge} || fail "the entry does not use the test path"
  if grep -qF ${lib.escapeShellArg cfg.configDir} ${merge}; then fail "the entry uses the real path"; fi

  merge_twice "missing file"
  expect "a missing file gets only the declared keys" '(.bindings | sort_by(.context)) == $declared[0]'
  expect "a focused pane wins over the conversation" '
    [.bindings[].context] | index("Scroll") < index("Pane")'
  [[ -f keybindings.json && ! -L keybindings.json && -w keybindings.json ]] || fail "the file is not writable"

  cat > keybindings.json <<'JSON'
  {
    "note": "stays",
    "bindings": [
      { "context": "Scroll", "bindings": { "pageup": "scroll:pageUp", "x": "scroll:top" } },
      { "context": "Scroll", "bindings": { "pagedown": "scroll:pageDown" } },
      { "context": "Chat", "bindings": { "ctrl+alt+g": "command:orca-agent-view" } }
    ]
  }
  JSON
  merge_twice "existing file"
  expect "undeclared entries stay, and declared keys replace old values" '
    .note == "stays" and .bindings[:2] == [
      { context: "Scroll", bindings: { x: "scroll:top" } },
      { context: "Chat", bindings: { "ctrl+alt+g": "command:orca-agent-view" } }
    ] and (.bindings[2:] | sort_by(.context)) == $declared[0]'

  for broken in '{ "bindings": [' '{"bindings":{}}' '[]'; do
    printf '%s' "$broken" > keybindings.json
    cp keybindings.json before.json
    if merge; then fail "the merge accepts a broken file: $broken"; fi
    cmp keybindings.json before.json || fail "the merge changed a broken file: $broken"
    echo "ok: a broken file stays unchanged: $broken"
  done

  touch $out
''
