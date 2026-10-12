#!/bin/bash
# GT Stack Sync - Post-Squash-Merge Cleanup Script
# Automates cleanup of stacked branches after multiple squash merges
#
# How it works:
#   1. Scans ALL merge commits on main since your stack diverged
#   2. For each merge, checks if you have that branch locally AND in your current stack
#   3. Only processes branches that match both criteria
#   4. Squashes and rebases matching branches onto their merge commits
#   5. Cleans up branches that are now identical to main
#   6. Restacks remaining branches
#
# Why it scans so many commits:
#   The script needs to check every merge on main to see if any correspond to your
#   local stack branches. Most will be skipped (no local branch or not in stack).
#   This is normal and expected - don't worry about the "skipped" count.
#
# Fail-fast behavior:
#   If ANY branch processing fails (e.g., merge conflicts), the script will STOP
#   immediately to prevent cascading issues. Resolve conflicts and rerun.

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if gt command is available
check_gt_command() {
    if ! command -v gt &> /dev/null; then
        log_error "gt command not found. Please install Charcoal CLI first."
        log_info "Visit: https://docs.graphite.dev/guides/graphite-cli"
        exit 1
    fi
    log_success "gt command found"
}

# Check if gh command is available
check_gh_command() {
    if ! command -v gh &> /dev/null; then
        log_error "gh command not found. Please install GitHub CLI first."
        log_info "Visit: https://cli.github.com/"
        exit 1
    fi
    log_success "gh command found"
}

# Check if we're in a git repository
check_git_repo() {
    if ! git rev-parse --git-dir > /dev/null 2>&1; then
        log_error "Not in a git repository"
        exit 1
    fi
    log_success "Git repository detected"
}

# Check if we're on a tracked branch
check_tracked_branch() {
    # Check if we're in the middle of a rebase
    if git rev-parse --git-dir > /dev/null 2>&1 && [ -d "$(git rev-parse --git-dir)/rebase-merge" ]; then
        log_error "Currently in the middle of a rebase. Please resolve conflicts and run 'gt continue' or abort with 'gt rebase --abort'"
        exit 1
    fi
    
    if ! gt branch info > /dev/null 2>&1; then
        log_error "Current branch is not tracked by Charcoal. Please run 'gt branch track' first."
        exit 1
    fi
    log_success "Current branch is tracked by Charcoal"
}

# Get current branch name
get_current_branch() {
    gt branch info --format="%n" 2>/dev/null || git branch --show-current
}

# Navigate to bottom of stack
navigate_to_bottom() {
    log_info "Navigating to bottom of stack..." >&2
    gt branch bottom >&2
    local bottom_branch=$(get_current_branch)
    log_success "At bottom of stack: $bottom_branch" >&2
    echo "$bottom_branch"
}

# Find merge base with main
find_merge_base() {
    local merge_base=$(git merge-base HEAD main 2>/dev/null || git merge-base HEAD origin/main)
    log_info "Merge base with main: $merge_base" >&2  # Redirect to stderr so it doesn't pollute return value
    echo "$merge_base"
}

# Get merge commits on main since merge base
# Note: We look for ALL commits (not just --merges) because squash-merge creates regular commits
get_merge_commits() {
    local merge_base="$1"
    local merge_commits
    
    # Try to get commits from origin/main (squash merges are regular commits, not merge commits)
    if git rev-parse --verify origin/main > /dev/null 2>&1; then
        merge_commits=$(git log --oneline --reverse "$merge_base"..origin/main 2>/dev/null || echo "")
    else
        # Fallback to local main
        merge_commits=$(git log --oneline --reverse "$merge_base"..main 2>/dev/null || echo "")
    fi
    
    if [ -z "$merge_commits" ]; then
        log_info "No commits found on main since merge base (stack is up to date)" >&2
        return 1
    fi
    
    log_info "Found commits on main since merge base:" >&2
    echo "$merge_commits" | while read -r commit; do
        log_info "  $commit" >&2
    done
    
    echo "$merge_commits"
}

