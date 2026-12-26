#!/bin/sh

# _pw_* globals are set by pi-web() before dispatching to the helpers below.

_pi_web_xml_escape() {
	printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

_pi_web_write_plist() {
	# $1 is the RunAtLoad value (true or false). The plist snapshots the bin
	# path and PATH because LaunchAgents start with a minimal environment;
	# refreshing it on every command keeps it correct across upgrades.
	local run_at_load program wrapper bin_xml home_xml path_xml log_xml err_log_xml env_entries key value
	run_at_load="$1"
	mkdir -p "$(dirname "$_pw_plist")" "$_pw_state_dir"
	# Snapshot PORT / PI_WEB_* so the daemon honors shell configuration
	# (bind host, password, allowed hosts) that launchd would not see.
	env_entries=""
	while IFS='=' read -r key value; do
		case "$key" in
		PORT | PI_WEB_*) ;;
		*) continue ;;
		esac
		if [ -n "$value" ]; then
			env_entries="${env_entries}$(printf '\t\t<key>%s</key>\n\t\t<string>%s</string>\n' "$key" "$(_pi_web_xml_escape "$value")")"
		fi
	done <<ENV_EOF
$(env)
ENV_EOF
	program="$_pw_bin"
	wrapper="${XDG_CONFIG_HOME:-$HOME/.config}/pi-web/start.sh"
	if [ -x "$wrapper" ]; then
		program="$wrapper"
	fi
	bin_xml="$(_pi_web_xml_escape "$program")"
	home_xml="$(_pi_web_xml_escape "$HOME")"
	path_xml="$(_pi_web_xml_escape "$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.bun/bin:/usr/bin:/bin")"
	log_xml="$(_pi_web_xml_escape "$_pw_log")"
	err_log_xml="$(_pi_web_xml_escape "$_pw_err_log")"
	cat >"$_pw_plist" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$_pw_label</string>
	<key>ProgramArguments</key>
	<array>
		<string>$bin_xml</string>
		<string>--no-open</string>
	</array>
	<key>RunAtLoad</key>
	<$run_at_load/>
	<key>KeepAlive</key>
	<false/>
	<key>WorkingDirectory</key>
	<string>$home_xml</string>
	<key>StandardOutPath</key>
	<string>$log_xml</string>
	<key>StandardErrorPath</key>
	<string>$err_log_xml</string>
	<key>EnvironmentVariables</key>
	<dict>
		<key>HOME</key>
		<string>$home_xml</string>
		<key>PATH</key>
		<string>$path_xml</string>
$env_entries	</dict>
</dict>
</plist>
PLIST_EOF
	chmod 600 "$_pw_plist"
}

_pi_web_autostart_is_on() {
	[ -f "$_pw_plist" ] && [ "$(plutil -extract RunAtLoad raw -o - "$_pw_plist" 2>/dev/null || true)" = "true" ]
}

_pi_web_autostart_word() {
	if _pi_web_autostart_is_on; then
		printf 'on'
	else
		printf 'off'
	fi
}

_pi_web_is_loaded() {
	launchctl print "$_pw_service" >/dev/null 2>&1
}

_pi_web_running_pid() {
	launchctl print "$_pw_service" 2>/dev/null | awk '$1 == "pid" && $2 == "=" { print $3; exit }'
}

_pi_web_daemon_line() {
	local pid
	if _pi_web_is_loaded; then
		pid="$(_pi_web_running_pid)"
		if [ -n "$pid" ]; then
			printf 'Daemon:    running (pid %s)\n' "$pid"
		else
			printf 'Daemon:    loaded, not running\n'
		fi
	else
		printf 'Daemon:    not loaded\n'
	fi
}

_pi_web_server_running() {
	"$_pw_bin" status 2>/dev/null | grep -q 'http://'
}

_pi_web_kickstart() {
	local out
	out="$(launchctl kickstart "$_pw_service" 2>&1)" || {
		printf '%s\n' "$out" >&2
		return 1
	}
}

_pi_web_wait_ready() {
	local waited
	waited=0
	while [ "$waited" -lt 10 ]; do
		if _pi_web_server_running; then
			return 0
		fi
		# launchd spawns the process immediately; no pid after 3s means it died.
		if [ "$waited" -ge 3 ] && _pi_web_is_loaded && [ -z "$(_pi_web_running_pid)" ]; then
			return 1
		fi
		sleep 1
		waited=$((waited + 1))
	done
	return 1
}

