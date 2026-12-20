export MYSPACE_HOME=$HOME/myspace
export CODEX_HOME=$HOME/.codex
export MANLY_ROOT=$MYSPACE_HOME/memories
export MANLY_TREE_DEPTH=1
export FJ_FALLBACK_HOST=https://git.kennfatt.dev
export PI_MUSE_TETHER_LIVE=1

if [[ -x $cot_bin ]]; then
	export EDITOR=$cot_bin
	export VISUAL=$cot_bin
fi
