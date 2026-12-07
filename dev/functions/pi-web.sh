#!/bin/sh

pi-web() {
	local bin log_dir log_file cmd waited
	bin="${pi_web_bin:-}"
	if [ -z "$bin" ] || [ ! -x "$bin" ]; then
		if [ -n "${ZSH_VERSION:-}" ]; then
			bin="$(whence -p pi-web 2>/dev/null || true)"
		elif [ -n "${BASH_VERSION:-}" ]; then
			bin="$(type -P pi-web 2>/dev/null || true)"
		else
			bin="$(command -v pi-web 2>/dev/null || true)"
		fi
	fi
	if [ -z "$bin" ] || [ ! -x "$bin" ]; then
		printf 'pi-web is not installed or not in PATH.\n' >&2
		return 1
	fi

	cmd="${1:-}"
	case "$cmd" in
	start)
		shift
		log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/pi-web"
		log_file="$log_dir/pi-web.log"
		mkdir -p "$log_dir"

		if [ "$#" -eq 0 ] && "$bin" status 2>/dev/null | grep -q 'http://'; then
			"$bin" status
			return 0
		fi

		(nohup "$bin" --no-open "$@" </dev/null >"$log_file" 2>&1 &)

		waited=0
		while [ "$waited" -lt 10 ]; do
			if "$bin" status 2>/dev/null | grep -q 'http://'; then
				"$bin" status
				printf 'Logs: %s\n' "$log_file"
				return 0
			fi
			sleep 1
			waited=$((waited + 1))
		done

		printf 'pi-web did not report ready within 10s. Check logs: %s\n' "$log_file" >&2
		return 1
		;;
	status)
		shift
		"$bin" status "$@"
		;;
	stop)
		shift
		"$bin" stop "$@"
		;;
	*)
		"$bin" "$@"
		;;
	esac
}
