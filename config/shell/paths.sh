# Cross-shell compatible PATH modifications
# This file safely adds directories to PATH

# Ensure core utilities and essential paths are always available FIRST
# This must be done before any other PATH modifications to avoid "command not found" errors
export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

# Verify core utilities are available
if ! command -v tr >/dev/null 2>&1 || ! command -v tail >/dev/null 2>&1 || ! command -v head >/dev/null 2>&1 || ! command -v sed >/dev/null 2>&1; then
    echo "Warning: Core utilities not found in PATH. Current PATH: $PATH"
    # Try to add system paths if they're missing
    export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
fi

# Cross-shell interactive check
is_interactive_shell() {
    if [[ -n "${ZSH_VERSION:-}" ]]; then
        [[ -o interactive ]]
    elif [[ -n "${BASH_VERSION:-}" ]]; then
        [[ $- == *i* ]]
    else
        false
    fi
}

# Safe NVM loading function
safe_load_nvm() {
    # Ensure core utilities are available
    if command -v tr >/dev/null 2>&1 && command -v tail >/dev/null 2>&1 && command -v head >/dev/null 2>&1 && command -v sed >/dev/null 2>&1; then
        if [[ -d "$HOME/.nvm" ]] && ! command -v nvm >/dev/null 2>&1; then
            export NVM_DIR="$HOME/.nvm"
            [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
            [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
            return 0
        fi
    else
        echo "Warning: Core utilities not available, NVM not loaded"
        return 1
    fi
    return 0
}

# Fix NVM hook PATH issues by ensuring core utilities are available
fix_nvm_hook_path() {
    # Check if we're in a context where core utilities might not be available
    if ! command -v tr >/dev/null 2>&1 || ! command -v tail >/dev/null 2>&1 || ! command -v head >/dev/null 2>&1 || ! command -v sed >/dev/null 2>&1; then
        # Ensure core utilities are available
        export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
    fi
}

# Function to clean up NVM from PATH
clean_nvm_path() {
    # Remove NVM-related paths from PATH
    export PATH=$(echo "$PATH" | tr ':' '\n' | grep -v "\.nvm" | tr '\n' ':' | sed 's/:$//')
    # Also remove NVM environment variables
    unset NVM_BIN NVM_INC NVM_DIR
}

# Homebrew setup (macOS)
# Use static paths for performance and reliability in all shell contexts
# Note: We don't call `brew shellenv` here because:
# 1. It's slow (can hang if GitHub is down)
# 2. When HOMEBREW_* vars are already set (in env.sh), it returns nothing
# 3. GUI apps get their PATH from .zprofile which calls path_helper
# 4. Terminal shells inherit a good PATH from the system
if [[ -d '/opt/homebrew' ]]; then
    [[ -n "$DEBUG_SHELL_INIT" ]] && echo "[paths.sh] Setting up Homebrew (static)"
    
    # Static Homebrew environment variables (already exported in env.sh, but ensuring paths here)
    export PATH="/opt/homebrew/bin:/opt/homebrew/sbin${PATH+:$PATH}"
    export MANPATH="/opt/homebrew/share/man${MANPATH+:$MANPATH}:"
    export INFOPATH="/opt/homebrew/share/info${INFOPATH+:$INFOPATH}:"
fi

# Local user binaries
if [[ -d "$HOME/.local/bin" ]]; then
    export PATH="$HOME/.local/bin:$PATH"
fi

# pnpm global binary path
# Keep this in shared shell config so dotfiles install stays reproducible.
if [[ -z "${PNPM_HOME:-}" ]]; then
    if [[ "$OSTYPE" == "darwin"* ]]; then
        export PNPM_HOME="$HOME/Library/pnpm"
    else
        export PNPM_HOME="$HOME/.local/share/pnpm"
    fi
fi

if [[ -n "${PNPM_HOME:-}" ]]; then
    [[ -d "$PNPM_HOME" ]] || mkdir -p "$PNPM_HOME"
    case ":$PATH:" in
        *":$PNPM_HOME:"*) ;;
        *) export PATH="$PNPM_HOME:$PATH" ;;
    esac
    # pnpm 11 installs global binaries under $PNPM_HOME/bin.
    case ":$PATH:" in
        *":$PNPM_HOME/bin:"*) ;;
        *) export PATH="$PNPM_HOME/bin:$PATH" ;;
    esac
fi

