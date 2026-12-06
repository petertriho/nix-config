usage() {
  cat <<'EOF'
Usage: vulnscan [OPTIONS] [PATH...]

Scan the runtime closure of installed Nix packages for known CVEs with vulnix.
Without PATH, scan each of these that exists: the current system, the current
home-manager generation, and ~/.nix-profile.

Options:
  -w, --whitelist FILE  Load a vulnix TOML whitelist. Repeat for more files.
  -m, --min-score N     Show only findings with a CVSSv3 score of N or more.
                        If N is more than 0, findings without a score are hidden.
  -j, --json            Print the findings as JSON.
  -h, --help            Show this help.

Exit status: 0 if no findings are shown, 1 if findings are shown, 2 on error.
EOF
}

die() {
  echo "vulnscan: $*" >&2
  exit 2
}

whitelists=()
paths=()
min_score=0
json=0

while [ "$#" -gt 0 ]; do
  case "$1" in
  -w | --whitelist)
    [ "$#" -ge 2 ] || die "$1 needs a file"
    whitelists+=("$2")
    shift 2
    ;;
  -m | --min-score)
    [ "$#" -ge 2 ] || die "$1 needs a number"
    min_score="$2"
    shift 2
    ;;
  -j | --json)
    json=1
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  --)
    shift
    paths+=("$@")
    break
    ;;
  -*) die "unknown option: $1 (see --help)" ;;
  *)
    paths+=("$1")
    shift
    ;;
  esac
done

[[ $min_score =~ ^(0|[1-9][0-9]*)([.][0-9]+)?$ ]] || die "--min-score needs a number, not '$min_score'"

# vulnix calls nix-store and nix from PATH, so they match the daemon.
command -v nix-store >/dev/null || die "nix-store is not on PATH"

state_home="${XDG_STATE_HOME:-$HOME/.local/state}"

vulnix_args=(--closure --json)
for whitelist in "${whitelists[@]}"; do
  vulnix_args+=(--whitelist "$whitelist")
done

if [ "${#paths[@]}" -eq 0 ]; then
  if [ -e /run/current-system ]; then
    paths+=(/run/current-system)
  fi
  if [ -e "$state_home/home-manager/gcroots/current-home" ]; then
    paths+=("$state_home/home-manager/gcroots/current-home")
  fi
  if [ -e "$HOME/.nix-profile" ]; then
    vulnix_args+=(--profile "$HOME/.nix-profile")
  fi
  if [ "${#paths[@]}" -eq 0 ] && [ ! -e "$HOME/.nix-profile" ]; then
    die "found no system, home-manager generation, or ~/.nix-profile to scan"
  fi
fi

raw="$(mktemp)"
trap 'rm -f "$raw"' EXIT

vulnix_status=0
vulnix "${vulnix_args[@]}" "${paths[@]}" >"$raw" || vulnix_status=$?

# vulnix exits 2 when it finds advisories and also when it fails. Only a
# successful run prints a JSON array.
if ! jq -e 'type == "array"' "$raw" >/dev/null 2>&1; then
  die "vulnix failed with exit status $vulnix_status"
fi

# One row for each package and CVE, highest score first.
findings="$(
  jq -c '
    [ .[]
      # home-manager generates fish completions from man pages. They contain
      # no code from the package and only repeat its findings.
      | select((.version // "") | endswith("-fish-completions") | not)
      # Interpreter environments such as perl-5.42.3-env repeat the findings
      # of the interpreter they wrap.
      | (.name | sub("-env$"; "")) as $package
      | .pname as $pname
      | .cvssv3_basescore as $scores
      | .affected_by[]
      | { package: $package, pname: $pname, cve: ., score: $scores[.] }
    ]
    | unique_by([.package, .cve])
    | sort_by([-(.score // 0), .package, .cve])
  ' "$raw"
)"

at_or_above() {
  jq -c --argjson min "$min_score" \
    'map(select(if $min > 0 then .score != null and .score >= $min else true end))'
}

# shellcheck disable=SC2016 # `$n` is a jq variable, not a shell variable.
jq_defs='
  def score: if . == null then "-" elif . == floor then "\(floor).0" else tostring end;
  def pad($n): . + ([range(0; [$n - length, 0] | max)] | map(" ") | join(""));
  def count($noun): "\(.) \($noun)\(if . == 1 then "" else "s" end)";
'

# Print findings as a table. $1 is the minimum score that selected them.
render() {
  jq -r --argjson min "$1" "$jq_defs"'
    if length == 0 and $min > 0 then
      "No known CVEs with a score of \($min) or more."
    elif length == 0 then
      "No known CVEs found."
    else
      ("SCORE  " + ("CVE" | pad(18)) + "PACKAGE"),
      (.[] | (.score | score | pad(7)) + (.cve | pad(18)) + .package),
      "",
      "\(length | count("finding")) in \(map(.package) | unique | length | count("package")).",
      "Details: https://nvd.nist.gov/vuln/detail/<CVE>"
    end
  '
}

shown="$(at_or_above <<<"$findings")"
if [ "$json" -eq 1 ]; then
  jq . <<<"$shown"
else
  render "$min_score" <<<"$shown"
fi

[ "$(jq length <<<"$shown")" -eq 0 ] || exit 1
