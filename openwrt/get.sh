#!/bin/sh
# Doctor Mobile for OpenWrt: install or update with one command.
#
#   wget -qO- https://raw.githubusercontent.com/PoriyaVali/drmobile-updates/main/openwrt/get.sh | sh
#   wget -qO- https://drmobjay.com/updates/openwrt/get.sh | sh        (inside Iran)
#
# Once installed, the same script is on the router as `drmobile-update`.
#
#   drmobile-update            install, or update if a newer release exists
#   drmobile-update --check    only say what is installed and what is published
#   drmobile-update --force    install the published release even if not newer
#
# It reads the release manifest the router's own updater and the apps read
# (openwrt/version.json in each release source, GitHub first, then the Iran
# relay), takes this CPU's archive, checks its SHA-256 against the manifest,
# and runs the archive's install.sh, which checks every file again and puts
# the previous files back if anything fails. Settings are kept.
#
# DRMOBILE_SOURCES (space-separated https bases) replaces the built-in
# sources, for a mirror of your own.
set -eu
# All in one function: when piped into sh, nothing runs until every line
# has arrived, and no command reads the rest of the script as its input.
main() {
fail() { printf 'Doctor Mobile: %s\n' "$*" >&2; exit 1; }
say() { printf 'Doctor Mobile: %s\n' "$*"; }

mode=install
force=0
for arg in "$@"; do
	case "$arg" in
		--check) mode=check ;;
		--force) force=1 ;;
		-h|--help) sed -n '2,20p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'; exit 0 ;;
		*) fail "unknown option $arg (use --check or --force)" ;;
	esac
done
[ "$(id -u)" = 0 ] || fail 'run as root on the router.'
[ -f /etc/openwrt_release ] || fail 'this is for OpenWrt routers.'

sources=${DRMOBILE_SOURCES:-'https://raw.githubusercontent.com/PoriyaVali/drmobile-updates/main https://drmobjay.com/updates'}

# The archive name for this CPU, as install.sh and the packages name it.
arm_build() {
	if grep -Eq '^CPU architecture:[[:space:]]*([7-9]|AArch64)' /proc/cpuinfo && grep -Eqw 'vfpv3|vfpv4|vfpd32' /proc/cpuinfo; then
		echo armv7; else echo armv5; fi
}
# Uses dd+tr rather than od (od is disabled in default OpenWrt BusyBox).
byte_order() { dd if=/bin/busybox bs=1 skip=5 count=1 2>/dev/null | tr '\001\002' '12'; }
feed=$(. /etc/openwrt_release; printf '%s' "${DISTRIB_ARCH:-}")
case "$feed" in
	aarch64*) cpu=arm64 ;;
	x86_64*) cpu=amd64 ;;
	arm_*) cpu=$(arm_build) ;;
	mipsel_*) cpu=mipsle ;;
	mips_*) cpu=mips ;;
	mips64el_*) cpu=mips64le ;;
	mips64_*) cpu=mips64 ;;
	i386_*) cpu=386 ;;
	riscv64_*) cpu=riscv64 ;;
	loongarch64_*) cpu=loongarch64 ;;
	*)
		case "$(uname -m)" in
			aarch64|arm64) cpu=arm64 ;;
			x86_64) cpu=amd64 ;;
			arm*) cpu=$(arm_build) ;;
			mips) [ "$(byte_order)" = 2 ] && cpu=mips || cpu=mipsle ;;
			mips64) [ "$(byte_order)" = 2 ] && cpu=mips64 || cpu=mips64le ;;
			i?86) cpu=386 ;;
			riscv64) cpu=riscv64 ;;
			loongarch64) cpu=loongarch64 ;;
			*) fail "unsupported CPU $(uname -m) ($feed)." ;;
		esac ;;
esac

work=$(mktemp -d /tmp/drmobile-get.XXXXXX)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

# fetch URL FILE: one small file (a manifest), a few tries on a bad line.
fetch() {
	for try in 1 2 3; do
		rm -f "$2"
		started=$(date +%s)
		if command -v curl >/dev/null 2>&1; then
			curl -fsSL --connect-timeout 20 --max-time 60 -o "$2" "$1" 2>/dev/null && return 0
		elif command -v uclient-fetch >/dev/null 2>&1; then
			uclient-fetch -q -T 20 -O "$2" "$1" 2>/dev/null && return 0
		else
			wget -q -T 20 -O "$2" "$1" 2>/dev/null && return 0
		fi
		# No answer for the whole timeout: the host is blocked (GitHub on
		# many Iranian lines drops packets silently), not a line that broke
		# off. Waiting twice more would keep the user staring at nothing for
		# a minute and a half; the next source is asked at once.
		[ $(($(date +%s) - started)) -lt 18 ] || return 1
		[ "$try" = 3 ] || sleep $((try * 3))
	done
	return 1
}

