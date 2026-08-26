---
name: Fix GUI App PATH
overview: The Jan 27 commit that hardcoded Homebrew env vars broke GUI apps because it skips macOS's path_helper, which is how GUI apps get their PATH. The solution is to create a .zprofile that calls path_helper, integrated into the dotfiles repo.
todos:
  - id: remove-launchagent
    content: Remove temporary LaunchAgent workaround
    status: completed
  - id: create-zprofile
    content: Create config/shell/zprofile with path_helper call
    status: completed
  - id: update-install-script
    content: Add .zprofile symlink to setup script
    status: completed
  - id: cleanup-paths-sh
    content: Remove brew shellenv cleanup code from paths.sh
    status: completed
  - id: update-docs
    content: Update or remove GUI_APP_ENV_FIX.md documentation
    status: completed
isProject: false
---

# Fix GUI Application PATH Issue

## Root Cause

When you changed from `eval "$(brew shellenv)"` to hardcoding `HOMEBREW_PREFIX` etc in `[config/shell/env.sh](config/shell/env.sh)`, you inadvertently broke GUI applications. Here's why:

1. **What `brew shellenv` does**: When `HOMEBREW_PREFIX` is NOT set, it outputs:
  ```bash
   eval "$(/usr/bin/env PATH_HELPER_ROOT="/opt/homebrew" /usr/libexec/path_helper -s)"
  ```
2. **What `path_helper` does**: macOS's `/usr/libexec/path_helper` reads `/etc/paths` and `/etc/paths.d/*` to build the system PATH. This is how GUI apps get their PATH on macOS.
3. **The problem**: By setting `HOMEBREW_PREFIX` in `env.sh` (sourced early), `brew shellenv` now returns nothing, so `path_helper` never runs. Terminal shells work because they inherit a good PATH, but GUI apps don't.
4. **Why it worked before**: The old code had complex timeout logic that eventually called `eval "$BREW_ENV"` which included the `path_helper` call.

## Solution: Create .zprofile (The macOS Way)

macOS reads `.zprofile` for login shells (which GUI apps use). The system `/etc/zprofile` already calls `path_helper`, but we need a user-level `.zprofile` to add Homebrew paths properly.

### Changes Required

1. **Remove the LaunchAgent** (temporary workaround)
  - Delete `~/Library/LaunchAgents/setenv.path.plist`
  - Unload it from launchd
2. **Create `config/shell/zprofile**` (new file)
  - Call `path_helper` to set up system PATH
  - Add Homebrew paths properly
  - Source the existing shell configuration
3. **Update `install.sh**` or `setup-home-symlinks.sh`
  - Add symlink: `~/.zprofile` → `dotfiles/config/shell/zprofile`
4. **Update `config/shell/paths.sh**`
  - Remove the background process killer for brew shellenv (line 60)
  - Add a comment explaining why we don't call `brew shellenv`
5. **Document the solution**
  - Update or remove `GUI_APP_ENV_FIX.md` with the proper solution

## Key Insight

The macOS shell loading order for login shells (what GUI apps use):

1. `/etc/zprofile` (calls `path_helper` - sets basic PATH)
2. `~/.zprofile` (user customization - **THIS WAS MISSING**)
3. `/etc/zshenv`
4. `~/.zshenv` (your config - works but too late for GUI apps)

Non-interactive shells (like Cursor's git operations) use login shell context, so they need `.zprofile`.

## Testing

After implementing:

1. Log out and log back in (or restart)
2. Open Cursor and try a git commit from the GUI
3. Open Fork and verify it finds credentials
4. Test: `launchctl getenv PATH` should be empty (we don't need it anymore)

## Why This Is Better Than LaunchAgent

- **Native macOS approach**: Uses the built-in shell loading order
- **Integrated into dotfiles**: Managed by your repo, not a random plist
- **Version-agnostic**: No hardcoded node versions
- **Maintainable**: Changes to shell config automatically apply