# Extract PR number from commit message
extract_pr_number() {
    local commit_sha="$1"
    local commit_message=$(git log --format=%B -n 1 "$commit_sha")
    
    # Look for PR number in various formats
    local pr_number=$(echo "$commit_message" | grep -oE "(#[0-9]+|PR #[0-9]+|Merge pull request #[0-9]+)" | grep -oE "[0-9]+" | head -1)
    
    if [ -n "$pr_number" ]; then
        echo "$pr_number"
    else
        return 1
    fi
}

# Get PR head branch from GitHub
get_pr_head_branch() {
    local pr_number="$1"
    local pr_head
    
    if pr_head=$(gh pr view "$pr_number" --json headRefName --jq '.headRefName' 2>/dev/null); then
        echo "$pr_head"
    else
        return 1
    fi
}

# Find local branch tracking the remote branch
find_local_branch() {
    local remote_branch="$1"
    local local_branch
    
    # Try exact match first - use awk for robust parsing
    # git branch -vv format: "* branch-name  commit-sha [origin/branch-name] msg"
    local_branch=$(git branch -vv | grep "\[origin/$remote_branch\]" | awk '{if ($1 == "*") print $2; else print $1}' | head -1)
    
    # If no exact match, try partial match
    if [ -z "$local_branch" ]; then
        local_branch=$(git branch -vv | grep "origin/$remote_branch" | awk '{if ($1 == "*") print $2; else print $1}' | head -1)
    fi
    
    if [ -n "$local_branch" ]; then
        echo "$local_branch"
    else
        return 1
    fi
}

# Get list of branch names in current stack (one per line, excluding main)
#
# Prefers `gt log --plain`, which emits one bare branch name per line with no
# glyphs, color, or status suffixes -- nothing to parse, and no locale
# assumptions. Falls back to scraping the decorated tree for a gt that predates
# that flag.
get_stack_branches() {
    local plain_output
    if plain_output=$(gt log --stack --plain --quiet 2>/dev/null); then
        printf '%s\n' "$plain_output" | grep -v "^main$" || true
        return
    fi

    # Fallback: scrape the decorated output.
    #
    # Use ERE alternation (◯|◉), NOT a bracket expression [◯◉]. Both glyphs are
    # 3-byte UTF-8 (U+25EF = E2 97 AF, U+25C9 = E2 97 89). Outside a UTF-8
    # locale sed matches bracket expressions byte-wise, so [◯◉] degenerates to
    # the byte set {E2,97,AF,89} and strips exactly one byte, orphaning the
    # other two. That corrupts every branch name, and the orphaned bytes also
    # defeat the ^ anchor in the trailing `grep -v "^main$"`, so main survives a
    # filter meant to remove it. Alternation matches each glyph whole.
    gt log --stack --quiet 2>/dev/null \
        | grep -E "[[:space:]]*(◯|◉)" \
        | sed -E 's/^[[:space:]]*(◯|◉)[[:space:]]*//' \
        | sed -E 's/^[[:space:]]*│[[:space:]]*(◯|◉)[[:space:]]*//' \
        | sed 's/[[:space:]]*│.*$//' \
        | sed 's/[[:space:]]*(current).*$//' \
        | sed 's/[[:space:]]*(needs restack).*$//' \
        | sed 's/[[:space:]]*$//' \
        | grep -v "^main$" || echo ""
}

# Fail loudly when the stack list could not have come from a real stack.
#
# A corrupted parse and a genuinely clean stack used to be indistinguishable:
# every branch name was mojibake, every branch was "not found locally", and the
# step reported success while leaving a squash-merged branch alive. These
# invariants make that state impossible to mistake for "nothing to do".
assert_stack_parse_integrity() {
    local stack_branches="$1"
    local current
    current=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "HEAD")

    # A detached HEAD or main itself is legitimately absent from the list,
    # because get_stack_branches filters main out.
    if [[ "$current" == "HEAD" || "$current" == "main" ]]; then
        return 0
    fi

    # The current branch is always a member of its own stack.
    if ! grep -qxF "$current" <<< "$stack_branches"; then
        log_error "Parsed stack does not contain the current branch ($current)."
        log_error "This indicates gt log output could not be parsed, not an empty stack."
        return 1
    fi

    # main can never legitimately survive the filter; if it did, the filter failed.
    if grep -qxF "main" <<< "$stack_branches"; then
        log_error "Parsed stack still contains 'main' after it was filtered out."
        log_error "This indicates gt log output could not be parsed."
        return 1
    fi

    # If not one name resolves to a real ref, that is a parse failure rather
    # than an observation about repository state.
    local resolved=0 branch_name
    while IFS= read -r branch_name; do
        [[ -z "$branch_name" ]] && continue
        if git show-ref --verify --quiet "refs/heads/$branch_name"; then
            resolved=1
            break
        fi
    done <<< "$stack_branches"

    if [[ $resolved -eq 0 ]]; then
        log_error "No parsed branch name resolves to a local ref."
        log_error "This indicates gt log output could not be parsed."
        return 1
    fi

    return 0
}

