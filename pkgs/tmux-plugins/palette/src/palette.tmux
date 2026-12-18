#!/usr/bin/env bash

# The binding runs scripts/palette.sh, which waits while the popup is open and
# then writes the chosen action as tmux commands to a file for this client.
# The binding sources that file next, in the command queue of the client that
# pressed the key. Then the action runs like a key press: prompts such as
# confirm-before and command-prompt get keyboard input, and the current pane
# is the pane that opened the palette.
#
# The action file sits beside the server socket, in a folder only the user can
# read, and its name holds the client pid, so two clients never share it.

set -euo pipefail

plugin_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

key="$(tmux show-option -gqv @palette-key)"
key="${key:-Enter}"

# A tmux word in single quotes keeps every character, and tmux has no escape
# inside single quotes. Thus a key with a single quote goes in double quotes.
if [[ $key == *"'"* ]]; then
    key_word="\"${key//\"/\\\"}\""
else
    key_word="'${key}'"
fi

action_file='#{socket_path}-palette-#{client_pid}.conf'

tmux source-file - << EOF
bind-key -N "Command palette" ${key_word} run-shell "'${plugin_dir}/scripts/palette.sh' '#{client_name}' '#{pane_id}' '${action_file}'" \; source-file -q -F '${action_file}' \; run-shell -b "rm -f -- '${action_file}'"
EOF