_pi_web_report_ready() {
	"$_pw_bin" status
	printf 'Logs: %s\n      %s\n' "$_pw_log" "$_pw_err_log"
}

_pi_web_daemon_start() {
	local run_at_load pid waited
	if [ "$#" -gt 0 ]; then
		printf 'pi-web daemon start: takes no arguments. Set PORT in your shell before starting to change the port.\n' >&2
		return 1
	fi
	if ! _pi_web_is_loaded && _pi_web_server_running; then
		printf 'A pi-web server is already running outside the daemon.\n' >&2
		printf "Run 'pi-web daemon stop' first, then 'pi-web daemon start' again.\n" >&2
		return 1
	fi

	# Preserve the autostart choice; a fresh plist defaults to off.
	if _pi_web_autostart_is_on; then
		run_at_load=true
	else
		run_at_load=false
	fi
	_pi_web_write_plist "$run_at_load"

	if _pi_web_is_loaded; then
		pid="$(_pi_web_running_pid)"
		if [ -n "$pid" ]; then
			printf 'pi-web daemon is already running (pid %s).\n' "$pid"
			_pi_web_report_ready
			return 0
		fi
		_pi_web_kickstart || return 1
	else
		if ! launchctl bootstrap "gui/$_pw_uid" "$_pw_plist"; then
			printf 'Failed to load LaunchAgent %s.\n' "$_pw_plist" >&2
			return 1
		fi
		if [ "$run_at_load" = "true" ]; then
			# RunAtLoad starts the job during bootstrap; give it a moment.
			waited=0
			while [ -z "$(_pi_web_running_pid)" ] && [ "$waited" -lt 3 ]; do
				sleep 1
				waited=$((waited + 1))
			done
		fi
		# With RunAtLoad false, bootstrap only registers the job.
		if [ -z "$(_pi_web_running_pid)" ]; then
			_pi_web_kickstart || return 1
		fi
	fi

	if _pi_web_wait_ready; then
		_pi_web_report_ready
		return 0
	fi
	printf 'pi-web daemon did not report ready within 10s.\n' >&2
	printf 'Check logs: %s and %s\n' "$_pw_log" "$_pw_err_log" >&2
	return 1
}

_pi_web_daemon_stop() {
	local waited stopped_daemon stopped_server
	if [ "$#" -gt 0 ]; then
		printf 'pi-web daemon stop: takes no arguments.\n' >&2
		return 1
	fi
	stopped_daemon=0
	stopped_server=0
	if _pi_web_is_loaded; then
		printf 'Stopping pi-web daemon...\n'
		launchctl bootout "$_pw_service" 2>/dev/null || launchctl bootout "gui/$_pw_uid" "$_pw_plist" >/dev/null 2>&1 || true
		stopped_daemon=1
	fi
	# A server started before the daemon existed (or ``pi-web`` foreground
	# runs) is not known to launchd; stop it through upstream instead.
	if _pi_web_server_running; then
		printf 'Stopping pi-web server running outside the daemon...\n'
		"$_pw_bin" stop >/dev/null 2>&1 || true
		stopped_server=1
	fi

	waited=0
	while _pi_web_server_running && [ "$waited" -lt 5 ]; do
		sleep 1
		waited=$((waited + 1))
	done
	if _pi_web_server_running; then
		printf 'pi-web server is still running. Check: pi-web daemon status\n' >&2
		return 1
	fi
	if [ "$stopped_daemon" -eq 1 ]; then
		printf 'pi-web daemon stopped. Autostart remains %s.\n' "$(_pi_web_autostart_word)"
	elif [ "$stopped_server" -eq 1 ]; then
		printf 'pi-web server stopped.\n'
	else
		printf 'pi-web daemon is not running.\n'
	fi
}

_pi_web_daemon_restart() {
	if [ "$#" -gt 0 ]; then
		printf 'pi-web daemon restart: takes no arguments.\n' >&2
		return 1
	fi
	# Stop + start (not kickstart) so a fresh plist - bin path, PATH, and
	# PORT / PI_WEB_* snapshot - is loaded.
	if _pi_web_is_loaded; then
		_pi_web_daemon_stop || return 1
	fi
	_pi_web_daemon_start
}

