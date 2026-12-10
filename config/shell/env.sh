# Cross-shell compatible environment variables
# This file is sourced by both interactive and non-interactive shells

# Editor preferences
export EDITOR="vi"
export VISUAL="cursor"

# Automated context detection and configuration
# Detects CI, GitHub Actions, and coding-agent contexts (Cursor Agent, Claude
# Code, and anything else exporting AI_AGENT).
#
# Claude Code builds a "shell snapshot" by sourcing ~/.zshrc once per session and
# replaying it on every tool call, so anything loaded here is paid for repeatedly.
# CLAUDECODE/CLAUDE_CODE_ENTRYPOINT are exported by the Claude Code process and
# inherited by that snapshot shell.
#
# DOTFILES_AGENT_CONTEXT records only that such markers are present. Every
# behavioral switch keys off dotfiles_is_agent_shell() instead, so an actual
# interactive shell that merely inherits the markers -- the Claude desktop app's
# terminal panel, or `zsh -i` inside an agent session -- keeps the full setup.
if [[ -n "${CI:-}" ]] || [[ -n "${GITHUB_ACTIONS:-}" ]] || [[ -n "${CURSOR_AGENT:-}" ]] \
   || [[ -n "${CLAUDECODE:-}" ]] || [[ -n "${CLAUDE_CODE_ENTRYPOINT:-}" ]] || [[ -n "${AI_AGENT:-}" ]]; then
    export DOTFILES_AGENT_CONTEXT=1
fi

# True only for shells an agent/CI is driving non-interactively -- the ones where
# every sourced line costs tool-call latency and every alias is a surprise.
# DOTFILES_FORCE_INTERACTIVE=1 opts out entirely.
dotfiles_is_agent_shell() {
    [[ -n "${DOTFILES_FORCE_INTERACTIVE:-}" ]] && return 1
    [[ -n "${DOTFILES_AGENT_CONTEXT:-}" ]] || return 1
    if [[ -n "${ZSH_VERSION:-}" ]]; then
        [[ -o interactive ]] && return 1
    elif [[ -n "${BASH_VERSION:-}" ]]; then
        [[ $- == *i* ]] && return 1
    fi
    return 0
}

if dotfiles_is_agent_shell; then
    # Disable oh-my-zsh for performance and reliability
    export DISABLE_OH_MY_ZSH=true

    # Use non-interactive editor for automated contexts
    export EDITOR="cat"
    export GIT_EDITOR="cat"
    export GIT_SEQUENCE_EDITOR="sed -i '' 's/^pick/reword/'"

    # Disable interactive features
    export DISABLE_AUTO_UPDATE=true
    export DISABLE_UPDATE_PROMPT=true

    # gt (charcoal fork) must never kick off a yarn build mid-session: a plain
    # `gt log` would otherwise block for minutes when apps/cli/src is newer than
    # dist/. Agents get the existing build, or a clear error, never a build.
    # Staleness is still *reported* on stderr, so a stale dist is never silent;
    # set GT_SKIP_STALE_CHECK=1 to drop even that warning.
    export GT_NO_AUTO_BUILD=1
else
    # Interactive context: use normal configuration
    export GIT_EDITOR="${GIT_EDITOR:-vi}"
fi

# Note: To use this in your .zshrc, add this conditional loading:
# if [[ -z "$DISABLE_OH_MY_ZSH" ]]; then
#     # Load oh-my-zsh only for interactive shells
#     export ZSH="$HOME/.oh-my-zsh"
#     source "$ZSH/oh-my-zsh.sh"
# fi

# Development tools
export HOMEBREW_NO_ENV_HINTS=true
export HOMEBREW_PREFIX="/opt/homebrew"
export HOMEBREW_CELLAR="/opt/homebrew/Cellar"
export HOMEBREW_REPOSITORY="/opt/homebrew"
export PYENV_ROOT="$HOME/.pyenv"

# NVM configuration (works in all shells)
export NVM_COMPLETION=true
export NVM_LAZY_LOAD=true
export NVM_AUTO_USE=true

# Python/pip configuration
export PIP_REQUIRE_VIRTUALENV=true
export PIP_DOWNLOAD_CACHE="$HOME/.pip/cache"

# Git configuration
export GIT_EDITOR="${GIT_EDITOR:-$EDITOR}"

# Oh-my-zsh configuration
# Set oh-my-zsh variables to prevent "parameter not set" errors when nounset is enabled
export ZSH="${ZSH:-$HOME/.oh-my-zsh}"
export ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
export ZSH_CACHE_DIR="${ZSH_CACHE_DIR:-$HOME/.oh-my-zsh/cache}"

# Terminal colors
export CLICOLOR=1
export LSCOLORS=ExFxBxDxCxegedabagacad 

## SHIFTSMART
export SHIFTSMART_ROOT="$HOME/Development/shiftsmart"

## NX
export NX_PARALLEL=10

## Dotfiles root (for gt stack sync script, network-diagnostics, etc.)
# Override in private.sh if your repo is elsewhere, e.g.: export DOTFILES_ROOT="$HOME/Dev/dotfiles"
export DOTFILES_ROOT="${DOTFILES_ROOT:-$HOME/Development/dotfiles}"

## GT (Graphite/Charcoal CLI) Source
# gt always runs from local charcoal source; Homebrew gt is never used (the
# brew() wrapper in aliases.sh refuses to install it).
# Unset, "CHARCOAL", or "LOCAL" = use $LOCAL_GT_SOURCE, defaulting to $HOME/Development/charcoal.
# Set to a path = use that local charcoal repo (e.g. in private.sh: export GT_SOURCE="$HOME/Dev/charcoal").
# Run `gt which` to see the resolved source, build state, and how to switch.

# BASH_ENV: when non-interactive bash runs, it sources this file (bash's equivalent to zshenv)
export BASH_ENV="$HOME/.config/shell/bash_env"

# Source private configuration (contains sensitive data like API keys, tokens)
# This is also sourced in zshenv, but adding here as backup for cross-shell compatibility
[[ -f ~/.config/shell/private.sh ]] && source ~/.config/shell/private.sh
