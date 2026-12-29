# shellcheck shell=bash
# Which system this is, answered the same way for every caller.
#
# Detection only. Which package, asset name or component a platform gets is the
# consuming product's decision. Each function prints one normalized value, or
# prints nothing, explains itself on stderr and returns 1.
#
# Kept to syntax the Bash 3.2 that macOS ships can parse: the answer is needed
# before a newer Bash has been found.

if [[ "${_DOTFILES_PLATFORM_LOADED:-0}" == 1 ]]; then
	return 0
fi
_DOTFILES_PLATFORM_LOADED=1

# linux | darwin
platform_os() {
	local kernel
	kernel="$(uname -s 2>/dev/null)" || kernel=''
	case "$kernel" in
	Linux) printf 'linux\n' ;;
	Darwin) printf 'darwin\n' ;;
	*)
		printf '  Unsupported operating system: %s\n' "${kernel:-unknown}" >&2
		return 1
		;;
	esac
}

# amd64 | arm64
#
# A shell translated by Rosetta reports x86_64 on an arm64 Mac. Neither answer
# is safe there: amd64 installs the wrong binaries, and arm64 misdescribes the
# processes this shell starts. So it is refused, with the way out.
platform_arch() {
	local machine
	machine="$(uname -m 2>/dev/null)" || machine=''
	case "$machine" in
	x86_64 | amd64)
		if _platform_is_translated; then
			printf '  This shell runs under Rosetta. Start a native one, then rerun: arch -arm64 bash\n' >&2
			return 1
		fi
		printf 'amd64\n'
		;;
	aarch64 | arm64) printf 'arm64\n' ;;
	*)
		printf '  Unsupported CPU architecture: %s\n' "${machine:-unknown}" >&2
		return 1
		;;
	esac
}

# The key is absent on an Intel Mac. /usr/sbin is appended because a minimal
# PATH omits it, and a missing sysctl would read as "not translated".
_platform_is_translated() {
	[[ "$(uname -s 2>/dev/null)" == Darwin ]] || return 1
	[[ "$(PATH="$PATH:/usr/sbin" sysctl -n sysctl.proc_translated 2>/dev/null)" == 1 ]]
}

# wsl | linux | macos
#
# The kernel release identifies WSL when sudo or a service manager has stripped
# the interop variables, and the variables identify it on a custom kernel. A
# container on a WSL host shares its kernel and therefore reads as wsl. This
# says where the system runs, not whether Windows programs can be started.
platform_environment() {
	local os release
	os="$(platform_os)" || return 1
	if [[ "$os" == darwin ]]; then
		printf 'macos\n'
		return 0
	fi
	release="$(uname -r 2>/dev/null)" || release=''
	if [[ -n "${WSL_DISTRO_NAME:-}${WSL_INTEROP:-}" || "$release" == *[Mm]icrosoft* ]]; then
		printf 'wsl\n'
	else
		printf 'linux\n'
	fi
}
