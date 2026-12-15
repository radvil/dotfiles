#!/usr/bin/env bash

function __info() {
    printf "\e[34m[INFO]\e[0m %s\n" "$1"
}

function __success() {
    printf "\e[32m[SUCCESS]\e[0m %s\n" "$1"
}

__manual_install_yazi() {
    local app_name="yazi"
    local repo="sxyazi/$app_name"
    local arch target
    case "$(uname -m)" in
    x86_64)
        arch="x86_64"
        target="x86_64-unknown-linux-musl"
        ;;
    aarch64 | arm64)
        arch="aarch64"
        target="aarch64-unknown-linux-musl"
        ;;
    *)
        __info "Unsupported architecture: $(uname -m) - install $app_name via your package manager"
        return 0
        ;;
    esac

    for cmd in curl unzip; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            echo "Error: '$cmd' is required to install $app_name." >&2
            return 1
        fi
    done

    local tag download_url
    tag="$(
        curl -fsSL "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null |
            grep -m 1 '"tag_name":' |
            sed -E 's/.*"tag_name": *"([^"]+)".*/\1/'
    )"

    local asset_name="${app_name}-${target}.zip"
    if [[ -n "$tag" ]]; then
        download_url="https://github.com/$repo/releases/download/${tag}/${asset_name}"
    else
        tag="latest"
        download_url="https://github.com/$repo/releases/latest/download/${asset_name}"
    fi
    if command -v "$app_name" >/dev/null 2>&1; then
        __info "$app_name already installed ($(command -v "$app_name")). Skipping..."
        return 0
    fi

    __info "Installing $app_name ($tag, $arch)..."

    local install_dir="$HOME/.local/bin"
    local tmp_dir
    tmp_dir="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap 'rm -rf "$tmp_dir"' RETURN

    local archive="$tmp_dir/yazi.zip"
    local extracted_dir="$tmp_dir/${app_name}-${target}"
    mkdir -p "$install_dir"
    curl -fsSL "$download_url" -o "$archive"
    unzip -qo "$archive" -d "$tmp_dir"
    install -m 0755 "$extracted_dir/$app_name" "$install_dir/$app_name"
    # Yazi's release zip also bundles the `ya` CLI helper for plugins/packages
    if [[ -f "$extracted_dir/ya" ]]; then
        install -m 0755 "$extracted_dir/ya" "$install_dir/ya"
    fi
    __success "$app_name ($tag) installed to $install_dir/$app_name."
}

__install_yazi() {
    app_name="yazi"
    if command -v "$app_name" >/dev/null 2>&1; then
        __info "$app_name already installed ($(command -v "$app_name")). Skipping..."
        return 0
    fi
    if command -v dnf >/dev/null 2>&1; then
        __info "Checking if '$app_name' is available in DNF repositories..."
        if dnf -q repoquery "$app_name" 2>/dev/null | grep -q .; then
            __info "Found '$app_name' in DNF repo. Installing via dnf..."
            sudo dnf install -y "$app_name"
            __success "$app_name installed successfully via dnf."
            return 0
        fi
        __info "'$app_name' not found in DNF repos. Falling back to manual install..."
    fi
    __manual_install_yazi
}

__install_yazi

unset __info
unset __success
unset __manual_install_yazi
unset __install_yazi
