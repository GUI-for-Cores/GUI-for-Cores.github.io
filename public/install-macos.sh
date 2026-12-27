#!/usr/bin/env bash
set -euo pipefail

# Interactive installer for GUI.for.Clash and GUI.for.SingBox.
# curl -fsSL https://gui-for-cores.github.io/install-macos.sh | bash

TTY=/dev/tty
UA="GUI.for.Cores-install"

die() { printf '错误：%s\n' "$*" >&2; exit 1; }
info() { printf '%s\n' "$*"; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "未找到命令：$1"; }

ask() {
	local prompt="$1" def="${2-}" ans
	if [ -n "$def" ]; then
		printf '%s [%s]: ' "$prompt" "$def" >"$TTY"
	else
		printf '%s: ' "$prompt" >"$TTY"
	fi
	IFS= read -r ans <"$TTY" || exit 1
	if [ -z "$ans" ]; then
		ans="$def"
	fi
	printf '%s' "$ans"
}

yesno() {
	local prompt="$1" def="${2:-n}" ans hint
	if [ "$def" = y ]; then
		hint="Y/n"
	else
		hint="y/N"
	fi
	while :; do
		printf '%s [%s]: ' "$prompt" "$hint" >"$TTY"
		IFS= read -r ans <"$TTY" || exit 1
		ans="${ans:-$def}"
		case "$ans" in
		y | Y | yes | YES) return 0 ;;
		n | N | no | NO) return 1 ;;
		esac
		printf '请输入 y 或 n\n' >"$TTY"
	done
}

choose() {
	local ans
	printf '%s: ' "$1" >"$TTY"
	IFS= read -r ans <"$TTY" || exit 1
	printf '%s' "$ans"
}