# Get one other branch in the same stack we can switch to (excluding current and main).
# Used when gt branch up/down is ambiguous (multiple children) or main is in another worktree.
get_another_stack_branch() {
    local exclude_branch="$1"
    local stack_branches
    stack_branches=$(get_stack_branches)
    while IFS= read -r b; do
        [[ -z "$b" ]] && continue
        b=$(echo "$b" | sed 's/ *(current).*$//' | sed 's/ *(needs restack).*$//' | sed 's/ *$//')
        [[ "$b" == "$exclude_branch" ]] && continue
        if git show-ref --verify --quiet "refs/heads/$b"; then
            echo "$b"
            return
        fi
    done <<< "$stack_branches"
}

# Check if branch is part of current stack
is_branch_in_stack() {
    local branch_name="$1"
    
    # Get current stack info (use --stack to scope to current stack only)
    local stack_info=$(gt log --stack --quiet 2>/dev/null || echo "")
    
    if echo "$stack_info" | grep -q "$branch_name"; then
        return 0
    else
        return 1
    fi
}

# Check if branch diverged from main before a given commit
# Returns 0 if branch existed before the commit (merge-base is before or equal to commit)
# Returns 1 if branch was created after the commit (merge-base is after commit)
branch_existed_before_commit() {
    local branch_name="$1"
    local commit_sha="$2"
    
    # Get the merge-base between branch and main (where branch diverged from main)
    local main_sha=$(git rev-parse origin/main 2>/dev/null || git rev-parse main)
    local branch_sha=$(git rev-parse "$branch_name" 2>/dev/null)
    
    if [ -z "$branch_sha" ]; then
        # Branch doesn't exist, can't determine
        return 1
    fi
    
    local merge_base=$(git merge-base "$branch_sha" "$main_sha" 2>/dev/null)
    
    if [ -z "$merge_base" ]; then
        # Can't determine merge-base, err on side of caution (don't process)
        return 1
    fi
    
    # If merge_base equals commit_sha, branch existed at merge time
    if [[ "$merge_base" == "$commit_sha" ]]; then
        return 0
    fi
    
    # Check if commit_sha is an ancestor of merge_base
    # If yes, merge_base came AFTER commit_sha, meaning branch was created after merge
    if git merge-base --is-ancestor "$commit_sha" "$merge_base" 2>/dev/null; then
        # Branch was created after the merge commit
        return 1
    fi
    
    # Otherwise, merge_base came before commit_sha, meaning branch existed before merge
    return 0
}

# Check if branch has the same SHA as main
# Always compare against origin/main since that's where merged PRs are
branch_equals_main() {
    local branch_name="$1"
    local main_sha=$(git rev-parse origin/main 2>/dev/null || git rev-parse main)
    local branch_sha=$(git rev-parse "$branch_name" 2>/dev/null)
    
    if [[ "$branch_sha" == "$main_sha" ]]; then
        log_info "Branch $branch_name has same SHA as origin/main: $branch_sha"
        return 0
    else
        return 1
    fi
}

