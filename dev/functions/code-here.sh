#!/bin/sh

# Open the current directory in Zed if installed, falling back to VS Code,
# then close the current shell session.
code-here() {
	local zed_cmd vscode_cmd
	zed_cmd="${zed_bin:-$(command -v zed 2>/dev/null || true)}"
	vscode_cmd="${vscode_bin:-$(command -v code-insiders 2>/dev/null || true)}"

	if [ -n "$zed_cmd" ] && [ -x "$zed_cmd" ]; then
		"$zed_cmd" . >/dev/null 2>&1 &
		sleep 0.5
		disown 2>/dev/null || true
		exit
	elif [ -n "$vscode_cmd" ] && [ -x "$vscode_cmd" ]; then
		"$vscode_cmd" --no-proxy-server . &
		sleep 0.5
		disown 2>/dev/null || true
		exit
	else
		printf '%s\n' "code-here: neither zed nor vscode is installed" >&2
		return 1
	fi
}