expand_path() {
	local p="$1" out="" part
	case "$p" in
	"~") p="$HOME" ;;
	"~/"*) p="$HOME/${p#"~/"}" ;;
	esac
	case "$p" in
	/*) ;;
	*) p="$PWD/$p" ;;
	esac
	local IFS=/
	for part in $p; do
		case "$part" in
		"" | .) ;;
		..) out="${out%/*}" ;;
		*) out="$out/$part" ;;
		esac
	done
	printf '%s\n' "${out:-/}"
}

ARCH=
OS_VERSION=
REPO=
APP_ID=
LINK_NAME=
APP_TITLE=
MIRROR=
TMP=
SUDO=

cleanup() {
	if [ -n "${TMP-}" ]; then
		rm -rf "$TMP"
	fi
}
trap cleanup EXIT

detect_arch() {
	case "$(uname -m)" in
	x86_64 | amd64) ARCH=amd64 ;;
	arm64 | aarch64) ARCH=arm64 ;;
	*) die "不支持的架构：$(uname -m)。仅支持 amd64 与 arm64。" ;;
	esac
	# 在 Rosetta 下运行的终端 uname -m 为 x86_64，仍按 Apple 芯片安装 arm64。
	if [ "$ARCH" = amd64 ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ]; then
		ARCH=arm64
	fi
}

detect_os() {
	OS_VERSION=$(sw_vers -productVersion 2>/dev/null || true)
}

check_macos_version() {
	local minimum
	minimum=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$1/Contents/Info.plist" 2>/dev/null || true)
	[ -n "$minimum" ] || return 0
	[ -n "$OS_VERSION" ] || die "无法检测 macOS 版本，已取消安装。"
	if ! awk -v current="$OS_VERSION" -v minimum="$minimum" 'BEGIN {
		split(current, have, "[.]")
		split(minimum, need, "[.]")
		for (i = 1; i <= 3; i++) {
			if (have[i]+0 != need[i]+0) exit (have[i]+0 < need[i]+0)
		}
	}'; then
		die "该版本需要 macOS $minimum 或更高版本。当前为 macOS $OS_VERSION，已取消安装。"
	fi
}

select_app() {
	info ""
	info "请选择要安装的程序："
	info "  1) GFC  — GUI.for.Clash"
	info "  2) GFS  — GUI.for.SingBox"
	local c
	while :; do
		c=$(choose "请输入序号")
		case "$c" in
		1 | gfc | GFC | Gfc)
			REPO=GUI-for-Cores/GUI.for.Clash
			APP_ID=GUI.for.Clash
			LINK_NAME=gui-for-clash
			APP_TITLE="GUI.for.Clash"
			break
			;;
		2 | gfs | GFS | Gfs)
			REPO=GUI-for-Cores/GUI.for.SingBox
			APP_ID=GUI.for.SingBox
			LINK_NAME=gui-for-singbox
			APP_TITLE="GUI.for.SingBox"
			break
			;;
		*) printf '请输入 1 或 2\n' >"$TTY" ;;
		esac
	done
}

default_dir() { printf '%s\n' /Applications; }
data_dir() { printf '%s\n' "$HOME/Library/Application Support/$APP_ID"; }

find_existing() {
	local d
	for d in /Applications "$HOME/Applications"; do
		if [ -d "$d/$APP_ID.app" ]; then
			printf '%s\n' "$d"
			return 0
		fi
	done
	return 1
}

api_get() {
	local url="$1" dest="$2" token="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
	set -- -fsSL -A "$UA" -H "Accept: application/vnd.github+json" -o "$dest" "$url"
	if [ -n "$token" ]; then
		set -- -fsSL -A "$UA" -H "Accept: application/vnd.github+json" -H "Authorization: Bearer $token" -o "$dest" "$url"
	fi
	curl "$@"
}

api_path() {
	local url="$1"
	printf '%s' "${url#https://api.github.com/}"
}

have_python3() {
	command -v python3 >/dev/null 2>&1 || return 1
	# 未安装命令行工具时，/usr/bin/python3 只是会弹窗的占位程序。
	if [ "$(command -v python3)" = /usr/bin/python3 ] && ! xcode-select -p >/dev/null 2>&1; then
		return 1
	fi
}

# Parse a GitHub release JSON. Prints: tag, download URL, digest.
parse_asset() {
	local json="$1" want="$2"
	if have_python3; then
		python3 -c '
import json,sys
want=sys.argv[1]
d=json.load(open(sys.argv[2]))
tag=d.get("tag_name") or ""
for a in d.get("assets") or []:
    if a.get("name")==want:
        print(tag)
        print(a.get("browser_download_url") or "")
        print(a.get("digest") or "")
        break
else:
    sys.exit(2)
' "$want" "$json"
	elif command -v jq >/dev/null 2>&1; then
		jq -r --arg n "$want" '
			.tag_name,
			(.assets[] | select(.name==$n) | .browser_download_url),
			(.assets[] | select(.name==$n) | .digest // "")
		' "$json"
	elif perl -MJSON::PP -e1 >/dev/null 2>&1; then
		perl -MJSON::PP -e '
my ($want, $file) = @ARGV;
open my $fh, "<", $file or exit 2;
local $/;
my $d = decode_json(<$fh>);
for my $a (@{$d->{assets} || []}) {
    if (($a->{name} || "") eq $want) {
        print $d->{tag_name} || "", "\n", $a->{browser_download_url} || "", "\n", $a->{digest} || "", "\n";
        exit 0;
    }
}
exit 2;
' "$want" "$json"
	else
		die "需要 python3、jq 或 perl 来解析 GitHub API 返回的 JSON"
	fi
}

fetch_release() {
	local tag="${1-}" url json want out
	want="${APP_ID}-darwin-${ARCH}.zip"
	json=$(mktemp)
	if [ -z "$tag" ] || [ "$tag" = latest ]; then
		url="https://api.github.com/repos/${REPO}/releases/latest"
	else
		case "$tag" in
		v*) ;;
		*) tag="v$tag" ;;
		esac
		url="https://api.github.com/repos/${REPO}/releases/tags/${tag}"
	fi
	# API is always direct so the digest cannot be spoofed by a download mirror.
	if ! api_get "$url" "$json"; then
		if command -v gh >/dev/null 2>&1 && gh api "$(api_path "$url")" >"$json"; then
			:
		else
			rm -f "$json"
			die "无法获取版本信息：$url
若遇到 GitHub API 限流，可设置 GH_TOKEN 后重试。"
		fi
	fi
	if ! out=$(parse_asset "$json" "$want"); then
		rm -f "$json"
		die "该版本没有资源：$want"
	fi
	rm -f "$json"
	printf '%s\n' "$out"
}

normalize_mirror() {
	local p="$1"
	p="${p#"${p%%[![:space:]]*}"}"
	p="${p%"${p##*[![:space:]]}"}"
	case "$p" in
	"" | */ | *[?=]) ;;
	*) p="$p/" ;;
	esac
	printf '%s' "$p"
}

mirror_url() {
	local url="$1"
	if [ -z "$MIRROR" ]; then
		printf '%s' "$url"
	else
		printf '%s%s' "$MIRROR" "$url"
	fi
}

ask_mirror() {
	MIRROR=
	info ""
	if yesno "是否使用 GitHub 加速镜像？" n; then
		info "请输入镜像前缀，将加在原 GitHub 下载地址前面。"
		info "例如：https://ghfast.top/"
		info "（API 仍直连 GitHub，用于获取 SHA256。）"
		MIRROR=$(normalize_mirror "$(ask "镜像前缀")")
		[ -n "$MIRROR" ] || die "未输入镜像前缀"
	fi
}

