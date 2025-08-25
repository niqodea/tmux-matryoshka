#!/bin/bash

declare -r user_prefix=@matryoshka
declare -rA default_params=(
	# default keybinds
	[down_keybind]=F1
	[up_keybind]=F2
	[up_recursive_keybind]=F3
	# where the magic happens
	[depth_var]=MATRYOSHKA_COUNTER
	[inactive_table]=matryoshka-inactive
	# Inactive state indication. $inactive_style_option is updated
	# depending on $inactive_indication:
	#   style-assignment - target option is directly set to:
	#     $inactive_style_value
	#   style-transform - target option value is transformed by:
	#     sed $inactive_style_transform
	#   custom - user manually sets $inactive_session_update:
	#     a tmux command run in the previously active tmux session each
	#     time the user descends a level
	[inactive_indication]=style-assignment
	[inactive_style_option]=status-style
	[inactive_style_value]=bg=colour238,fg=colour245
	[inactive_style_transform]='s/color236/color254/g;s/color45/color196/g'
	# Or you can override this directly
	[inactive_session_update]=...
)

resolve_params() {
	# param = @matryoshka/param ?: default_params[param]
	local -n p; for p in "${!default_params[@]}"; do
		p=$(tmux show-option -gqv $user_prefix/${!p})
		p=${p:-${default_params[${!p}]}}
	done

	if [[ $inactive_indication = style-assignment ]]; then
		inactive_session_update="$(printf 'tmux set-option %s "%s"' \
			$inactive_style_option "$inactive_style_value")"
	elif [[ $inactive_indication = style-transform ]]; then
		inactive_session_update="\
			run-shell 'tmux set-option $inactive_style_option \"\$( \
				tmux show-option -gqv $inactive_style_option    \
				| sed \"$inactive_style_transform\")\"'"
	elif [[ $inactive_indication = custom ]]; then
		return 0
	else
		>&2 echo "Error: unknown inactive indication method:" \
			"$inactive_indication"
		exit 1
	fi
}

resolve_params

# Down: disable the outer-most active tmux
tmux bind-key -T root $down_keybind "$(cat <<- EOD
	set-environment $depth_var 1
	set-option key-table $inactive_table
	set-option prefix None
	set-option prefix2 None
	$inactive_session_update
	EOD
)"

tmux bind-key -T $inactive_table $down_keybind "$(cat <<- EOD
	run-shell 'tmux set-environment $depth_var \$((++$depth_var))'
	send-keys $down_keybind
	EOD
)"

# Up: enable the inner-most inactive tmux
tmux bind-key -T root $up_keybind \
	'display-message "Error: no inactive tmux to enable"'

tmux bind-key -T $inactive_table $up_keybind "$(cat <<- EOD
	run-shell 'tmux set-environment $depth_var \$((--$depth_var))'
	if-shell '(($depth_var))' 'send-keys $up_keybind' {
		set-environment -u $depth_var
		set-option -u key-table
		set-option -u prefix
		set-option -u prefix2
		set-option -u $inactive_style_option
	}
	EOD
)"

# Up recursive: enable all tmux instances recursively
# Useful to go back to top-level tmux or reset broken counters
tmux bind -T root $up_recursive_keybind \
	'send-keys ""' # no-op

tmux bind -T $inactive_table $up_recursive_keybind "$(cat <<- EOD
	send-keys $up_recursive_keybind
	set-environment -u $depth_var
	set-option -u key-table
	set-option -u prefix
	set-option -u prefix2
	set-option -u $inactive_style_option
	EOD
)"