_pi_web_daemon_status() {
	_pi_web_daemon_line
	printf 'Autostart: %s\n' "$(_pi_web_autostart_word)"
	printf 'Plist:     %s\n' "$_pw_plist"
	printf 'Server:\n'
	"$_pw_bin" status 2>/dev/null | sed 's/^/  /'
	printf 'Logs: %s\n      %s\n' "$_pw_log" "$_pw_err_log"
}

_pi_web_autostart_on() {
	# Only the plist changes here; login is when launchd re-reads it, so a
	# running or loaded daemon is left alone (like ``systemctl enable``).
	_pi_web_write_plist true
	printf 'Autostart on. pi-web will start at next login.\n'
	if ! _pi_web_is_loaded || [ -z "$(_pi_web_running_pid)" ]; then
		printf "Start it now with 'pi-web daemon start'.\n"
	fi
}

_pi_web_autostart_off() {
	_pi_web_write_plist false
	printf 'Autostart off. pi-web will not start at login.\n'
	if [ -n "$(_pi_web_running_pid)" ]; then
		printf "The daemon is still running now; use 'pi-web daemon stop' to stop it.\n"
	fi
}

_pi_web_autostart_status() {
	printf 'Autostart: %s\n' "$(_pi_web_autostart_word)"
	_pi_web_daemon_line
}

_pi_web_usage() {
	cat <<USAGE_EOF
Usage: pi-web <command> [options]

Daemon (per-user LaunchAgent: dev.kennfatt.pi-web):
  pi-web daemon start            Start the daemon now
  pi-web daemon stop             Stop the daemon now (autostart setting kept)
  pi-web daemon restart          Restart the daemon
  pi-web daemon status           Daemon + autostart + server URL + logs

Autostart (at login):
  pi-web autostart on|off|status

Browser:
  pi-web open [path] [--port <port>]

Upstream (passed through):
  pi-web version
  pi-web update [--check]
  pi-web [server options]        Run in the foreground (not the daemon)
USAGE_EOF
}

pi-web() {
	local bin cmd sub port target have_target base candidates count enc abs url status_out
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

	_pw_bin="$bin"
	_pw_label="dev.kennfatt.pi-web"
	_pw_plist="$HOME/Library/LaunchAgents/$_pw_label.plist"
	_pw_state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/pi-web"
	_pw_uid="$(id -u)"
	_pw_service="gui/$_pw_uid/$_pw_label"
	_pw_log="$_pw_state_dir/pi-web.log"
	_pw_err_log="$_pw_state_dir/pi-web.error.log"

	cmd="${1:-}"
	case "$cmd" in
	daemon)
		shift
		sub="${1:-status}"
		case "$sub" in
		start)
			shift
			_pi_web_daemon_start "$@"
			;;
		stop)
			shift
			_pi_web_daemon_stop "$@"
			;;
		restart)
			shift
			_pi_web_daemon_restart "$@"
			;;
		status)
			[ "$#" -gt 0 ] && shift
			_pi_web_daemon_status
			;;
		-h | --help | help)
			_pi_web_usage
			;;
		*)
			printf "pi-web daemon: unknown command '%s'.\n" "$sub" >&2
			_pi_web_usage >&2
			return 1
			;;
		esac
		;;
	autostart)
		shift
		sub="${1:-status}"
		case "$sub" in
		on)
			shift
			if [ "$#" -gt 0 ]; then
				printf 'pi-web autostart on: takes no arguments.\n' >&2
				return 1
			fi
			_pi_web_autostart_on
			;;
		off)
			shift
			if [ "$#" -gt 0 ]; then
				printf 'pi-web autostart off: takes no arguments.\n' >&2
				return 1
			fi
			_pi_web_autostart_off
			;;
		status)
			[ "$#" -gt 0 ] && shift
			_pi_web_autostart_status
			;;
		-h | --help | help)
			_pi_web_usage
			;;
		*)
			printf "pi-web autostart: unknown command '%s'.\n" "$sub" >&2
			_pi_web_usage >&2
			return 1
			;;
		esac
		;;
	start | stop)
		printf "pi-web %s is no longer available. Use 'pi-web daemon %s' instead.\n" "$cmd" "$cmd" >&2
		return 1
		;;
	status)
		shift
		_pi_web_daemon_status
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
			printf "Run 'pi-web daemon start' first.\n" >&2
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
	-h | --help | help)
		_pi_web_usage
		printf '\nUpstream pi-web commands and options:\n\n'
		"$bin" --help
		;;
	*)
		"$bin" "$@"
		;;
	esac
}