sha256_file() {
	if command -v shasum >/dev/null 2>&1; then
		shasum -a 256 "$1" | awk '{print $1}'
	else
		sha256sum "$1" | awk '{print $1}'
	fi
}

do_install() {
	local existing tag_in tag url digest dir app do_link
	local zip sha_got sha_want line

	existing=$(find_existing || true)
	if [ -n "$existing" ]; then
		info ""
		info "检测到已安装：$existing/$APP_ID.app"
		info "继续将进行重装 / 修复（程序升级请使用应用内自更新）。"
	fi

	need_cmd curl
	need_cmd ditto

	info ""
	info "正在获取最新版本…"
	line=$(fetch_release latest)
	tag=$(printf '%s\n' "$line" | sed -n '1p')
	url=$(printf '%s\n' "$line" | sed -n '2p')
	digest=$(printf '%s\n' "$line" | sed -n '3p')

	tag_in=$(ask "要安装的版本（回车使用最新版）" "$tag")
	if [ "$tag_in" != "$tag" ]; then
		line=$(fetch_release "$tag_in")
		tag=$(printf '%s\n' "$line" | sed -n '1p')
		url=$(printf '%s\n' "$line" | sed -n '2p')
		digest=$(printf '%s\n' "$line" | sed -n '3p')
	fi
	[ -n "$url" ] || die "未找到下载地址"
	[ -n "$digest" ] || die "该资源没有公布 SHA256（GitHub API digest 为空），已中止"

	dir=$(expand_path "$(ask "安装目录" "${existing:-$(default_dir)}")")
	app="$dir/$APP_ID.app"
	case "$dir/" in
	"$HOME/Desktop/"* | "$HOME/Downloads/"* | "$HOME/Documents/"*)
		info "警告：$dir 受系统隐私保护，程序自更新可能无法替换应用。建议安装到 /Applications。"
		if ! yesno "仍要使用该目录？" n; then
			return 0
		fi
		;;
	esac

	SUDO=
	if [ -d "$dir" ]; then
		[ -w "$dir" ] || SUDO=sudo
	else
		local parent=$dir
		while [ ! -d "$parent" ]; do
			parent=$(dirname "$parent")
		done
		[ -w "$parent" ] || SUDO=sudo
	fi
	if [ -n "$SUDO" ]; then
		need_cmd sudo
		info "$dir 需要管理员权限写入，将使用 sudo。"
	fi

	do_link=n
	if yesno "在 /usr/local/bin 创建命令行软链接 ${LINK_NAME}？" n; then
		do_link=y
	fi

	ask_mirror
	url=$(mirror_url "$url")

	info ""
	info "即将执行："
	info "  程序：    $APP_TITLE ($tag, darwin-$ARCH)"
	info "  安装到：  $app"
	info "  下载：    $url"
	info "  校验：    $digest"
	if [ -n "$MIRROR" ]; then
		info "  镜像：    $MIRROR"
	fi
	info "  将创建："
	info "    $app"
	if [ "$do_link" = y ]; then
		info "    /usr/local/bin/$LINK_NAME -> $app/Contents/MacOS/$APP_ID"
	fi
	if [ -n "$SUDO" ] || { [ "$do_link" = y ] && [ ! -w /usr/local/bin ]; }; then
		info "  需要 sudo：是"
	else
		info "  需要 sudo：无"
	fi
	info "  数据目录 $(data_dir) 不会被改动。"
	if ! yesno "确认开始？" y; then
		info "已取消。"
		return 0
	fi

	if pgrep -x "$APP_ID" >/dev/null 2>&1; then
		die "$APP_TITLE 正在运行，请先退出程序后重试。"
	fi

	TMP=$(mktemp -d)
	zip="$TMP/${APP_ID}-darwin-${ARCH}.zip"
	info "正在下载…"
	curl -fL -A "$UA" --retry 3 --progress-bar -o "$zip" "$url" || die "下载失败：$url"

	sha_want=${digest#sha256:}
	sha_want=$(printf '%s' "$sha_want" | tr '[:upper:]' '[:lower:]')
	[ -n "$sha_want" ] || die "无法解析 SHA256：$digest"
	sha_got=$(sha256_file "$zip")
	if [ "$sha_got" != "$sha_want" ]; then
		die "SHA256 校验失败，已中止。
  期望：$sha_want
  实际：$sha_got"
	fi
	info "SHA256 校验通过。"

	ditto -x -k "$zip" "$TMP/extract"
	if [ ! -d "$TMP/extract/$APP_ID.app" ]; then
		die "压缩包中未找到 $APP_ID.app"
	fi

	check_macos_version "$TMP/extract/$APP_ID.app"

	$SUDO mkdir -p "$dir"
	$SUDO rm -rf "$app" "$app.bak"
	$SUDO mv "$TMP/extract/$APP_ID.app" "$app"
	$SUDO xattr -dr com.apple.quarantine "$app" 2>/dev/null || true

	if [ "$do_link" = y ]; then
		if [ -d /usr/local/bin ] && [ -w /usr/local/bin ]; then
			ln -sfn "$app/Contents/MacOS/$APP_ID" "/usr/local/bin/$LINK_NAME"
		else
			sudo mkdir -p /usr/local/bin
			sudo ln -sfn "$app/Contents/MacOS/$APP_ID" "/usr/local/bin/$LINK_NAME"
		fi
	fi

	rm -rf "$TMP"
	TMP=
	info ""
	info "安装完成：$app"
	if yesno "现在启动 $APP_TITLE？" n; then
		open "$app"
		info "已启动。"
	fi
}