# Check if branch has no commits (empty branch)
# Always compare against origin/main since that's where merged PRs are
branch_is_empty() {
    local branch_name="$1"
    local main_sha=$(git rev-parse origin/main 2>/dev/null || git rev-parse main)
    local branch_sha=$(git rev-parse "$branch_name" 2>/dev/null)
    local merge_base=$(git merge-base "$branch_sha" "$main_sha")
    
    # If the branch SHA equals the merge base, it has no unique commits
    if [[ "$branch_sha" == "$merge_base" ]]; then
        log_info "Branch $branch_name has no unique commits compared to origin/main"
        return 0
    else
        return 1
    fi
}

# Remove branch from stack using gt branch delete (properly handles children)
remove_branch_from_stack() {
    local branch_name="$1"
    local current_branch=$(get_current_branch)
    
    log_info "Removing merged branch: $branch_name"
    
    # If we're currently on the branch being removed, navigate away first
    if [[ "$current_branch" == "$branch_name" ]]; then
        log_info "Currently on $branch_name, navigating away before deletion..."
        
        local navigated=false
        local nav_output=""
        
        # First try: move to child branch (up the stack, away from main).
        # Use </dev/null so "Multiple branches found at the same level" prompt doesn't block.
        nav_output=$(gt branch up 2>&1 </dev/null) || true
        local new_branch=$(get_current_branch)
        if [[ "$new_branch" != "$branch_name" && "$new_branch" != "main" ]]; then
            log_success "Moved to child branch: $new_branch"
            navigated=true
        else
            log_info "No single child branch (gt branch up: ${nav_output:-no output})"
        fi
        
        # Second try: move to parent branch (down the stack, toward main)
        if [[ "$navigated" == "false" ]]; then
            nav_output=$(gt branch down 2>&1 </dev/null) || true
            new_branch=$(get_current_branch)
            if [[ "$new_branch" != "$branch_name" && "$new_branch" != "main" ]]; then
                log_success "Moved to parent branch: $new_branch"
                navigated=true
            else
                log_info "No single parent branch (gt branch down: ${nav_output:-no output})"
            fi
        fi
        
        # Third: when up/down are ambiguous (e.g. two child stacks with same parent), switch to any other stack branch
        if [[ "$navigated" == "false" ]]; then
            local other_branch
            other_branch=$(get_another_stack_branch "$branch_name")
            if [[ -n "$other_branch" ]]; then
                if git checkout "$other_branch" 2>/dev/null || git switch "$other_branch" 2>/dev/null; then
                    log_success "Moved to other stack branch: $other_branch (multiple branches at same level)"
                    navigated=true
                fi
            fi
        fi
        
        # Last resort: checkout main (may fail if main is in another worktree)
        if [[ "$navigated" == "false" ]]; then
            log_warning "No child or parent branch available, switching to main"
            if ! (git checkout main 2>/dev/null || git switch main 2>/dev/null); then
                other_branch=$(get_another_stack_branch "$branch_name")
                if [[ -n "$other_branch" ]]; then
                    if git checkout "$other_branch" 2>/dev/null || git switch "$other_branch" 2>/dev/null; then
                        log_success "Main is in another worktree; moved to stack branch: $other_branch"
                        navigated=true
                    fi
                fi
            else
                navigated=true
            fi
        fi
        
        if [[ "$navigated" == "false" ]]; then
            log_error "Could not navigate off branch $branch_name (cannot delete current branch). Try checking out another branch manually and re-run."
            return 1
        fi
    fi
    
    current_branch=$(get_current_branch)
    if [[ "$current_branch" == "$branch_name" ]]; then
        log_error "Still on $branch_name; refusing to delete current branch"
        return 1
    fi
    
    # Use gt branch delete which properly handles children (reattaches them to parent)
    # Use --force to skip the "is merged" check since we already verified it's merged
    # Use --no-verify to skip hooks in automated context
    log_info "Deleting branch $branch_name (children will be reattached to parent)..."
    if gt branch delete "$branch_name" --force --no-verify; then
        log_success "Successfully deleted branch $branch_name"
    else
        log_error "Failed to delete branch $branch_name"
        return 1
    fi
    
    return 0
}

