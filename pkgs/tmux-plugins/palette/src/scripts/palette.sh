#!/usr/bin/env bash

# Command palette for tmux. It lists the key bindings of the prefix and root
# tables and the curated commands of @palette-commands-file in fzf.
#
# palette.sh <client> <pane> <action-file>
#   The palette binding runs this. It opens the popup and, after the popup
#   closes, writes the chosen action as tmux commands to <action-file>. The
#   binding then sources <action-file>. See palette.tmux.
#
# palette.sh --pick <rows-file> <choice-file>
#   The popup runs this. It writes the chosen row to <choice-file>.
#
# The script writes nothing to stdout and exits 0, because run-shell shows any
# output and any failure in the pane.

set -uo pipefail

# shellcheck disable=SC2088 # open_palette expands ~ as it does for a user value.
default_commands_file="~/.tmux/palette-commands.tsv"
store_path_re='/nix/store/[a-z0-9]{32}-'
# The unit separator never occurs in key names, notes, or commands. A tab does
# not work here, because `read` merges adjacent tabs and loses an empty note.
field_sep=$'\x1f'

strip_store_paths() {
    local text="$1"
    while [[ $text =~ $store_path_re ]]; do
        text="${text/"${BASH_REMATCH[0]}"/}"
    done
    printf '%s' "$text"
}

# Prints one word of tmux command syntax. tmux has no escape inside single
# quotes, so a value with a single quote goes in double quotes, where \, ",
# and $ need a backslash.
tmux_quote() {
    local value="$1"
    if [[ $value != *"'"* ]]; then
        printf "'%s'" "$value"
        return
    fi
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//\$/\\\$}"
    printf '"%s"' "$value"
}

# Each row is <kind><TAB><data><TAB><display>. fzf shows only <display>.
print_binding_rows() {
    local own_key="$1" prefix="$2"
    local table key note command label title

    for table in prefix root; do
        while IFS="$field_sep" read -r key note command; do
            if [[ $key =~ (Mouse|Wheel|Click) ]]; then
                continue
            fi
            if [[ $table == prefix && $key == "$own_key" ]]; then
                continue
            fi
            if [[ $table == prefix ]]; then
                label="$prefix $key"
            else
                label="$key"
            fi
            title="$note"
            if [[ -z $title ]]; then
                title="$(strip_store_paths "$command")"
            fi
            printf 'key\t%s %s\t%-12s %s\n' "$table" "$key" "$label" "$title"
        done < <(tmux list-keys -T "$table" -F "#{key_string}${field_sep}#{key_note}${field_sep}#{key_command}")
    done
}

# Each line of the file is <title><TAB><tmux command>. A line that starts with
# `#`, a blank line, and a line with no tab are skipped. A missing file gives
# no rows.
print_command_rows() {
    local file="$1"
    local line title command

    if [[ ! -r $file ]]; then
        return 0
    fi
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ -z $line || $line == \#* || $line != *$'\t'* ]]; then
            continue
        fi
        title="${line%%$'\t'*}"
        command="${line#*$'\t'}"
        # A tab in the command would split the row. tmux treats it as a space.
        command="${command//$'\t'/ }"
        if [[ -z $title || -z $command ]]; then
            continue
        fi
        printf 'cmd\t%s\t%-12s %s\n' "$command" "" "$title"
    done < "$file"
}

pick() {
    local rows_file="$1" choice_file="$2"

    fzf \
        --delimiter=$'\t' \
        --with-nth=3 \
        --no-multi \
        --height=100% \
        --prompt 'Palette> ' \
        --header 'enter runs, esc closes' \
        < "$rows_file" > "$choice_file"
}

open_palette() {
    local client="$1" pane="$2" action_file="$3"
    local own_key prefix commands_file work_dir kind data table key action

    rm -f -- "$action_file"

    own_key="$(tmux show-option -gqv @palette-key)"
    own_key="${own_key:-Enter}"
    prefix="$(tmux show-option -gv prefix)"
    commands_file="$(tmux show-option -gqv @palette-commands-file)"
    commands_file="${commands_file:-$default_commands_file}"
    commands_file="${commands_file/#\~/$HOME}"

    work_dir="$(mktemp -d "${TMPDIR:-/tmp}/tmux-palette.XXXXXX")" || return 0
    # shellcheck disable=SC2064 # Expand work_dir now, while it is set.
    trap "rm -rf -- '$work_dir'" EXIT

    {
        print_binding_rows "$own_key" "$prefix"
        print_command_rows "$commands_file"
    } > "$work_dir/rows"

    # With -E, display-popup returns when the popup closes.
    tmux display-popup -c "$client" -t "$pane" -E -w 80% -h 80% -T ' palette ' \
        "$(printf '%q ' "$0" --pick "$work_dir/rows" "$work_dir/choice")" || return 0

    if [[ ! -s $work_dir/choice ]]; then
        return 0
    fi
    IFS=$'\t' read -r kind data _ < "$work_dir/choice"

    case $kind in
        key)
            table="${data%% *}"
            key="${data#* }"
            action="send-keys -K -c $(tmux_quote "$client")"
            if [[ $table == prefix ]]; then
                action+=" $(tmux_quote "$prefix")"
            fi
            action+=" $(tmux_quote "$key")"
            ;;
        cmd)
            action="$data"
            ;;
        *)
            return 0
            ;;
    esac

    (umask 077 && printf '%s\n' "$action" > "$action_file")
}

if [[ ${1:-} == --pick && $# -eq 3 ]]; then
    pick "$2" "$3"
    exit 0
fi

if [[ $# -eq 3 ]]; then
    open_palette "$1" "$2" "$3"
    exit 0
fi

echo "usage: palette.sh <client> <pane> <action-file>" >&2
exit 2
