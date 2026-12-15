#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

LIST_FILE="casks.txt"
CASKS_DIR="Casks"
PROXY_PREFIX="https://gh-proxy.org/"
RAW_BASE="${PROXY_PREFIX}https://raw.githubusercontent.com/Homebrew/homebrew-cask/HEAD/Casks"

if [[ ! -f "$LIST_FILE" ]]; then
  echo "❌ 找不到列表文件: $LIST_FILE"
  exit 1
fi

mkdir -p "$CASKS_DIR"

# 读取有效软件名列表
pkgs=()
while IFS= read -r line || [[ -n "$line" ]]; do
  pkg="$(echo "$line" | sed 's/#.*//' | xargs)"
  [[ -z "$pkg" ]] && continue
  pkgs+=("$pkg")
done < "$LIST_FILE"

# 清理已从 casks.txt 中移除的旧 .rb 文件
for existing_file in "$CASKS_DIR"/*.rb; do
  [[ -e "$existing_file" ]] || continue
  base_name="$(basename "$existing_file" .rb)"
  keep=0
  for p in "${pkgs[@]}"; do
    if [[ "$p" == "$base_name" ]]; then
      keep=1
      break
    fi
  done
  if [[ $keep -eq 0 ]]; then
    echo "🗑️  移除已不在列表中的 Cask: $base_name"
    rm -f "$existing_file"
  fi
done

# 逐个拉取并重写下载链接
updated_count=0
failed_list=()

for pkg in "${pkgs[@]}"; do
  first_char="${pkg:0:1}"
  tmp_file="$(mktemp)"

  if curl -fsSL "${RAW_BASE}/${first_char}/${pkg}.rb" -o "$tmp_file" 2>/dev/null || \
     curl -fsSL "${RAW_BASE}/${pkg}.rb" -o "$tmp_file" 2>/dev/null; then

    sed -E \
      -e "s|https://github.com/|${PROXY_PREFIX}https://github.com/|g" \
      -e "s|https://objects.githubusercontent.com/|${PROXY_PREFIX}https://objects.githubusercontent.com/|g" \
      -e "s|https://raw.githubusercontent.com/|${PROXY_PREFIX}https://raw.githubusercontent.com/|g" \
      "$tmp_file" > "${CASKS_DIR}/${pkg}.rb"

    rm -f "$tmp_file"
    echo "✅ 已同步: $pkg"
    updated_count=$((updated_count + 1))
  else
    rm -f "$tmp_file"
    echo "⚠️  拉取失败（可能不在官方主仓库或名称有误）: $pkg"
    failed_list+=("$pkg")
  fi
done

echo "----------------------------------------"
echo "同步完成：成功 ${updated_count} 个，失败 ${#failed_list[@]} 个"
if [[ ${#failed_list[@]} -gt 0 ]]; then
  echo "失败列表: ${failed_list[*]}"
fi