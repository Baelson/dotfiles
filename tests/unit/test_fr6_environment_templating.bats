#!/usr/bin/env bats
#
# FR-6: Environment Templating Testing
#
# This test suite validates support for different configurations for
# work vs personal environments as specified in FR-6 requirements.
#
# NOTE: FR-6 is currently marked as "In Progress" - these tests validate
# the templating infrastructure even if full work/personal differentiation
# is not yet implemented.
#
# Reference: docs/PRD.md#fr-6-environment-templating
#

load '../lib/test_helper'

setup() {
    setup_common
    setup_github_actions_env
}

teardown() {
    cleanup_common
}

# FR-6.1: Template file support infrastructure
@test "FR-6.1: Chezmoi template infrastructure exists" {
    # Check for chezmoi configuration that supports templating (can be implicit)
    [[ -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml.tmpl" || -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml" || -f "$DOTFILES_SOURCE_DIR/.chezmoiexternal.toml.tmpl" ]]

    # Template files use .tmpl extension
    template_count=$(find "$DOTFILES_ROOT" -name "*.tmpl" 2>/dev/null | wc -l | tr -d ' ')

    # Should have at least 1 template file
    [[ $template_count -ge 1 ]]
}

@test "FR-6.2: Environment detection capability" {
    # Check if there's environment detection logic in configuration
    env_detection_found=false

    # Look for environment detection in chezmoi config
    if [[ -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml.tmpl" ]]; then
        if grep -q -E "(work|personal|hostname|domain)" "$DOTFILES_SOURCE_DIR/.chezmoi.toml.tmpl"; then
            env_detection_found=true
        fi
    fi

    # Look for environment detection in bootstrap scripts
    for script in "$BOOTSTRAP_DIR"/*.sh; do
        if [[ -f "$script" ]]; then
            if grep -q -E "(hostname|work|personal|environment|WORK|PERSONAL)" "$script"; then
                env_detection_found=true
                break
            fi
        fi
    done

    # Look for template files that might indicate environment differentiation.
    # NUL-delimited so source paths containing spaces (e.g. "private_Application
    # Support/") don't word-split under xargs (macOS-safe; pre-existing bug).
    if find "$DOTFILES_ROOT" -name "*.tmpl" -print0 2>/dev/null | xargs -0 grep -qE "(work|personal|hostname)" 2>/dev/null; then
        env_detection_found=true
    fi

    # Test passes if infrastructure exists (even if not fully implemented)
    [[ "$env_detection_found" == "true" ]] || [[ -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml.tmpl" ]] || [[ -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml" ]]
}

@test "FR-6.3: Template variable system" {
    # Check for template variable usage in any template files
    template_vars_found=false

    # Look for Go template syntax in .tmpl files
    if find "$DOTFILES_ROOT" -name "*.tmpl" 2>/dev/null | head -5 | xargs -r grep -q "{{"; then
        template_vars_found=true
    fi

    # Check chezmoi config for data/variables
    if [[ -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml.tmpl" ]]; then
        if grep -q -E "(data:|variables:|\.)" "$DOTFILES_SOURCE_DIR/.chezmoi.toml.tmpl"; then
            template_vars_found=true
        fi
    fi

    # Template variable usage is required for environment differentiation
    [[ "$template_vars_found" == "true" ]]
}

# The public copy names its shell and Git configs create_dot_* (create-if-absent),
# so FR-6.4, FR-6.7 and FR-6.14 accept both spellings.
@test "FR-6.4: Git configuration templating readiness" {
    # Check if Git configuration is ready for templating
    git_templating_ready=false

    # Look for git template file
    if [[ -f "$DOTFILES_SOURCE_DIR/dot_gitconfig.tmpl" ]]; then
        git_templating_ready=true
        # Should contain template variables for user info
        grep -q "{{" "$DOTFILES_SOURCE_DIR/dot_gitconfig.tmpl"
    elif [[ -f "$DOTFILES_SOURCE_DIR/dot_gitconfig" ]] || [[ -f "$DOTFILES_SOURCE_DIR/create_dot_gitconfig" ]]; then
        # Static gitconfig exists (could be converted to template)
        git_templating_ready=true
    fi

    [[ "$git_templating_ready" == "true" ]]
}

@test "FR-6.5: SSH key management templating infrastructure" {
    # Check for SSH configuration templating capability
    ssh_templating_ready=false

    # Look for SSH template or encrypted SSH configs
    if [[ -f "$DOTFILES_SOURCE_DIR/private_dot_ssh/config.tmpl" ]] || find "$DOTFILES_ROOT" -name "encrypted_dot_ssh" -type d 2>/dev/null | grep -q .; then
        ssh_templating_ready=true
    fi

    # Check if SSH keys are managed (prerequisite for environment differentiation)
    if find "$DOTFILES_ROOT" -name "*ssh*" 2>/dev/null | grep -q .; then
        ssh_templating_ready=true
    fi

    [[ "$ssh_templating_ready" == "true" ]]
}

@test "FR-6.6: Package management environment differentiation readiness" {
    # Check if package management is ready for environment-specific packages
    package_templating_ready=false

    # Look for Brewfile template (chezmoi maps Brewfile -> ~/Brewfile)
    if [[ -f "$DOTFILES_SOURCE_DIR/Brewfile.tmpl" ]]; then
        package_templating_ready=true
    elif [[ -f "$DOTFILES_SOURCE_DIR/Brewfile" ]]; then
        # Static Brewfile exists (could support templating)
        package_templating_ready=true
    fi

    [[ "$package_templating_ready" == "true" ]]
}

@test "FR-6.7: Shell prompt environment customization readiness" {
    # Check if shell prompts are ready for environment customization
    prompt_templating_ready=false

    # Look for shell config templates
    if [[ -f "$DOTFILES_SOURCE_DIR/dot_zshrc.tmpl" ]] || [[ -f "$DOTFILES_SOURCE_DIR/dot_p10k.zsh.tmpl" ]]; then
        prompt_templating_ready=true
    elif [[ -f "$DOTFILES_SOURCE_DIR/dot_zshrc" ]] || [[ -f "$DOTFILES_SOURCE_DIR/dot_p10k.zsh" ]] \
        || [[ -f "$DOTFILES_SOURCE_DIR/create_dot_zshrc" ]] || [[ -f "$DOTFILES_SOURCE_DIR/create_dot_p10k.zsh" ]]; then
        # Shell configs exist (could support templating)
        prompt_templating_ready=true
    fi

    [[ "$prompt_templating_ready" == "true" ]]
}

@test "FR-6.8: Environment-specific ignore patterns capability" {
    # Check if ignore patterns can be environment-specific
    ignore_templating_ready=false

    # Look for templated chezmoiignore
    if [[ -f "$DOTFILES_ROOT/.chezmoiignore.tmpl" ]]; then
        ignore_templating_ready=true
    elif [[ -f "$DOTFILES_SOURCE_DIR/.chezmoiignore" ]]; then
        # Static ignore file exists
        ignore_templating_ready=true

        # Check if it contains conditional patterns
        if grep -q -E "({{|work|personal)" "$DOTFILES_SOURCE_DIR/.chezmoiignore"; then
            ignore_templating_ready=true
        fi
    fi

    [[ "$ignore_templating_ready" == "true" ]]
}


@test "FR-6.10: Template syntax validation" {
    # Validate that any existing template files use correct Go template syntax
    template_syntax_ok=true

    # Check all .tmpl files for balanced template braces
    while IFS= read -r -d '' template_file; do
        if [[ -f "$template_file" ]]; then
            local open_count close_count
            open_count=$(grep -o "{{" "$template_file" | wc -l | tr -d ' ')
            close_count=$(grep -o "}}" "$template_file" | wc -l | tr -d ' ')
            if [[ $open_count -ne $close_count ]]; then
                template_syntax_ok=false
                break
            fi
        fi
    done < <(find "$DOTFILES_ROOT" -name "*.tmpl" -print0 2>/dev/null)

    [[ "$template_syntax_ok" == "true" ]]
}

@test "FR-6.11: Cross-machine synchronization readiness" {
    # Check if system supports cross-machine sync for different environments
    sync_ready=false

    # Requires both git (for sync) and chezmoi (for apply)
    [[ -d "$DOTFILES_ROOT/.git" ]] || return 1
    command -v chezmoi &> /dev/null
}

@test "FR-6.12: Template testing and validation capability" {
    # Template changes can be tested safely via chezmoi's native dry-run /
    # diff / execute-template commands. (Previously this also checked
    # setup.sh --dry-run, but setup.sh was removed in ISSUE-019.)
    command -v chezmoi &> /dev/null
}

@test "FR-6.13: Environment templating documentation readiness" {
    # Check if documentation mentions environment differentiation
    docs_ready=false

    # Look for environment-related documentation
    if find "$DOTFILES_ROOT/docs" -name "*.md" 2>/dev/null | head -5 | xargs -r grep -q -i "environment\|work\|personal\|template"; then
        docs_ready=true
    fi

    # Check for README or main documentation
    if [[ -f "$DOTFILES_ROOT/README.md" ]] && grep -q -i "environment\|work\|personal" "$DOTFILES_ROOT/README.md"; then
        docs_ready=true
    fi

    [[ "$docs_ready" == "true" ]]
}

@test "FR-6.14: Future implementation framework validation" {
    # Validate that the infrastructure exists for full FR-6 implementation
    infrastructure_ready=true
    required_components=0

    # Chezmoi configuration
    if [[ -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml.tmpl" ]] || [[ -f "$DOTFILES_SOURCE_DIR/.chezmoi.toml" ]]; then
        ((++required_components)) || return 1
    fi

    # Git configuration (ready for templating)
    if [[ -f "$DOTFILES_SOURCE_DIR/dot_gitconfig" ]] || [[ -f "$DOTFILES_SOURCE_DIR/dot_gitconfig.tmpl" ]] || [[ -f "$DOTFILES_SOURCE_DIR/create_dot_gitconfig" ]]; then
        ((++required_components)) || return 1
    fi

    # Package management (ready for environment differentiation)
    if [[ -f "$DOTFILES_SOURCE_DIR/Brewfile" ]] || [[ -f "$DOTFILES_SOURCE_DIR/Brewfile.tmpl" ]]; then
        ((++required_components)) || return 1
    fi

    # All 3 must be ready. This asserted >=2 while the config check pointed at
    # a `.chezmoi.yaml` this repo has never had — so the config component was
    # silently never counted, 2/3 passed, and the threshold hid the miscount
    # (FLP-003). With the check repointed at the real `.chezmoi.toml.tmpl` all
    # three exist, so >=3 is the honest bar and a regression now fails.
    [[ $required_components -ge 3 ]]
}

@test "FR-6.9: environment detection has an explicit manual override" {
    # The gap FLP-002/FLP-003 were paired on. Hostname-based detection alone is
    # insufficient: `work` is derived from a hostname pattern, so a machine that
    # does not match has no way to declare itself a work machine. The override
    # is a round trip and BOTH halves are load-bearing — the config template
    # must read a caller-supplied `work` back in AND emit it into rendered
    # [data], or `chezmoi init --data work=true` silently does nothing.
    local cfg="${DOTFILES_SOURCE_DIR}/.chezmoi.toml.tmpl"

    grep -q 'hasKey . "work"' "${cfg}" \
        && grep -qE '^[[:space:]]*work = \{\{ \$work \}\}' "${cfg}"
}