# resume URL PART: go on with PART from where it stopped. A download that
# sends nothing for a minute is cut (and retried by the caller); a slow one
# is left to finish however long it takes. OpenWrt's uclient-fetch (also its
# `wget`) cannot continue: its -c sends no Range header (seen on 25.12), so
# with it each try starts again, which is why releases are also published in
# pieces (below).
resume() {
	if command -v curl >/dev/null 2>&1; then
		curl -fsL --connect-timeout 20 --speed-limit 512 --speed-time 60 -C - -o "$2" "$1" 2>/dev/null
	elif command -v uclient-fetch >/dev/null 2>&1; then
		uclient-fetch -q -T 60 -O "$2.new" "$1" 2>/dev/null && mv -f "$2.new" "$2"
	else
		wget -q -c -T 60 -O "$2" "$1" 2>/dev/null
	fi
}

# rotate: the source after $index. Once some source has delivered, a source
# that failed three times running without ever delivering anything (a
# blocked host, a missing file) is left out: on a line that drops, the good
# one is not made to share its tries with it.
rotate() {
	eval "[ \"\${good_$index:-0}\" = 1 ] || bad_$index=1"
	k=0
	while [ "$k" -lt "$count" ]; do
		index=$((index % count + 1)) k=$((k + 1))
		[ "$delivered" = 1 ] || break
		eval "[ \"\${good_$index:-0}\" = 1 ] || [ \"\${bad_$index:-0}\" = 0 ]" && break
	done
	pause=5
}

# piece URL FILE: one piece of a release, one try; the caller checks it.
piece() {
	rm -f "$2"
	if command -v curl >/dev/null 2>&1; then
		curl -fsL --connect-timeout 20 --speed-limit 512 --speed-time 60 -o "$2" "$1" 2>/dev/null
	elif command -v uclient-fetch >/dev/null 2>&1; then
		uclient-fetch -q -T 60 -O "$2" "$1" 2>/dev/null
	else
		wget -q -T 60 -O "$2" "$1" 2>/dev/null
	fi
}

# HTTPS needs a TLS library for wget and CA certificates. OpenWrt 21.02 and
# later have both; a bare 19.07 image does not.
https_ready() {
	[ -f /etc/ssl/certs/ca-certificates.crt ] || return 1
	command -v curl >/dev/null 2>&1 && return 0
	# uclient-fetch loads this at run time. Test each path on its own: one
	# `ls` over both fails whenever either is missing, and /usr/lib never
	# has it, which once sent every router to the package feed for nothing.
	for lib in /lib/libustream-ssl.so* /usr/lib/libustream-ssl.so*; do
		[ -e "$lib" ] && return 0
	done
	return 1
}
if ! https_ready; then
	say 'installing HTTPS support (ca-bundle and a TLS library) from the firmware feed'
	if command -v apk >/dev/null 2>&1; then apk update </dev/null >/dev/null && apk add ca-bundle libustream-mbedtls >/dev/null || true
	else opkg update </dev/null >/dev/null && { opkg install ca-bundle libustream-mbedtls >/dev/null || opkg install ca-bundle libustream-openssl >/dev/null; } || true; fi
	https_ready || fail 'no HTTPS download support. Install ca-bundle and libustream-mbedtls (or curl), then run this again.'
fi

# Version order as the router's updater compares: the numbers in turn.
newer() {
	awk -v a="$1" -v b="$2" 'BEGIN {
		na = split(a, x, /[^0-9]+/); nb = split(b, y, /[^0-9]+/); i = 1; j = 1
		while (1) {
			while (i <= na && x[i] == "") i++
			while (j <= nb && y[j] == "") j++
			if (i > na && j > nb) exit 1
			p = (i <= na) ? x[i] + 0 : 0; q = (j <= nb) ? y[j] + 0 : 0
			if (p != q) exit !(p > q)
			i++; j++
		}
	}'
}

installed=''
[ ! -x /usr/libexec/drmobile-router ] || installed=$(/usr/libexec/drmobile-router version 2>/dev/null || true)