# Node.js and NVM setup (following Shiftsmart best practices)
# Only load NVM if core utilities are available and NVM is properly installed
if is_interactive_shell && [[ -d "$HOME/.nvm" ]] && [[ -f "$HOME/.nvm/nvm.sh" ]]; then
    # Clean up any existing NVM paths first
    clean_nvm_path

    # Ensure core utilities are available before loading NVM
    export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"

    # Load NVM safely (following Shiftsmart's approach)
    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
    [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

    # Auto-switch: nvm use on startup (re-evaluates .nvmrc in cwd/parents, or default if none)
    command -v nvm >/dev/null 2>&1 && nvm use >/dev/null 2>&1 || true

    # Auto-fix NVM PATH corruption issues on startup
    # This prevents "command not found: tr/tail/head/sed" errors
    auto_fix_nvm_path() {
        # Check if core utilities are missing
        local missing_utils=()
        for util in tr tail head sed; do
            if ! command -v "$util" >/dev/null 2>&1; then
                missing_utils+=("$util")
            fi
        done

        if [[ ${#missing_utils[@]} -gt 0 ]]; then
            # Restore essential system paths that NVM might have removed
            export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"

            # Clean up any duplicate or problematic NVM paths
            export PATH=$(echo "$PATH" | tr ':' '\n' | awk '!seen[$0]++' | tr '\n' ':' | sed 's/:$//')

            # Ensure NVM paths are properly appended (not replacing system paths)
            if [[ -n "${NVM_BIN:-}" ]] && [[ -d "$NVM_BIN" ]]; then
                export PATH="$PATH:$NVM_BIN"
            fi
        fi
    }

    # Run the auto-fix
    auto_fix_nvm_path

    # NVM auto-use on every directory change: uses .nvmrc in cwd/parents, or default when leaving projects
    # PATH-safe to prevent tr/tail/head/sed errors; runs sync (env change must apply to current shell)
    if [[ -n "${ZSH_VERSION:-}" ]] && command -v nvm >/dev/null 2>&1; then
        _dotfiles_nvm_auto_use() {
            export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
            nvm use >/dev/null 2>&1 || true
        }
        autoload -U add-zsh-hook 2>/dev/null && add-zsh-hook chpwd _dotfiles_nvm_auto_use
    fi
fi

# Python/pyenv setup
# Ensure pyenv binary is on PATH (Homebrew may already provide it).
if [[ -d "$PYENV_ROOT/bin" ]] && [[ -f "$PYENV_ROOT/bin/pyenv" ]]; then
    export PATH="$PYENV_ROOT/bin:$PATH"
fi

# Interactive: pyenv init adds the `pyenv` shell function so `pyenv shell` works.
# Cursor/VS Code Python often runs `pyenv shell <ver>` when opening a terminal if the
# workspace has a pyenv interpreter / .python-version — without init, that errors.
#
# Opt out of all pyenv shell integration: PYENV_AUTO_INIT=0 in ~/.config/shell/private.sh
# (then disable Python terminal activation in the editor, or use another interpreter).
#
# pyenv-virtualenv plugin (auto-activate on cd) is separate; opt in with:
#   PYENV_AUTO_VIRTUALENV=1
if is_interactive_shell && command -v pyenv >/dev/null 2>&1; then
    if [[ "${PYENV_AUTO_INIT:-1}" != "0" ]]; then
        eval "$(pyenv init - 2>/dev/null)" || true
    fi
    if [[ "${PYENV_AUTO_VIRTUALENV:-0}" == "1" ]]; then
        eval "$(pyenv virtualenv-init - 2>/dev/null)" || true
    fi
fi

# Google Cloud SDK
if [[ -d '/Users/pdfowler/Downloads/google-cloud-sdk/bin' ]]; then
    export PATH="/Users/pdfowler/Downloads/google-cloud-sdk/bin:$PATH"
fi

# Google Cloud completion (interactive shells only)
if is_interactive_shell && [[ -f '/Users/pdfowler/Downloads/google-cloud-sdk/completion.zsh.inc' ]]; then
    source '/Users/pdfowler/Downloads/google-cloud-sdk/completion.zsh.inc'
fi

# Load bash-completion (works for both bash and zsh)
if is_interactive_shell; then
    # bash-completion is automatically loaded by oh-my-zsh in zsh
    # For bash, we can load it manually if needed
    if [[ -n "$BASH_VERSION" ]] && [[ -f "$(brew --prefix)/etc/bash_completion" ]]; then
        source "$(brew --prefix)/etc/bash_completion"
    fi
fi

# Development tools (add your custom paths here)
# export PATH="$HOME/bin:$PATH" 
