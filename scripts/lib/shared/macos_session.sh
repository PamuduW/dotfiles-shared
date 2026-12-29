# shellcheck shell=bash
# Prepare one process, and what it starts, to run managed scripts on a Mac.
#
# macOS ships Bash 3.2 and BSD tools. The managed scripts are written for Bash 5
# and GNU tools, so on a Mac both come from Homebrew. PATH changes here only:
# nothing is written, and the operator's own shell never sees the GNU names.
#
# This installs nothing. A missing package is named in a command to run.
#
# Kept to syntax Bash 3.2 can parse and run. A launcher calls it before anything
# newer is reached:
#
#   source "$DOTFILES_SHARED_LIB/macos_session.sh"
#   macos_session_enter "${BASH_SOURCE[0]}" "$@" || exit 1

if [[ "${_DOTFILES_MACOS_SESSION_LOADED:-0}" == 1 ]]; then
	return 0
fi
_DOTFILES_MACOS_SESSION_LOADED=1

# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/platform.sh"

_MACOS_DEFAULT_PREFIX=/opt/homebrew

_macos_session_bash_is_old() {
	((BASH_VERSINFO[0] < 5))
}

# Homebrew's own directories are inspected rather than PATH. A shell that was
# never set up for Homebrew has it installed and not on PATH, and Apple's
# /usr/bin/git and /usr/bin/python3 can exist only to offer an install dialog.
_macos_session_prefix() {
	if [[ -n "${HOMEBREW_PREFIX:-}" && -x "$HOMEBREW_PREFIX/bin/brew" ]]; then
		printf '%s\n' "$HOMEBREW_PREFIX"
	elif [[ -x "$_MACOS_DEFAULT_PREFIX/bin/brew" ]]; then
		printf '%s\n' "$_MACOS_DEFAULT_PREFIX"
	else
		return 1
	fi
}

# The formulae not installed under prefix $1, on one line. dotfiles/bootstrap.sh
# carries the same list, because it runs before this file has been cloned.
_macos_session_missing() {
	local prefix="$1" missing=''
	[[ -x "$prefix/bin/bash" ]] || missing="$missing bash"
	[[ -d "$prefix/opt/coreutils/libexec/gnubin" ]] || missing="$missing coreutils"
	[[ -x "$prefix/bin/flock" ]] || missing="$missing flock"
	[[ -x "$prefix/bin/git" ]] || missing="$missing git"
	[[ -d "$prefix/opt/grep/libexec/gnubin" ]] || missing="$missing grep"
	[[ -x "$prefix/bin/python3" ]] || missing="$missing python3"
	printf '%s\n' "${missing# }"
}

# macos_session_enter <script> [args...]
#
# Does nothing off macOS. On a Mac it returns with PATH ready, replaces this
# process with the same script under Homebrew's Bash, or explains what is
# missing and returns 1.
macos_session_enter() {
	local arch prefix missing
	[[ "$(platform_os 2>/dev/null)" == darwin ]] || return 0
	arch="$(platform_arch)" || return 1
	if [[ "$arch" != arm64 ]]; then
		printf '  Only Apple Silicon Macs are supported.\n' >&2
		return 1
	fi
	if ! prefix="$(_macos_session_prefix)"; then
		printf '  Homebrew is required. Install it from https://brew.sh, then run:\n' >&2
		printf '    %s/bin/brew install %s\n' "$_MACOS_DEFAULT_PREFIX" "$(_macos_session_missing "$_MACOS_DEFAULT_PREFIX")" >&2
		return 1
	fi
	missing="$(_macos_session_missing "$prefix")"
	if [[ -n "$missing" ]]; then
		printf '  Some required Homebrew packages are missing. Run:\n' >&2
		printf '    %s/bin/brew install %s\n' "$prefix" "$missing" >&2
		return 1
	fi
	if _macos_session_bash_is_old; then
		if [[ -n "${_MACOS_SESSION_RESTARTED:-}" ]]; then
			printf '  %s/bin/bash is still older than 5. Run: %s/bin/brew upgrade bash\n' "$prefix" "$prefix" >&2
			return 1
		fi
		_MACOS_SESSION_RESTARTED=1 exec "$prefix/bin/bash" "$@"
	fi
	unset _MACOS_SESSION_RESTARTED
	local tools="$prefix/opt/coreutils/libexec/gnubin:$prefix/opt/grep/libexec/gnubin:$prefix/bin"
	# A child of a prepared process inherits the directories already.
	[[ ":$PATH:" == *":$tools:"* ]] || PATH="$tools:$PATH"
	export PATH
}