# resolve BASE URL: the archive link, which may be relative to the manifest
# (as the relay publishes them); empty unless https.
resolve() {
	out=''
	case "$2" in
		https://*) out=$2 ;;
		*://*|'') return ;;
		/*) out="$(printf '%s' "$1" | sed -E 's#^(https://[^/]+).*#\1#')$2" ;;
		*) out="$1/openwrt/$2" ;;
	esac
	case "$out" in
		*[[:space:]\"\'*?\[\]]*) ;;
		https://*) printf '%s' "$out" ;;
	esac
}

# The release: the first source that answers decides, as in the apps (a
# source saying nothing is newer ends the search, unless an earlier one
# offered something). Every source publishing the same file (same version and
# SHA-256) is a mirror for the download.
latest=''
version=''
sum=''
mirrors=''
pieces=''
pmirrors=''
for base in $sources; do
	base=${base%/}
	case "$base" in https://*) ;; *) say "skipping $base: not https"; continue ;; esac
	if ! fetch "$base/openwrt/version.json" "$work/version.json"; then
		say "no answer from $base"
		continue
	fi
	v=$(jsonfilter -i "$work/version.json" -e '@.version' 2>/dev/null || true)
	u=$(jsonfilter -i "$work/version.json" -e "@.files['$cpu'].url" 2>/dev/null || true)
	h=$(jsonfilter -i "$work/version.json" -e "@.files['$cpu'].sha256" 2>/dev/null | tr 'A-F' 'a-f' || true)
	# The archive's pieces, in order, when the source publishes them.
	p=$(jsonfilter -i "$work/version.json" -e "@.files['$cpu'].parts[*]" 2>/dev/null | tr 'A-F' 'a-f' | tr '\n' ' ' || true)
	printf '%s' "$p" | grep -Eq '^([0-9a-f]{64} )+$' || p=''
	if ! printf '%s' "$v" | grep -Eq '^v?[0-9]+(\.[0-9]+)*([-+][0-9A-Za-z.-]+)?$'; then
		say "$base sent no usable manifest"
		continue
	fi
	[ -n "$latest" ] || latest=$v
	if [ -z "$version" ]; then
		if [ -n "$installed" ] && [ "$force" = 0 ] && ! newer "$v" "$installed"; then
			say "installed $installed is the latest ($v from $base)."
			exit 0
		fi
		u=$(resolve "$base" "$u")
		if [ -z "$u" ] || ! printf '%s' "$h" | grep -Eq '^[0-9a-f]{64}$'; then
			say "$base has no usable $cpu archive in $v"
			continue
		fi
		version=$v sum=$h mirrors=$u pieces=$p
		[ -z "$p" ] || pmirrors=$u
		[ "$mode" != check ] || { say "installed: ${installed:-none}; published: $version ($base)."; exit 0; }
	elif [ "$v" = "$version" ] && [ "$h" = "$sum" ]; then
		u=$(resolve "$base" "$u")
		[ -z "$u" ] || mirrors="$mirrors $u"
		[ -z "$u" ] || [ -z "$pieces" ] || [ "$p" != "$pieces" ] || pmirrors="$pmirrors $u"
	fi
done
[ -n "$latest" ] || fail 'no release source answered. Check the internet connection, or set DRMOBILE_SOURCES.'
[ -n "$version" ] || fail "the $latest release has no archive for $cpu."

# Parts of a download kept in /tmp under the file's checksum, so running
# this again goes on from them; those of other releases are removed.
tag=$(printf '%s' "$sum" | cut -c1-16)
part="/tmp/drmobile-get-$tag.part"
dir="/tmp/drmobile-get-$tag"
for old in /tmp/drmobile-get-*; do
	[ -e "$old" ] && [ "$old" != "$part" ] && [ "$old" != "$dir" ] && rm -rf "$old"
done
need=200000
[ -f "$part" ] && need=$((need - $(du -k "$part" | cut -f1)))
[ -d "$dir" ] && need=$((need - $(du -sk "$dir" | cut -f1)))
[ "$need" -gt 0 ] || need=0
free=$(df -Pk /tmp | awk 'NR==2 {print $4}')
[ "${free:-0}" -gt "$need" ] || fail 'not enough free memory in /tmp (200 MB needed).'

if [ -n "$pmirrors" ]; then
	# Piece by piece (4 MB each, every one checked against the manifest): a
	# line that drops costs the piece it was on, whatever downloader this
	# router has. It gives up after 20 tries in a row bring no piece (about
	# 17 minutes without progress); a mirror failing three times running
	# gives way to the next.
	set -f; set -- $pmirrors; set +f
	count=$#
	total=$(printf '%s' "$pieces" | wc -w)
	mkdir -p "$dir"
	say "downloading $version for $cpu in $total pieces ($count source(s))"
	index=1 failures=0 pause=5 n=0 delivered=0
	for want in $pieces; do
		name=$(printf '%03d' "$n")
		got=''
		[ ! -f "$dir/$name" ] || got=$(sha256sum "$dir/$name" | cut -d' ' -f1)
		while [ "$got" != "$want" ]; do
			url=$(eval "printf '%s' \"\${$index}\"")
			got=''
			if piece "$url.$name" "$dir/$name.new"; then
				got=$(sha256sum "$dir/$name.new" | cut -d' ' -f1)
			fi
			if [ "$got" = "$want" ]; then
				mv -f "$dir/$name.new" "$dir/$name"
				failures=0 pause=5
				eval "good_$index=1"; delivered=1
				break
			fi
			rm -f "$dir/$name.new"
			failures=$((failures + 1))
			[ "$failures" -lt 20 ] || fail "the download kept failing; run the same command again later: it goes on from piece $((n + 1)) of $total."
			# A source failing three times running gives way to the next,
			# which is not made to wait for the first one's failures.
			if [ $((failures % 3)) = 0 ] && [ "$count" -gt 1 ]; then rotate; fi
			say "piece $((n + 1)) of $total failed; trying again in ${pause} s"
			sleep "$pause"
			pause=$((pause * 2)); [ "$pause" -le 60 ] || pause=60
		done
		n=$((n + 1))
		say "piece $n of $total done"
	done
	# Join them, freeing each piece as it goes: /tmp is RAM.
	: > "$work/release.tar.gz"
	n=0
	for want in $pieces; do
		name=$(printf '%03d' "$n")
		cat "$dir/$name" >> "$work/release.tar.gz"
		rm -f "$dir/$name"
		n=$((n + 1))
	done
	rm -rf "$dir"
	[ "$(sha256sum "$work/release.tar.gz" | cut -d' ' -f1)" = "$sum" ] || fail 'the joined pieces do not match the release checksum; nothing was installed.'
else
	# The whole file, resumed where the downloader can: up to 40 tries with a
	# growing pause, a mirror that fails three times running gives way to the
	# next.
	set -f; set -- $mirrors; set +f
	count=$#
	index=1 failures=0 pause=5 try=1 delivered=0
	ok=0
	while [ "$try" -le 40 ]; do
		url=$(eval "printf '%s' \"\${$index}\"")
		[ "$try" = 1 ] && say "downloading $version for $cpu ($count source(s))"
		finished=0
		before=0; [ -f "$part" ] && before=$(wc -c < "$part")
		resume "$url" "$part" && finished=1
		if [ -f "$part" ] && [ "$(sha256sum "$part" | cut -d' ' -f1)" = "$sum" ]; then ok=1; break; fi
		# Finished but wrong (a proxy spoiled it, or a stale part): start again.
		[ "$finished" = 0 ] || { rm -f "$part"; say "the file from $url did not match its checksum"; }
		now=0; [ -f "$part" ] && now=$(wc -c < "$part")
		have=$((now / 1048576))
		# Progress made: a line that drops, not a source that fails. Stay, retry soon.
		if [ "$now" -gt "$before" ]; then failures=0 pause=5; eval "good_$index=1"; delivered=1; else failures=$((failures + 1)); fi
		if [ "$failures" -ge 3 ] && [ "$count" -gt 1 ]; then rotate; failures=0; fi
		try=$((try + 1))
		[ "$try" -le 40 ] || break
		say "download interrupted at ${have} MB; trying again in ${pause} s (attempt $try of 40)"
		sleep "$pause"
		pause=$((pause * 2)); [ "$pause" -le 60 ] || pause=60
	done
	[ "$ok" = 1 ] || fail "the download kept failing; run the same command again later: it goes on from ${have:-0} MB."
	mv -f "$part" "$work/release.tar.gz"
fi
mkdir "$work/release"
tar -xzf "$work/release.tar.gz" -C "$work/release"
rm -f "$work/release.tar.gz"
dir=$(find "$work/release" -mindepth 1 -maxdepth 1 -type d -name 'DoctorMobile-*' | head -n 1)
[ -n "$dir" ] && [ -f "$dir/install.sh" ] || fail 'the archive has no install.sh.'
was_enabled=$(uci -q get drmobile.main.enabled 2>/dev/null || true)
if [ -z "$installed" ]; then
	say 'installing (with the firmware packages it needs)'
	sh "$dir/install.sh" --install-deps </dev/null
else
	say "updating $installed to $version"
	sh "$dir/install.sh" </dev/null
	if [ "$was_enabled" = 1 ] && [ -x /usr/libexec/drmobile-action ]; then
		say 'restarting the VPN'
		/usr/libexec/drmobile-action start </dev/null || say 'could not restart the VPN automatically; reconnect from LuCI or Dr.OpenWRT'
	fi
fi
}
main "$@" </dev/null
