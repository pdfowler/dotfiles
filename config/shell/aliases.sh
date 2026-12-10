# Cross-shell compatible aliases and functions
# Works in both bash and zsh
# 
# To enable debug output for the custom cd() function, set:
# export DEBUG_CD=1

# Shell Path Overrides
alias ssh='/usr/bin/ssh'

ssh-add-key() {
    "${DOTFILES_ROOT:-$HOME/Development/dotfiles}/config/shell/ssh-add-key" "$@"
}

# Human-convenience aliases. Skipped for agent/CI shells:
#   - --color=auto injects ANSI escapes into output an agent has to parse
#   - the rest are keystroke savers, and each one is dead weight in the
#     snapshot Claude Code replays on every tool call
if ! dotfiles_is_agent_shell; then
    # Basic aliases
    alias ll="ls -la" # long list
    alias la="ls -A"  # list all except . and ..
    alias lc="ls -CF"  # list in columns
    alias grep="grep --color=auto"
    alias fgrep="fgrep --color=auto"
    alias egrep="egrep --color=auto"

    # Editor shortcuts
    alias v="$EDITOR"

    # Directory navigation
    alias ..="cd .."
    alias ...="cd ../.."
    alias ....="cd ../../.."
    alias ~="cd ~"
    alias -- -="cd -"
    alias root="cd \$(git rev-parse --show-toplevel 2>/dev/null || echo .)"
    alias ws="cd \$(git rev-parse --show-toplevel 2>/dev/null || echo .)"
fi

settings() {
  case "$SHELL" in
    */zsh)
      $EDITOR ~/.zshrc
      ;;
    */bash)
      $EDITOR ~/.bashrc
      ;;
    *)
      echo "Unknown shell: $SHELL"
      ;;
  esac
}

# Git helper functions for automated contexts
git_rebase_no_edit() {
    # Use non-interactive rebase to avoid editor hanging
    EDITOR="cat" GIT_EDITOR="cat" git rebase "$@"
}

git_commit_no_edit() {
    # Use non-interactive commit to avoid editor hanging
    EDITOR="cat" GIT_EDITOR="cat" git commit "$@"
}

# Utility functions (cross-shell compatible)
# Reload config for the *current* shell (not $SHELL). Safe when install.sh runs in bash.
update() {
    if [[ -n "${ZSH_VERSION:-}" ]]; then
        echo "Reloading zsh configuration..."
        source ~/.zshenv
        source ~/.zshrc
    elif [[ -n "${BASH_VERSION:-}" ]]; then
        echo "Reloading bash configuration..."
        source ~/.bashrc
    else
        echo "Unknown shell (ZSH_VERSION=$ZSH_VERSION BASH_VERSION=$BASH_VERSION)"
    fi
}

