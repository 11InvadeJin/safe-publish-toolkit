#!/usr/bin/env bash
# install-pre-commit-guard.sh — 在 git repo 一键装/卸 pre-commit 钩子
# 钩子会调 ~/bin/clean_for_publish.sh 扫 staging 区,有 🔴 必死级命中就拦 commit
# 兼容 macOS bash 3.2

set -u

VERSION="1.0.0"
PROG=$(basename "$0")
GUARD="$HOME/bin/clean_for_publish.sh"
HOOK_MARKER="# >>> clean-for-publish guard >>>"
HOOK_END="# <<< clean-for-publish guard <<<"

# ---------- 用法 ----------
usage() {
cat <<EOF
$PROG v$VERSION — 给 git repo 装 pre-commit 钩子(自动跑敏感信息扫描)

用法:
  $PROG install   [目录]   # 装钩子(默认当前目录)
  $PROG uninstall [目录]   # 卸钩子
  $PROG status    [目录]   # 看钩子状态
  $PROG -h | --help        # 帮助
  $PROG -V | --version     # 版本

工作原理:
  - 装完后,git commit 会先跑 clean_for_publish.sh 扫 staging 区
  - 有 🔴 必死级命中(API key / token / 凭证前缀)= exit 1,commit 被拦
  - 有 🟡 要改级命中 = 警告但不拦(让你自己决定)
  - 干净 = 正常 commit

示例:
  $PROG install ~/workspace/pdf-repair-ocr
  $PROG status .
  $PROG uninstall ~/workspace/pdf-repair-ocr
EOF
}

# ---------- 解析 ----------
ACTION=""
TARGET="."

while [ $# -gt 0 ]; do
  case "$1" in
    install|uninstall|status) ACTION="$1"; shift ;;
    -h|--help) usage; exit 0 ;;
    -V|--version) echo "$PROG v$VERSION"; exit 0 ;;
    -*) echo "未知选项:$1" >&2; usage; exit 2 ;;
    *) TARGET="$1"; shift ;;
  esac
done

if [ -z "$ACTION" ]; then
  echo "错误:必须指定 install / uninstall / status" >&2
  usage
  exit 2
fi

# ---------- 检查目标 ----------
if [ ! -d "$TARGET" ]; then
  echo "错误:目录不存在:$TARGET" >&2
  exit 2
fi
TARGET=$(cd "$TARGET" && printf '%s' "$PWD")

GIT_DIR="$TARGET/.git"
HOOK_FILE="$GIT_DIR/hooks/pre-commit"

if [ ! -d "$GIT_DIR" ]; then
  echo "错误:$TARGET 不是 git 仓库(没有 .git/)" >&2
  echo "   先 cd 进去跑 'git init'" >&2
  exit 2
fi

# ---------- 检查守卫脚本 ----------
if [ ! -x "$GUARD" ]; then
  echo "错误:守卫脚本不存在或不可执行:$GUARD" >&2
  echo "   确认 ~/bin/clean_for_publish.sh 存在且 chmod +x" >&2
  exit 2
fi