# Clean up branches that are identical to main or empty
cleanup_identical_branches() {
    log_info "Checking for branches identical to main or empty..."
    
    # Get all branches in current stack (use --stack to scope to current stack only)
    local stack_branches
    stack_branches=$(get_stack_branches)

    if [ -z "$stack_branches" ]; then
        # An empty list is only believable when the current branch is one that
        # get_stack_branches legitimately omits. Otherwise the parse failed.
        local current_branch
        current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "HEAD")
        if [[ "$current_branch" == "HEAD" || "$current_branch" == "main" ]]; then
            log_info "No branches found in stack to check"
            return 0
        fi
        log_error "Stack list is empty while on branch $current_branch."
        log_error "This indicates gt log output could not be parsed, not an empty stack."
        return 1
    fi

    if ! assert_stack_parse_integrity "$stack_branches"; then
        return 1
    fi

    log_info "Found branches to check: $stack_branches"
    
    local removed_count=0
    while IFS= read -r branch_name; do
        if [ -z "$branch_name" ]; then
            continue
        fi
        
        # Clean up the branch name (remove any remaining artifacts)
        branch_name=$(echo "$branch_name" | sed 's/ *(current).*$//' | sed 's/ *(needs restack).*$//' | sed 's/ *$//')
        
        log_info "Checking branch: '$branch_name'"
        
        # Check if branch exists locally
        if ! git show-ref --verify --quiet "refs/heads/$branch_name"; then
            log_warning "Branch $branch_name not found locally, skipping"
            continue
        fi
        
        # Check if branch is identical to main or empty
        if branch_equals_main "$branch_name" || branch_is_empty "$branch_name"; then
            log_info "Branch $branch_name is identical to main or empty, removing..."
            if remove_branch_from_stack "$branch_name"; then
                ((removed_count++))
            fi
        else
            log_info "Branch $branch_name is not identical to main and not empty, keeping"
        fi
        
    done <<< "$stack_branches"
    
    if [ $removed_count -gt 0 ]; then
        log_success "Removed $removed_count identical/empty branches"
        return 0
    else
        log_info "No identical or empty branches found"
        return 0
    fi
}

# Process a single merge commit
process_merge_commit() {
    local commit_sha="$1"
    local commit_line="$2"
    
    # Note: No logging here - progress is shown by caller with inline updates
    
    # Extract PR number
    local pr_number
    if ! pr_number=$(extract_pr_number "$commit_sha"); then
        # Silently skip - will be counted in summary
        return 0
    fi
    
    # Get PR head branch
    local pr_head
    if ! pr_head=$(get_pr_head_branch "$pr_number"); then
        # Silently skip - will be counted in summary
        return 0
    fi
    
    # Find local branch
    local local_branch
    if ! local_branch=$(find_local_branch "$pr_head"); then
        # Silently skip - will be counted in summary
        return 0
    fi
    
    # Check if branch is in current stack
    if ! is_branch_in_stack "$local_branch"; then
        # Silently skip - not in our stack
        return 0
    fi
    
    # SAFETY CHECK: Verify branch existed before the merge commit
    # If branch diverged from main AFTER the merge commit, it's a new branch
    # (not the original merged one) and we should skip processing it
    if ! branch_existed_before_commit "$local_branch" "$commit_sha"; then
        log_warning "Branch $local_branch appears to have been created after merge commit $commit_sha"
        log_warning "Skipping processing to avoid deleting a new branch that happens to share the same name"
        return 0
    fi
    
    # If we get here, this branch is in our stack and needs processing
    # Note: Caller will clear the progress line before we print
    log_success "Found branch in current stack: $local_branch (PR #$pr_number)"
    
    # Switch to the branch
    log_info "Switching to branch: $local_branch"
    gt branch checkout "$local_branch"
    
    # IMPORTANT: Squash FIRST, then rebase
    # Squashing consolidates all commits into one, making the rebase cleaner
    log_info "Squashing branch: $local_branch"
    if gt branch squash --no-verify --no-edit; then
        log_success "Successfully squashed $local_branch"
    else
        log_error "Failed to squash $local_branch"
        return 1
    fi
    
    # Now rebase the squashed commit onto the squash-merge commit on main
    # Since both represent the same changes, this should be a clean rebase
    log_info "Rebasing squashed $local_branch onto $commit_sha"
    if git rebase "$commit_sha"; then
        log_success "Successfully rebased $local_branch onto $commit_sha"
    else
        log_error "Failed to rebase $local_branch onto $commit_sha"
        log_info "You may need to resolve conflicts manually and run 'git rebase --continue'"
        return 1
    fi
    
    return 0
}