# Aliases for Shiftsmart Repos
custom_cd() {
  # Only show debug output if DEBUG_CD is set
  [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: cd() called with args: $@"
  [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: Current PATH: $PATH"
  [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: Current PWD: $PWD"
  
  if [[ "$1" == @* ]]; then
    [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: Matched @ pattern: $1"
    case "$1" in
      @dev)
        local path="$HOME/Development"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @dev case - path: $path"
        ;;
      @dev/*)
        local sub="${1#@dev/}"
        local path="$HOME/Development/$sub"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @dev/* case - sub: $sub, path: $path"
        ;;
      @dotfiles)
        local path="$SHIFTSMART_ROOT/dotfiles"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @dotfiles case - path: $path"
        ;;
      @shiftsmart)
        local path="$SHIFTSMART_ROOT"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @shiftsmart case - path: $path"
        ;;
      @ssm/*)
        local sub="${1#@ssm/}"
        local path="$SHIFTSMART_ROOT/services/ssm/packages/$sub"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @ssm/* case - sub: $sub, path: $path"
        ;;
      @monorepo/packages/*)
        local sub="${1#@monorepo/packages/}"
        local path="$SHIFTSMART_ROOT/services/monorepo/packages/$sub"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @monorepo/packages/* case - sub: $sub, path: $path"
        ;;
      @monorepo/applications/*)
        local sub="${1#@monorepo/applications/}"
        local path="$SHIFTSMART_ROOT/services/monorepo/applications/$sub"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @monorepo/applications/* case - sub: $sub, path: $path"
        ;;
      @monorepo/*)
        local sub="${1#@monorepo/}"
        local path="$SHIFTSMART_ROOT/services/monorepo/packages/$sub"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @monorepo/* case - sub: $sub, path: $path"
        ;;
      @*)
        local dir="${1#@}"
        local path="$SHIFTSMART_ROOT/services/$dir"
        [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: @* case - dir: $dir, path: $path"
        ;;
    esac
    if [[ -d "$path" ]]; then
      [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: Directory exists, changing to: $path"
      builtin cd "$path"
      # if [[ -n "$chpwd_functions" ]]; then
      #   for chpwd_hook in "${chpwd_functions[@]}"; do
      #     "$chpwd_hook"
      #   done
      # fi
      [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: Changed to: $(pwd)"
    else
      [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: Directory not found: $path"
      return 1
    fi
    return
  fi
  [[ -n "${DEBUG_CD:-}" ]] && echo "DEBUG: No @ pattern match, using builtin cd with: $@"
  builtin cd "$@"
  # if [[ -n "$chpwd_functions" ]]; then
  #   for chpwd_hook in "${chpwd_functions[@]}"; do
  #     "$chpwd_hook"
  #   done
  # fi
}

# ~/.zshrc
# function custom_codex() {
#     local dir="$PWD"
#     local home="$HOME/.codex"
#     while [[ "$dir" != "/" ]]; do
#         if [[ -d "$dir/.codex/skills" ]]; then
#         home="$dir/.codex"
#         break
#         fi
#         dir="${dir:h}"
#     done
#     # Use `command` to bypass the alias/function and invoke the real codex binary.
#     CODEX_HOME="$home" command codex "$@"
# }

# Find and kill process by name
killall_grep() {
    ps aux | grep "$1" | grep -v grep | awk '{print $2}' | xargs kill -9
} 

# Find and kill process by port
killall_port() {
    lsof -i :$1 | awk 'NR>1 {print $2}' | xargs kill -9
}

# Debug helper functions
debug_cd_on() {
    export DEBUG_CD=1
    echo "Debug mode enabled for cd() function. Set DEBUG_CD=0 to disable."
}

debug_cd_off() {
    unset DEBUG_CD
    echo "Debug mode disabled for cd() function."
}

# Test the custom cd function
test_cd() {
    echo "Testing custom cd function..."
    echo "Current directory: $(pwd)"
    echo "Testing @monorepo alias..."
    custom_cd @monorepo
    echo "New directory: $(pwd)"
    echo "Test complete!"
}

# Alias to use the custom cd function.
# Not for agent shells: overriding the cd builtin is a surprise an agent has to
# work around, and the @shorthands only pay off with a human typing them.
# custom_cd itself stays defined, so `custom_cd @monorepo` still works.
if ! dotfiles_is_agent_shell; then
    alias cd='custom_cd'
fi
# alias codex='custom_codex'

# Local Codex via Ollama / OSS provider
alias codex-local='codex --oss --local-provider ollama -m qwen3-coder:30b'
alias codex-local-next='codex --oss --local-provider ollama -m qwen3-coder-next'
alias codex-local-fast='codex --oss --local-provider ollama -m deepseek-coder-v2:16b'
alias codex-strong='codex -m gpt-5.5'
alias codex-local-exec='codex exec --oss --local-provider ollama -m qwen3-coder:30b'
alias codex-fast-exec='codex exec --oss --local-provider ollama -m deepseek-coder-v2:16b'

# Fix NVM PATH issues
fix_nvm_path() {
    echo "Fixing NVM PATH issues..."
    
    # Unload NVM if it's loaded
    if command -v nvm >/dev/null 2>&1; then
        echo "Unloading NVM..."
        nvm unload
    fi
    
    # Ensure core utilities are available first
    export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
    
    # Now remove NVM-related paths from PATH (using the now-available commands)
    echo "Cleaning PATH of NVM entries..."
    export PATH=$(echo "$PATH" | tr ':' '\n' | grep -v "\.nvm" | tr '\n' ':' | sed 's/:$//')
    
    # Unset NVM environment variables
    unset NVM_BIN NVM_INC NVM_DIR NVM_RC_VERSION
    
    echo "NVM PATH issues fixed. You can now use the cd aliases without errors."
    echo "To reload your shell configuration, run: source ~/.zshenv"
}

# Fix NVM hook PATH issues while keeping auto-switching
fix_nvm_hook_path() {
    echo "Fixing NVM hook PATH issues..."
    
    # Ensure core utilities are always available
    export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
    
    # Check if the hook exists
    if [[ -n "${chpwd_functions:-}" ]] && echo "${chpwd_functions[@]}" | grep -q "_zsh_nvm_auto_use"; then
        echo "Found NVM hook, creating PATH-safe wrapper..."
        
        # Create a wrapper function that ensures PATH is correct
        _zsh_nvm_auto_use_wrapper() {
            # Ensure core utilities are available before any NVM operations
            export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
            
            # Now call the original function
            _zsh_nvm_auto_use "$@"
        }
        
        # Replace the original hook with our wrapper
        chpwd_functions=("${chpwd_functions[@]/_zsh_nvm_auto_use/_zsh_nvm_auto_use_wrapper}")
        
        echo "✓ NVM hook PATH issues fixed while keeping auto-switching"
    else
        echo "No NVM hook found to fix"
    fi
    
    # Also fix NVM functions that might be causing issues
    if declare -f _zsh_nvm_nvm >/dev/null 2>&1; then
        echo "Creating PATH-safe NVM function wrapper..."
        
        # Store the original function
        eval "_zsh_nvm_nvm_original() { $(declare -f _zsh_nvm_nvm | sed '1,2d;$d') }"
        
        # Create a wrapper that ensures PATH is correct
        _zsh_nvm_nvm() {
            # Ensure core utilities are available
            export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
            
            # Call the original function
            _zsh_nvm_nvm_original "$@"
        }
        
        echo "✓ NVM function PATH issues fixed"
    fi
}

# Fix NVM nounset issue - handles unset NVM_NO_USE variable
fix_nvm_nounset() {
    echo "Fixing NVM nounset issue..."
    
    # Set NVM_NO_USE to prevent conflicts with zsh-nvm plugin
    export NVM_NO_USE="${NVM_NO_USE:-false}"
    
    echo "✓ NVM nounset issue fixed - NVM_NO_USE is now set"
}

# Fix NVM PATH corruption - immediate fix for "command not found" errors
fix_nvm_path_corruption() {
    echo "Fixing NVM PATH corruption..."
    
    # Restore essential system paths that NVM might have removed
    export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
    
    # Clean up any duplicate or problematic NVM paths
    export PATH=$(echo "$PATH" | tr ':' '\n' | awk '!seen[$0]++' | tr '\n' ':' | sed 's/:$//')
    
    # Ensure NVM paths are properly appended (not replacing system paths)
    if [[ -n "${NVM_BIN:-}" ]] && [[ -d "$NVM_BIN" ]]; then
        export PATH="$PATH:$NVM_BIN"
    fi
    
    echo "✓ NVM PATH corruption fixed"
    echo "Current PATH: $PATH"
}

# Comprehensive NVM fix that addresses both PATH and nounset issues
fix_nvm_comprehensive() {
    echo "Applying comprehensive NVM fixes..."
    fix_nvm_path_corruption
    fix_nvm_hook_path
    fix_nvm_nounset
    echo "✓ All NVM issues fixed"
}

# Fix aggressive Node.js takeovers from brew dependencies (like mongosh)
fix_brew_node_takeover() {
    echo "Fixing aggressive Node.js takeover from brew dependencies..."
    
    # Ensure NVM-managed Node takes precedence over brew Node
    if [[ -n "${NVM_BIN:-}" ]] && [[ -d "$NVM_BIN" ]]; then
        # Remove any brew node paths from PATH
        export PATH=$(echo "$PATH" | tr ':' '\n' | grep -v "/opt/homebrew.*node" | tr '\n' ':' | sed 's/:$//')
        
        # Prepend NVM bin to PATH to ensure it takes precedence
        export PATH="$NVM_BIN:$PATH"
        
        echo "✓ NVM-managed Node.js now takes precedence over brew Node"
        echo "Current node: $(which node)"
        echo "Node version: $(node --version)"
    else
        echo "⚠️  NVM_BIN not found. Make sure NVM is properly loaded."
    fi
}

# Check for brew Node conflicts
check_brew_node_conflict() {
    echo "Checking for brew Node.js conflicts..."
    
    local brew_node_path=$(brew --prefix node 2>/dev/null || echo "")
    local current_node=$(which node)
    
    if [[ -n "$brew_node_path" ]] && [[ "$current_node" == *"$brew_node_path"* ]]; then
        echo "🚨 CONFLICT: Using brew Node.js instead of NVM-managed Node"
        echo "  Brew Node path: $current_node"
        echo "  Run 'fix_brew_node_takeover' to fix this"
        return 1
    else
        echo "✅ No brew Node.js conflict detected"
        echo "  Current Node: $current_node"
        return 0
    fi
}

# Global Python Virtual Environment Management
# These functions help manage a global virtual environment for tools like uv/uvx

# Configure Python/cURL TLS certificate environment variables from certifi.
configure_python_cert_env() {
    local cert_path=""
    cert_path="$(python -c 'import certifi; print(certifi.where())' 2>/dev/null || true)"

    if [[ -n "$cert_path" && -f "$cert_path" ]]; then
        export SSL_CERT_FILE="$cert_path"
        export REQUESTS_CA_BUNDLE="$cert_path"
        export CURL_CA_BUNDLE="$cert_path"
        echo "✓ TLS cert bundle configured from certifi: $cert_path"
    else
        echo "⚠️  Could not resolve certifi certificate bundle path"
    fi
}

# Create global virtual environment if it doesn't exist
create_global_venv() {
    local venv_dir="$HOME/.local/venv"
    
    if [[ ! -d "$venv_dir" ]]; then
        echo "Creating global virtual environment at $venv_dir..."
        python3 -m venv "$venv_dir"
        echo "✓ Global virtual environment created"
        
        # Activate and install common tools
        echo "Installing common Python tools..."
        source "$venv_dir/bin/activate"
        pip install --upgrade pip
        pip install uv certifi
        configure_python_cert_env
        echo "✓ Installed uv/certifi and upgraded pip"
        deactivate
    else
        echo "Global virtual environment already exists at $venv_dir"
    fi
}

# Activate global virtual environment
activate_global_venv() {
    local venv_dir="$HOME/.local/venv"
    
    if [[ ! -d "$venv_dir" ]]; then
        echo "Global virtual environment not found. Creating it first..."
        create_global_venv
    fi
    
    echo "Activating global virtual environment..."
    source "$venv_dir/bin/activate"

    # Ensure certifi is available and export TLS cert env vars.
    if ! python -c "import certifi" 2>/dev/null; then
        pip install certifi >/dev/null 2>&1 || true
    fi
    configure_python_cert_env

    echo "✓ Global virtual environment activated"
    echo "You can now use uv/uvx and other Python tools"
}

# Deactivate global virtual environment
deactivate_global_venv() {
    if [[ -n "$VIRTUAL_ENV" ]]; then
        deactivate
        echo "✓ Global virtual environment deactivated"
    else
        echo "No virtual environment is currently active"
    fi
}

# Google Auth Helpers
alias gauth='gcloud auth login && gcloud auth application-default login'

# Quick alias to activate global venv
alias gvenv='activate_global_venv'

# Quick alias to deactivate global venv  
alias gdeactivate='deactivate_global_venv'

# Python aliases
alias pip='pip3'

# MongoDB tools management (references software.sh functions)
alias mongo-tools-install='install_mongodb_tools'
alias mongo-tools-upgrade='upgrade_mongodb_tools'
alias mongo-tools-check='check_upgrade_mongodb_tools'
alias mongo-tools-clean='brew uninstall mongosh mongodb-database-tools 2>/dev/null || echo "No brew MongoDB tools to remove"'
alias mongo-tools-conflict='check_brew_mongodb_conflict'

# NX alias - uses local nx version when available, falls back to npx (Shiftsmart best practice)
alias nx='npx nx'

# Nx management aliases (references software.sh functions)
alias nx-check-conflict='check_nx_conflict'
alias nx-install-project='install_nx_in_project'
alias nx-setup-project='setup_nx_project'
alias nx-clean-brew='brew uninstall nx 2>/dev/null || echo "No brew nx to remove"'

# Install uv (includes uvx) in global venv (convenience function)
install_uv() {
    local venv_dir="$HOME/.local/venv"
    
    if [[ ! -d "$venv_dir" ]]; then
        echo "Creating global virtual environment first..."
        create_global_venv
    else
    echo "Installing/updating uv (includes uvx) in global virtual environment..."
    source "$venv_dir/bin/activate"
    pip install --upgrade uv
    deactivate
    echo "✓ uv (includes uvx) installed/updated"
    fi
}

# Node.js and NVM Management Aliases (following Shiftsmart best practices)
# These aliases provide convenient access to Node.js management functions

# Quick Node.js version management
alias node-version='node --version'
alias npm-version='npm --version'
alias nvm-version='nvm --version'

# NVM convenience aliases
alias nvm-list='nvm list'
alias nvm-current='nvm current'
alias nvm-use='nvm use'
alias nvm-install-lts='nvm install --lts'
alias nvm-install-node='nvm install node'

# Node.js project management (following Shiftsmart patterns)
alias node-use='nvm use'  # Use .nvmrc version
alias node-install-rc='nvm install'  # Install .nvmrc version

# Quick setup aliases (these call the functions from software.sh)
alias node-setup='setup_nodejs_environment'
alias node-check-conflict='check_homebrew_node_conflict'

# NVM fix aliases
alias fix-nvm='fix_nvm_comprehensive'
alias fix-nvm-path='fix_nvm_hook_path'
alias fix-nvm-nounset='fix_nvm_nounset'
alias fix-nvm-corruption='fix_nvm_path_corruption'
alias fix-brew-node='fix_brew_node_takeover'
alias check-brew-node='check_brew_node_conflict'

# Development workflow aliases (inspired by Shiftsmart's approach)
alias node-dev='nvm use && npm run dev'
alias node-build='nvm use && npm run build'
alias node-test='nvm use && npm test'
alias node-install-deps='nvm use && npm install'

# Package manager aliases (use project-specific versions)
alias pnpm-dev='nvm use && pnpm dev'
alias pnpm-build='nvm use && pnpm build'
alias pnpm-test='nvm use && pnpm test'
alias pnpm-install='nvm use && pnpm install'

alias yarn-dev='nvm use && yarn dev'
alias yarn-build='nvm use && yarn build'
alias yarn-test='nvm use && yarn test'
alias yarn-install='nvm use && yarn install'

# Quick project setup (following Shiftsmart's monorepo patterns)
setup_node_project() {
    echo "Setting up Node.js project with NVM..."
    
    # Check if .nvmrc exists
    if [[ -f ".nvmrc" ]]; then
        echo "Found .nvmrc file, installing and using specified Node.js version..."
        nvm install
        nvm use
    else
        echo "No .nvmrc file found. Using current Node.js version..."
        echo "Current Node.js version: $(node --version)"
    fi
    
    # Install dependencies if package.json exists
    if [[ -f "package.json" ]]; then
        echo "Installing dependencies..."
        if [[ -f "pnpm-lock.yaml" ]]; then
            pnpm install
        elif [[ -f "yarn.lock" ]]; then
            yarn install
        else
            npm install
        fi
    fi
    
    echo "✓ Node.js project setup complete!"
}

alias node-project-setup='setup_node_project'

# Git branch cleanup aliases
alias cleanup-branches='$HOME/.config/shell/cleanup-merged-branches.sh'
alias cleanup-branches-list='$HOME/.config/shell/cleanup-merged-branches.sh --list'
alias cleanup-branches-dry='$HOME/.config/shell/cleanup-merged-branches.sh --dry-run'
alias cleanup-branches-closed='$HOME/.config/shell/cleanup-merged-branches.sh --closed'
alias cleanup-branches-all='$HOME/.config/shell/cleanup-merged-branches.sh --closed --list'

# Block Homebrew from installing gt/charcoal in interactive shells. This keeps the
# gt wrapper local-source only while preserving normal brew usage.
brew() {
    if [[ "$1" == "install" ]]; then
        local package
        for package in "${@:2}"; do
            case "$package" in
                gt|charcoal|graphite|graphite-cli|danerwilliams/tap/charcoal)
                    echo "brew: refusing to install $package; gt is managed from local source only" >&2
                    return 1
                    ;;
            esac
        done
    fi
    command brew "$@"
}

# GT (Graphite/Charcoal CLI) Source Routing
# GT_SOURCE unset, LOCAL, or CHARCOAL = use local charcoal. GT_SOURCE = path = use that local repo.

# Echo the local charcoal repo dir if GT_SOURCE is set to a path (or legacy "LOCAL"); else nothing.
_gt_local_dir() {
    local s="${GT_SOURCE:-}"
    if [[ -z "$s" || "$s" == "CHARCOAL" || "$s" == "LOCAL" ]]; then
        echo "${LOCAL_GT_SOURCE:-$HOME/Development/charcoal}"
    elif [[ "$s" == */* || "$s" == ~* ]]; then
        echo "${s/#\~/$HOME}"
    fi
}

_gt_get_local_binary() {
    local dir
    dir=$(_gt_local_dir)
    [[ -z "$dir" ]] && return
    local bin="$dir/apps/cli/dist/src/index.js"
    [[ -f "$bin" ]] && echo "$bin"
}

_gt_check_local() {
    local dir
    dir=$(_gt_local_dir)
    [[ -n "$dir" && -d "$dir" && -f "$dir/apps/cli/dist/src/index.js" ]]
}

# Run a command with yarn on PATH (sources nvm if needed so yarn from node is available).
_gt_with_yarn() {
    if command -v yarn >/dev/null 2>&1; then
        "$@"
        return
    fi
    if [[ -f "${NVM_DIR:-$HOME/.nvm}/nvm.sh" ]]; then
        source "${NVM_DIR:-$HOME/.nvm}/nvm.sh" 2>/dev/null
    fi
    if command -v yarn >/dev/null 2>&1; then
        "$@"
        return
    fi
    return 1
}

_gt_build_local() {
    local dir
    dir=$(_gt_local_dir)
    [[ -n "$dir" ]] || return 1
    [[ -d "$dir" ]] || { echo "Warning: Local charcoal repo not found at $dir" >&2; return 1; }
    _gt_check_local && return 0
    if [[ -n "${GT_NO_AUTO_BUILD:-}" ]]; then
        echo "gt: charcoal is not built at $dir and auto-build is off in this context." >&2
        echo "gt: build it once in a normal terminal, then re-run: gt rebuild --clean" >&2
        return 1
    fi
    _gt_with_yarn true || { echo "Warning: yarn not found (install yarn or ensure nvm/node is loaded)" >&2; return 1; }
    [[ -f "$dir/yarn.lock" ]] || { echo "Warning: $dir/yarn.lock not found" >&2; return 1; }
    echo "Building local charcoal..." >&2
    ( _gt_with_yarn true && cd "$dir" && yarn install && cd apps/cli && yarn build ) || return 1
    _gt_check_local || { echo "Warning: Build completed but apps/cli/dist/src/index.js not found" >&2; return 1; }
}

# True (0) if any CLI source file is newer than the built entrypoint.
# _gt_check_local only tests that dist exists, so without this a stale build is
# used indefinitely while you edit charcoal source.
_gt_dist_stale() {
    local dir="$1"
    local bin="$dir/apps/cli/dist/src/index.js"
    [[ -f "$bin" ]] || return 1
    local newer
    newer=$(find "$dir/apps/cli/src" "$dir/apps/cli/package.json" "$dir/apps/cli/tsconfig.json" \
        -newer "$bin" -print -quit 2>/dev/null)
    [[ -n "$newer" ]]
}

# Human-readable build timestamp of the CLI entrypoint (BSD stat, GNU fallback).
_gt_build_date() {
    local bin="$1"
    [[ -f "$bin" ]] || return 1
    stat -f '%Sm' -t '%Y-%m-%d %H:%M:%S' "$bin" 2>/dev/null \
        || stat -c '%y' "$bin" 2>/dev/null | cut -d. -f1
}

# Rebuild the CLI when source has changed. If the rebuild fails (e.g. WIP source
# does not compile) we warn and fall through to the existing build so gt stays usable.
_gt_rebuild_if_stale() {
    local dir="$1"
    [[ -n "${GT_SKIP_STALE_CHECK:-}" ]] && return 0
    _gt_dist_stale "$dir" || return 0
    # Agent/CI context: report the stale build but never block the caller on a
    # multi-minute yarn build it did not ask for. `gt log` stays `gt log`.
    if [[ -n "${GT_NO_AUTO_BUILD:-}" ]]; then
        echo "gt: charcoal source is newer than the build at $dir; using the existing build." >&2
        echo "gt: run 'gt rebuild' in a normal terminal to pick up the source changes." >&2
        return 0
    fi
    echo "gt: charcoal source is newer than the build; rebuilding..." >&2
    if ( _gt_with_yarn true && cd "$dir/apps/cli" && yarn build ) >&2; then
        return 0
    fi
    echo "gt: rebuild failed; continuing with the previous build (set GT_SKIP_STALE_CHECK=1 to silence)" >&2
    return 0
}

# Explicit rebuild: `gt build` / `gt rebuild` [--clean]
# --clean also removes dist/ and re-runs `yarn install` (use after switching
# branches, changing dependencies, or when an incremental build looks wrong).
_gt_force_rebuild() {
    local dir clean=0 arg
    dir=$(_gt_local_dir)
    [[ -n "$dir" ]] || { echo "gt: no local charcoal source configured" >&2; return 1; }
    [[ -d "$dir" ]] || { echo "gt: local charcoal repo not found at $dir" >&2; return 1; }

    for arg in "$@"; do
        case "$arg" in
            --clean|--full) clean=1 ;;
            -h|--help)
                echo "usage: gt rebuild [--clean]"
                echo "  (default)  yarn build in apps/cli"
                echo "  --clean    remove dist/, yarn install, then build"
                return 0
                ;;
            *) echo "gt rebuild: unknown option '$arg' (try --clean)" >&2; return 1 ;;
        esac
    done

    _gt_with_yarn true || { echo "gt: yarn not found (install yarn or ensure nvm/node is loaded)" >&2; return 1; }

    echo "Rebuilding charcoal at $dir..." >&2
    if (( clean )); then
        rm -rf "$dir/apps/cli/dist"
        ( _gt_with_yarn true && cd "$dir" && yarn install ) || { echo "gt: yarn install failed" >&2; return 1; }
    fi
    ( _gt_with_yarn true && cd "$dir/apps/cli" && yarn build ) || { echo "gt: build failed" >&2; return 1; }

    _gt_check_local || { echo "gt: build completed but apps/cli/dist/src/index.js not found" >&2; return 1; }
    echo "gt: rebuilt ($(_gt_build_date "$dir/apps/cli/dist/src/index.js"))" >&2
}

