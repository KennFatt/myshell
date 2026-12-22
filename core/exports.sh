export MYSPACE_HOME=$HOME/myspace
export CODEX_HOME=$HOME/.codex
export MANLY_ROOT=$MYSPACE_HOME/memories
export MANLY_TREE_DEPTH=1
export FJ_FALLBACK_HOST=https://git.kennfatt.dev

if [[ -x $cot_bin ]]; then
	export EDITOR=$cot_bin
	export VISUAL=$cot_bin
fi

# pi-cache-optimizer: deterministic tool ordering for better KV/prompt cache hits
export PI_CACHE_OPTIMIZER_TOOL_ORDER=1