# ---------- 钩子模板 ----------
HOOK_CONTENT="$HOOK_MARKER
# 自动注入:clean_for_publish 守卫
# 任何 git commit 会先跑敏感信息扫描
GUARD_OUTPUT=\$(\"$GUARD\" \"\$REPO_ROOT\" 2>&1)
GUARD_RC=\$?
echo \"\$GUARD_OUTPUT\"
if [ \$GUARD_RC -eq 1 ]; then
  echo \"❌ 守卫拦截:有 🔴 必死级命中,commit 已阻止\"
  echo \"   修复后重试,或用 git commit --no-verify 绕过(不推荐)\"
  exit 1
elif [ \$GUARD_RC -eq 2 ]; then
  echo \"⚠️  守卫警告:有 🟡 要改级命中,建议修一下再 commit\"
  echo \"   (不阻塞 commit)\"
fi
# 用 REPO_ROOT 替换为 git 顶层目录
REPO_ROOT=\$(git rev-parse --show-toplevel)
$HOOK_END"

# ---------- install ----------
do_install() {
  mkdir -p "$GIT_DIR/hooks"

  if [ -f "$HOOK_FILE" ] && grep -q "$HOOK_MARKER" "$HOOK_FILE"; then
    echo "ℹ️  钩子已存在,跳过(用 uninstall 先卸)"
    return 0
  fi

  if [ -f "$HOOK_FILE" ]; then
    # 现有钩子,先备份
    cp "$HOOK_FILE" "$HOOK_FILE.bak.$(date +%Y%m%d%H%M%S)"
    echo "📦 已备份旧钩子:$HOOK_FILE.bak.<timestamp>"
    # 追加守卫到末尾
    cat >> "$HOOK_FILE" << EOF

$HOOK_MARKER
# 自动注入:clean_for_publish 守卫
REPO_ROOT=\$(git rev-parse --show-toplevel)
GUARD_OUTPUT=\$("$GUARD" "\$REPO_ROOT" 2>&1)
GUARD_RC=\$?
echo "\$GUARD_OUTPUT"
if [ \$GUARD_RC -eq 1 ]; then
  echo "❌ 守卫拦截:有 🔴 必死级命中,commit 已阻止"
  echo "   修复后重试,或用 git commit --no-verify 绕过(不推荐)"
  exit 1
elif [ \$GUARD_RC -eq 2 ]; then
  echo "⚠️  守卫警告:有 🟡 要改级命中,建议修一下再 commit"
fi
$HOOK_END
EOF
  else
    # 没现有钩子,新建
    cat > "$HOOK_FILE" << EOF
#!/usr/bin/env bash
# pre-commit hook — 注入 clean_for_publish 守卫
$HOOK_MARKER
REPO_ROOT=\$(git rev-parse --show-toplevel)
GUARD_OUTPUT=\$("$GUARD" "\$REPO_ROOT" 2>&1)
GUARD_RC=\$?
echo "\$GUARD_OUTPUT"
if [ \$GUARD_RC -eq 1 ]; then
  echo "❌ 守卫拦截:有 🔴 必死级命中,commit 已阻止"
  echo "   修复后重试,或用 git commit --no-verify 绕过(不推荐)"
  exit 1
elif [ \$GUARD_RC -eq 2 ]; then
  echo "⚠️  守卫警告:有 🟡 要改级命中,建议修一下再 commit"
fi
$HOOK_END
EOF
    chmod +x "$HOOK_FILE"
  fi

  echo "✅ 钩子已装:$HOOK_FILE"
  echo ""
  echo "现在 git commit 会先自动跑敏感信息扫描"
  echo "绕过(紧急):git commit --no-verify"
  echo "卸钩子:$PROG uninstall $TARGET"
}

# ---------- uninstall ----------
do_uninstall() {
  if [ ! -f "$HOOK_FILE" ]; then
    echo "ℹ️  没有钩子,无需卸"
    return 0
  fi

  if ! grep -q "$HOOK_MARKER" "$HOOK_FILE"; then
    echo "ℹ️  钩子不是本工具装的,不处理"
    return 0
  fi

  # 用 sed 删除 marker 之间的所有行(包括前后空行)
  # macOS 兼容:sed -i ''
  sed -i '' "/$HOOK_MARKER/,/$HOOK_END/d" "$HOOK_FILE"

  # 如果卸完钩子空了(只剩 shebang 或注释),删除文件
  if [ ! -s "$HOOK_FILE" ] || [ "$(grep -cv '^#' "$HOOK_FILE" | tr -d ' ')" = "0" ]; then
    rm "$HOOK_FILE"
    echo "🗑️  钩子已卸(且文件已删除)"
  else
    echo "🗑️  守卫块已从钩子中移除"
  fi
}

# ---------- status ----------
do_status() {
  if [ ! -f "$HOOK_FILE" ]; then
    echo "❌ 未装钩子"
    echo "   装:$PROG install $TARGET"
    return 0
  fi

  if grep -q "$HOOK_MARKER" "$HOOK_FILE"; then
    echo "✅ 已装守卫钩子"
    echo "   钩子位置:$HOOK_FILE"
    echo "   卸:$PROG uninstall $TARGET"
  else
    echo "ℹ️  钩子存在,但不是本工具装的"
    echo "   钩子位置:$HOOK_FILE"
  fi
}

# ---------- 分派 ----------
case "$ACTION" in
  install)   do_install ;;
  uninstall) do_uninstall ;;
  status)    do_status ;;
esac