# Navigate back to original branch or bottom of stack
navigate_back_to_original_or_bottom() {
    local original_branch="$1"
    
    log_info "Navigating back to appropriate branch..."
    
    # Check if the original branch still exists and is tracked
    if git show-ref --verify --quiet "refs/heads/$original_branch" 2>/dev/null; then
        # Check if it's still tracked by Charcoal
        if gt branch checkout "$original_branch" 2>/dev/null; then
            log_success "Returned to original branch: $original_branch"
            return 0
        else
            log_warning "Original branch $original_branch exists but is not tracked by Charcoal"
        fi
    else
        log_info "Original branch $original_branch no longer exists"
    fi
    
    # If we can't go back to original branch, go to bottom of stack
    log_info "Navigating to bottom of stack..."
    if gt branch bottom; then
        local bottom_branch=$(get_current_branch)
        log_success "Navigated to bottom of stack: $bottom_branch"
    else
        log_warning "Could not navigate to bottom of stack, staying on current branch"
    fi
}

# Main cleanup function
main_cleanup() {
    log_info "Starting post-squash-merge cleanup..."
    
    # Remember the original branch we started on
    local original_branch=$(get_current_branch)
    log_info "Starting from branch: $original_branch"
    
    # Abort any existing rebase
    if git rev-parse --git-dir > /dev/null 2>&1 && [ -d "$(git rev-parse --git-dir)/rebase-merge" ]; then
        log_info "Aborting existing rebase..."
        git rebase --abort 2>/dev/null || true
    fi
    
    # Fetch latest changes from origin/main (without merging)
    log_info "Fetching latest changes from origin/main..."
    if git fetch origin main; then
        log_success "Successfully fetched latest changes from origin/main"
        
        # Fast-forward local main to origin/main (without switching branches)
        # This ensures gt stack restack uses the latest main, and comparisons are accurate
        if git rev-parse --verify -q refs/remotes/origin/main >/dev/null 2>&1; then
            local current_branch
            current_branch=$(get_current_branch || echo "")
            if [ -n "$current_branch" ] && [ "$current_branch" != "main" ]; then
                # Use update-ref to avoid switching branches (works in worktrees)
                if git show-ref --verify --quiet refs/heads/main 2>/dev/null; then
                    if git update-ref refs/heads/main refs/remotes/origin/main 2>/dev/null; then
                        log_success "Fast-forwarded local 'main' to origin/main"
                    else
                        log_warning "Failed to fast-forward local 'main' to origin/main (continuing anyway)"
                    fi
                else
                    # Create local main if missing (without checking it out)
                    if git update-ref refs/heads/main refs/remotes/origin/main 2>/dev/null; then
                        log_success "Created local 'main' from origin/main"
                    else
                        log_warning "Failed to create local 'main' from origin/main (continuing anyway)"
                    fi
                fi
            elif [ -z "$current_branch" ]; then
                log_warning "Could not determine current branch, skipping main fast-forward"
            else
                log_info "On 'main'; skipping fast-forward to avoid working tree changes"
            fi
        fi
    else
        log_warning "Failed to fetch from origin/main, continuing anyway"
    fi
    
    # Navigate to bottom of stack
    local bottom_branch
    bottom_branch=$(navigate_to_bottom)
    
    # Capture original stack branches BEFORE any modifications
    # This ensures we can find a valid branch for final restack even if we end up on main
    local original_stack_branches
    original_stack_branches=$(get_stack_branches)
    if [ -n "$original_stack_branches" ]; then
        log_info "Original stack branches:"
        echo "$original_stack_branches" | while read -r branch; do
            log_info "  - $branch"
        done
    fi
    
    # Find merge base
    local merge_base
    merge_base=$(find_merge_base)
    
    # Get commits on main (looking for squash-merged PRs)
    local merge_commits
    if ! merge_commits=$(get_merge_commits "$merge_base"); then
        log_info "No commits to process (stack is up to date with main)."
    else
        local total_commits=$(echo "$merge_commits" | wc -l | tr -d ' ')
        log_info "Found $total_commits commits on origin/main since stack diverged"
        log_info "Scanning for squash-merged PRs that match branches in current stack..."
        echo "" # Blank line for the progress indicator
        
        # Process each merge commit
        local processed_count=0
        local checked_count=0
        while IFS= read -r commit_line; do
            if [ -z "$commit_line" ]; then
                continue
            fi
            
            local commit_sha=$(echo "$commit_line" | cut -d' ' -f1)
            ((checked_count++))
            
            # Show progress on same line (will be cleared if branch is found)
            printf "\r${BLUE}[SCAN]${NC} Checking merge commit %d/%d on origin/main...  " "$checked_count" "$total_commits"
            
            # FAIL-FAST: If processing fails, stop immediately
            if process_merge_commit "$commit_sha" "$commit_line"; then
                # Clear the progress line before showing success message
                printf "\r\033[K"
                ((processed_count++))
            else
                local exit_code=$?
                # Clear the progress line
                printf "\r\033[K"
                
                if [ $exit_code -ne 0 ]; then
                    # Non-zero return means actual failure
                    log_error "Failed to process merge commit $commit_sha"
                    log_error "Stopping to prevent further issues. Repository may be in an inconsistent state."
                    log_info "To continue, resolve any conflicts and rerun this script."
                    exit 1
                fi
                # If exit_code is 0, it was just skipped (no action needed)
            fi
            
        done <<< "$merge_commits"
        
        # Clear the progress line and show final summary
        printf "\r\033[K"
        local skipped_count=$((total_commits - processed_count))
        log_success "Scanned $total_commits merge commits on origin/main: processed $processed_count, skipped $skipped_count"
    fi
    
    # Always clean up branches that are identical to main or empty
    cleanup_identical_branches
    
    # Final restack - ensure we're on a tracked branch first (NOT main)
    log_info "Performing final restack..."
    
    local should_restack=true
    local current_for_restack=$(get_current_branch)
    
    # SAFETY CHECK: Never restack from main/master - this would restack ALL branches
    if [[ "$current_for_restack" == "main" ]] || [[ "$current_for_restack" == "master" ]]; then
        log_info "Currently on $current_for_restack, need to find a branch from original stack..."
        
        local tracked_branch=""
        while IFS= read -r branch_name; do
            if [ -z "$branch_name" ]; then
                continue
            fi
            # Clean up branch name (remove any artifacts)
            branch_name=$(echo "$branch_name" | sed 's/ *(current).*$//' | sed 's/ *(needs restack).*$//' | sed 's/ *$//')
            
            # Check if this branch still exists locally
            if git show-ref --verify --quiet "refs/heads/$branch_name" 2>/dev/null; then
                tracked_branch="$branch_name"
                log_info "Found surviving branch from original stack: $branch_name"
                break
            fi
        done <<< "$original_stack_branches"
        
        if [ -n "$tracked_branch" ]; then
            log_info "Checking out tracked branch from original stack: $tracked_branch"
            if gt branch checkout "$tracked_branch"; then
                current_for_restack="$tracked_branch"
            else
                log_warning "Failed to checkout tracked branch, skipping restack"
                should_restack=false
            fi
        else
            log_success "No branches from original stack remain - cleanup complete, no restack needed"
            should_restack=false
        fi
    # Also check if current branch is tracked by gt (not just "not main")
    elif ! gt branch info > /dev/null 2>&1; then
        log_warning "Current branch $current_for_restack is not tracked by gt, skipping restack"
        should_restack=false
    fi
    
    # Final safety check before restack
    current_for_restack=$(get_current_branch)
    if [[ "$current_for_restack" == "main" ]] || [[ "$current_for_restack" == "master" ]]; then
        log_warning "Still on $current_for_restack after navigation attempts - refusing to restack from main"
        should_restack=false
    fi
    
    # Now try restack if we're on a valid tracked branch
    if [[ "$should_restack" == "true" ]] && gt branch info > /dev/null 2>&1; then
        # Let gt stack restack decide if restacking is needed
        # It's smarter about detecting conflicts and will skip if not needed
        log_info "Running gt stack restack..."
        
        # Capture output to check for conflicts
        local restack_output
        local restack_exit_code=0
        restack_output=$(gt stack restack 2>&1) || restack_exit_code=$?
        
        # Check if we're in a rebase state (which indicates a conflict occurred)
        if git rev-parse --git-dir > /dev/null 2>&1 && [ -d "$(git rev-parse --git-dir)/rebase-merge" ]; then
            log_error "Repository is in a rebase state - merge conflict detected!"
            # Check for unmerged files
            if git diff --name-only --diff-filter=U 2>/dev/null | grep -q .; then
                log_error "Unmerged files detected:"
                git diff --name-only --diff-filter=U 2>/dev/null | while read -r file; do
                    log_error "  - $file"
                done
            fi
            # Show conflict messages from restack output
            if echo "$restack_output" | grep -qiE "(conflict|Unmerged files|Hit conflict)"; then
                echo "$restack_output" | grep -iE "(conflict|Unmerged files|Hit conflict)" | while read -r line; do
                    log_error "  $line"
                done
            fi
            log_error "Stopping to prevent further issues. Repository is in a conflicted state."
            log_info "To resolve:"
            log_info "  1. Resolve the listed merge conflicts"
            log_info "  2. Mark them as resolved with 'gt add .'"
            log_info "  3. Run 'gt continue' to continue, or 'gt rebase --abort' to cancel"
            exit 1
        fi
        
        # Check for conflict indicators in output (even if not in rebase state yet)
        if echo "$restack_output" | grep -qiE "(Hit conflict|Unmerged files)"; then
            log_error "Merge conflict detected during restack!"
            echo "$restack_output" | grep -iE "(Hit conflict|Unmerged files)" | while read -r line; do
                log_error "  $line"
            done
            log_error "Stopping to prevent further issues."
            log_info "To resolve:"
            log_info "  1. Resolve the listed merge conflicts"
            log_info "  2. Mark them as resolved with 'gt add .'"
            log_info "  3. Run 'gt continue' to continue, or 'gt rebase --abort' to cancel"
            exit 1
        fi
        
        # Check if restack succeeded
        if [ $restack_exit_code -eq 0 ]; then
            log_success "Successfully restacked"
        else
            # Check if it failed because restack wasn't needed
            if echo "$restack_output" | grep -q "does not need to be restacked"; then
                log_info "Stack is already up to date, no restack needed"
            else
                log_warning "Restack failed for unknown reason"
                log_info "Output: $restack_output"
                log_info "Continuing with sync operation..."
            fi
        fi
    else
        log_warning "Skipping restack - no tracked branch available"
    fi
    
    # Note: We don't call 'gt repo sync' here - let the user run it manually if needed
    # This avoids the verbose output from gt checking all local branches
    
    # Navigate back to appropriate branch
    navigate_back_to_original_or_bottom "$original_branch"
    
    log_success "Post-squash-merge cleanup completed successfully!"
}

# Print usage
print_usage() {
    cat <<'EOF_USAGE'
Usage: gt stack sync [-h | --help]

Post-squash-merge cleanup for the current stack. Finds branches in your stack
whose PRs were squash-merged into main, squashes and rebases them onto their
merge commits, removes branches now identical to main, and restacks the rest.

Options:
  -h, --help    Show this help and exit without changing anything.

Run from a branch in a tracked stack. Any other argument is an error.
EOF_USAGE
}

# Handle arguments before any git operation
parse_args() {
    local arg
    for arg in "$@"; do
        case "$arg" in
            -h|--help)
                print_usage
                exit 0
                ;;
        esac
    done

    if [ "$#" -gt 0 ]; then
        echo "Unknown argument: $1" >&2
        print_usage >&2
        exit 2
    fi
}

# Main execution
main() {
    parse_args "$@"

    log_info "Post-Squash-Merge Cleanup Script"
    log_info "================================="
    
    # Pre-flight checks
    check_gt_command
    check_gh_command
    check_git_repo
    check_tracked_branch
    
    # Run main cleanup
    main_cleanup
}

# Run main function
main "$@"