# Diagnostic: which gt is used and how to switch (gt which).
_gt_which() {
    local dir path_gt
    dir=$(_gt_local_dir)
    path_gt=$(whence -p gt 2>/dev/null) || path_gt=$(type -P gt 2>/dev/null)

    echo "gt which — configuration and diagnostics"
    echo "========================================"
    echo ""
    echo "GT_SOURCE: ${GT_SOURCE:-(unset)}"
    echo ""

    echo "Mode: local source only"
    echo "  Resolved dir: $dir"
    if [[ -d "$dir" ]]; then
        echo "  Dir exists: yes"
        if _gt_check_local; then
            local bin="$dir/apps/cli/dist/src/index.js"
            local built_at
            built_at=$(_gt_build_date "$bin")
            if _gt_dist_stale "$dir"; then
                echo "  Built: ${built_at:-unknown} — STALE (source is newer; gt will rebuild on next run)"
            else
                echo "  Built: ${built_at:-unknown} (up to date)"
            fi
            local src_rev
            src_rev=$(git -C "$dir" log -1 --format='%h %s' 2>/dev/null)
            [[ -n "$src_rev" ]] && echo "  Source: $(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null) @ $src_rev"
            if [[ -n "$(git -C "$dir" status --porcelain 2>/dev/null)" ]]; then
                echo "  Working tree: dirty (uncommitted local changes)"
            fi
            echo "  Binary: $bin"
        else
            echo "  Built: no (run gt to trigger build, or: cd $dir && yarn install && cd apps/cli && yarn build)"
        fi
    else
        echo "  Dir exists: no"
    fi
    echo ""
    echo "Homebrew gt:"
    echo "  Install blocked by shell brew() wrapper for gt/charcoal packages"
    if [[ -n "$path_gt" && -x "$path_gt" ]]; then
        echo "  PATH gt ignored: $path_gt"
    else
        echo "  PATH gt: (none)"
    fi

    echo ""
    echo "To use different versions:"
    echo "  Use default local repo:           unset GT_SOURCE   (# ${LOCAL_GT_SOURCE:-$HOME/Development/charcoal})"
    echo "  Use another local charcoal repo:  export GT_SOURCE=\$HOME/Dev/charcoal"
    echo "  Override default local repo:      export LOCAL_GT_SOURCE=\$HOME/Dev/charcoal"
    echo ""
    echo "Build:"
    echo "  Rebuild after source changes:     gt rebuild"
    echo "  Clean rebuild (install + build):  gt rebuild --clean"
    echo "  Skip the automatic stale check:   export GT_SKIP_STALE_CHECK=1"
    echo ""
    echo "Set GT_SOURCE in ~/.config/shell/private.sh for persistence (machine-specific)."
}

