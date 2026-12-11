#!/bin/sh

pi-web() {
	local bin log_dir log_file cmd waited port target have_target base candidates count enc abs url status_out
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
	open)
		shift
		# Upstream `open` only takes --port and opens the bare server URL, so
		# handle the optional path here: resolve it, pick the running server
		# from `status` (mirroring upstream's --port selection), and open
		# `<base>/?cwd=<url-encoded absolute path>` (the param the web UI reads).
		port=""
		target=""
		have_target=0
		while [ "$#" -gt 0 ]; do
			case "$1" in
			-h | --help)
				"$bin" open "$@"
				return $?
				;;
			--port)
				if [ "$#" -lt 2 ]; then
					printf 'pi-web open: --port needs a value.\n' >&2
					return 1
				fi
				port="$2"
				shift 2
				;;
			--port=*)
				port="${1#--port=}"
				shift
				;;
			-p)
				if [ "$#" -lt 2 ]; then
					printf 'pi-web open: -p needs a value.\n' >&2
					return 1
				fi
				port="$2"
				shift 2
				;;
			-p=*)
				port="${1#-p=}"
				shift
				;;
			-p?*)
				port="${1#-p}"
				shift
				;;
			--*)
				printf 'pi-web open: unknown option %s\nUsage: pi-web open [path] [--port <port>]\n' "$1" >&2
				return 1
				;;
			*)
				if [ "$have_target" -eq 1 ]; then
					printf 'pi-web open: only one path may be given.\nUsage: pi-web open [path] [--port <port>]\n' >&2
					return 1
				fi
				target="$1"
				have_target=1
				shift
				;;
			esac
		done
		if [ -n "$port" ]; then
			case "$port" in
			*[!0-9]*)
				printf 'pi-web open: port must be a non-negative integer.\n' >&2
				return 1
				;;
			esac
		fi
		if [ "$have_target" -eq 0 ]; then
			target="$PWD"
		fi
		case "$target" in
		'~') target="$HOME" ;;
		'~'/*) target="$HOME${target#\~}" ;;
		esac
		if [ ! -d "$target" ]; then
			printf "pi-web open: '%s' is not a directory.\n" "$target" >&2
			return 1
		fi
		abs="$(cd -- "$target" 2>/dev/null && pwd -P)" || return 1
		status_out="$("$bin" status 2>/dev/null || true)"
		candidates="$(printf '%s\n' "$status_out" | grep 'http://' || true)"
		if [ -n "$port" ]; then
			candidates="$(printf '%s\n' "$candidates" | grep -E "http://[^[:space:]]*:${port}[^0-9]" || true)"
		fi
		count="$(printf '%s\n' "$candidates" | grep -c 'http://' || true)"
		if [ "$count" -eq 0 ]; then
			if [ -n "$port" ]; then
				printf 'No pi-web server is running on port %s.\n' "$port" >&2
			else
				printf 'No pi-web server is running.\n' >&2
			fi
			printf "Run 'pi-web start' first.\n" >&2
			return 1
		fi
		if [ "$count" -gt 1 ]; then
			printf 'Several pi-web servers are running:\n%s\nPass --port <port> to choose one.\n' "$candidates" >&2
			return 1
		fi
		base="$(printf '%s\n' "$candidates" | awk '{print $1}')"
		enc="$(node -e 'process.stdout.write(encodeURIComponent(process.argv[1]))' "$abs")" || {
			printf 'pi-web open: failed to URL-encode cwd %s.\n' "$abs" >&2
			return 1
		}
		url="${base%/}/?cwd=$enc"
		printf 'Opening %s\n' "$url"
		open "$url"
		;;
	*)
		"$bin" "$@"
		;;
	esac
}
