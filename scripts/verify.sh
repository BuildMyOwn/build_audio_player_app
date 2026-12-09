#!/bin/bash
# 一次跑完全部包级测试，再生成并构建 App。
# 用法：./scripts/verify.sh
set -uo pipefail

cd "$(dirname "$0")/.."

status=0

for package in Packages/*/; do
  name="$(basename "$package")"
  printf '\n===== %s =====\n' "$name"
  if ! (cd "$package" && swift test 2>&1 | tail -3); then
    status=1
  fi
done

printf '\n===== xcodegen =====\n'
if ! xcodegen generate; then
  status=1
fi

printf '\n===== iOS 模拟器构建 =====\n'
if ! xcodebuild -project AudioPlayerApp.xcodeproj -scheme AudioPlayerApp \
  -destination 'generic/platform=iOS Simulator' \
  -configuration Debug CODE_SIGNING_ALLOWED=NO build 2>&1 | tail -5; then
  status=1
fi

printf '\n===== 结果 =====\n'
if [ "$status" -eq 0 ]; then
  echo "全部通过"
else
  echo "有失败项，见上面的输出"
fi
exit "$status"