# gt: use local charcoal source, building it if needed.
gt() {
    if [[ "$1" == "which" ]]; then
        _gt_which
        return
    fi
    if [[ "$1" == "rebuild" || "$1" == "build" ]]; then
        _gt_force_rebuild "${@:2}"
        return
    fi
    if [[ "$1" == "stack" && "$2" == "sync" ]]; then
        local restack_sh="${DOTFILES_ROOT:-$HOME/Development/dotfiles}/squash-merge-restack/restack.sh"
        if [[ -f "$restack_sh" ]]; then
            bash "$restack_sh" "${@:3}"
        else
            echo "gt: restack script not found at $restack_sh (set DOTFILES_ROOT in private.sh if dotfiles are elsewhere)" >&2
            return 1
        fi
        return
    fi

    local dir
    dir=$(_gt_local_dir)
    if [[ -n "$dir" ]]; then
        if _gt_check_local || _gt_build_local; then
            _gt_rebuild_if_stale "$dir"
            local binary_path=$(_gt_get_local_binary)
            if [[ -n "$binary_path" ]]; then
                if [[ "$binary_path" == *.js ]]; then
                    node "$binary_path" "$@"
                else
                    "$binary_path" "$@"
                fi
                return
            fi
        fi
        echo "gt: local charcoal unavailable at $dir (need yarn in PATH, then: cd $dir && yarn install && cd apps/cli && yarn build)" >&2
        return 127
    fi
    echo "gt: no local charcoal source configured; set GT_SOURCE or LOCAL_GT_SOURCE" >&2
    return 127
}