do_uninstall() {
	local dir data
	dir=$(find_existing || true)
	if [ -z "$dir" ]; then
		dir=$(expand_path "$(ask "程序所在目录" "$(default_dir)")")
	fi

	info ""
	info "即将删除："
	if [ -d "$dir/$APP_ID.app" ]; then
		info "  $dir/$APP_ID.app"
	else
		info "  未找到程序（$dir/$APP_ID.app）"
	fi
	[ -e "$dir/$APP_ID.app.bak" ] && info "  $dir/$APP_ID.app.bak"
	if [ -L "/usr/local/bin/$LINK_NAME" ]; then
		info "  /usr/local/bin/$LINK_NAME"
	fi
	if ! yesno "确认卸载程序文件？（不会默认删除数据目录）" y; then
		info "已取消。"
		return 0
	fi

	if pgrep -x "$APP_ID" >/dev/null 2>&1; then
		die "$APP_TITLE 正在运行，请先退出程序后重试。"
	fi

	SUDO=
	if [ -d "$dir" ] && [ ! -w "$dir" ]; then
		SUDO=sudo
	fi
	$SUDO rm -rf "$dir/$APP_ID.app" "$dir/$APP_ID.app.bak"
	if [ -L "/usr/local/bin/$LINK_NAME" ]; then
		if [ -w /usr/local/bin ]; then
			rm -f "/usr/local/bin/$LINK_NAME"
		else
			sudo rm -f "/usr/local/bin/$LINK_NAME"
		fi
	fi

	data=$(data_dir)
	if [ "$dir" != /Applications ] && [ -d "$dir/data" ]; then
		info "数据目录：$dir/data"
		if yesno "是否同时删除数据目录？（默认保留）" n; then
			$SUDO rm -rf "$dir/data"
			info "已删除数据目录。"
		else
			info "已保留数据目录。"
		fi
	elif [ -d "$data" ]; then
		info "数据目录：$data"
		if yesno "是否同时删除数据目录？（默认保留）" n; then
			rm -rf "$data"
			info "已删除数据目录。"
		else
			info "已保留数据目录。"
		fi
	fi
	info "卸载完成。"
}

main_menu() {
	local c existing
	existing=$(find_existing || true)
	info ""
	info "已选择：$APP_TITLE"
	if [ -n "$existing" ]; then
		info "已安装：$existing/$APP_ID.app"
	fi
	info "  1) 安装"
	info "  2) 卸载"
	info "  3) 退出"
	info "（程序升级请使用应用内自更新。）"
	while :; do
		c=$(choose "请输入序号")
		case "$c" in
		1) do_install; return ;;
		2) do_uninstall; return ;;
		3) info "已退出。"; return ;;
		*) printf '请输入 1-3\n' >"$TTY" ;;
		esac
	done
}

main() {
	if [ "$(uname -s)" != Darwin ]; then
		die "请在 macOS 上运行此脚本。Linux 请使用：curl -fsSL https://gui-for-cores.github.io/install.sh | bash"
	fi
	if [ ! -r "$TTY" ]; then
		die "需要交互式终端。请在终端中运行，或使用：curl -fsSL https://gui-for-cores.github.io/install-macos.sh | bash"
	fi
	detect_arch
	detect_os
	info "GUI.for.Cores 安装脚本"
	info "检测结果：架构=$ARCH    系统=macOS ${OS_VERSION:-未知}"
	select_app
	main_menu
}

main "$@"
