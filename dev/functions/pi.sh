#!/bin/sh

_pi() {
	case " ${NODE_OPTIONS:-} " in
		*" --dns-result-order="*)
			command pi --offline "$@"
			;;
		*)
			NODE_OPTIONS="${NODE_OPTIONS:+$NODE_OPTIONS }--dns-result-order=ipv6first" command pi --offline "$@"
			;;
	esac
}

alias pi='_pi'