# Network diagnostics
network-diagnostics() {
    local script_path=""
    
    # Try multiple possible locations
    if [[ -f "$HOME/.config/shell/network-diagnostics.sh" ]]; then
        script_path="$HOME/.config/shell/network-diagnostics.sh"
    elif [[ -n "$DOTFILES_DIR" && -f "$DOTFILES_DIR/config/shell/network-diagnostics.sh" ]]; then
        script_path="$DOTFILES_DIR/config/shell/network-diagnostics.sh"
    elif [[ -f "${DOTFILES_ROOT:-$HOME/Development/dotfiles}/config/shell/network-diagnostics.sh" ]]; then
        script_path="${DOTFILES_ROOT:-$HOME/Development/dotfiles}/config/shell/network-diagnostics.sh"
    elif [[ -f "./config/shell/network-diagnostics.sh" ]]; then
        script_path="./config/shell/network-diagnostics.sh"
    else
        echo "Network diagnostics script not found"
        echo "Searched in:"
        echo "  - $HOME/.config/shell/network-diagnostics.sh"
        [[ -n "$DOTFILES_DIR" ]] && echo "  - $DOTFILES_DIR/config/shell/network-diagnostics.sh"
        echo "  - ${DOTFILES_ROOT:-$HOME/Development/dotfiles}/config/shell/network-diagnostics.sh"
        return 1
    fi
    
    "$script_path" "$@"
}
alias network-check='network-diagnostics'
alias check-dean='network-diagnostics dean 192.168.13.105'
