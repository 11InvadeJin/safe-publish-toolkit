#!/usr/bin/env bash
# safe_init.sh — 一键给新项目配全套发布安全护栏
# 兼容 macOS bash 3.2
#
# 它会做这些事(全 idempotent,已存在不破坏):
#   1. .gitignore      (排除敏感文件 + 常见二进制)
#   2. .env.example    (只放 key 名,不放值)
#   3. .gitleaks.toml  (本地扫描配置)
#   4. SECURITY.md     (漏洞报告指南,社区 best practice)
#   5. pre-commit 钩子 (调 install-pre-commit-guard.sh)
#   6. 最后跑一次 clean_for_publish.sh 给你看初始状态

set -u

VERSION="1.0.0"
PROG=$(basename "$0")
GUARD="$HOME/bin/clean_for_publish.sh"
INSTALLER="$HOME/bin/install-pre-commit-guard.sh"

# ---------- 颜色 ----------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  RED='\033[0;31m'; YEL='\033[0;33m'; GRN='\033[0;32m'; CYN='\033[0;36m'; NC='\033[0m'
else
  RED=''; YEL=''; GRN=''; CYN=''; NC=''
fi

# ---------- 用法 ----------
usage() {
cat <<EOF
$PROG v$VERSION — 一键给新项目配发布安全护栏

用法:
  $PROG [目录]              # 配护栏(默认当前目录)
  $PROG -h | --help         # 帮助
  $PROG -V | --version      # 版本

它会创建/更新:
  - .gitignore      (排除 .env / venv / output 等)
  - .env.example    (只放 key 名,不放值)
  - .gitleaks.toml  (本地扫描配置)
  - SECURITY.md     (漏洞报告指南)
  - .git/hooks/pre-commit (调 clean_for_publish.sh)

已存在的文件不会被覆盖(会提示)。

示例:
  $PROG                           # 当前目录
  $PROG ~/workspace/new-project   # 指定目录
EOF
}

# ---------- 解析 ----------
TARGET="."
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -V|--version) echo "$PROG v$VERSION"; exit 0 ;;
    -*) echo "未知选项:$1" >&2; usage; exit 2 ;;
    *) TARGET="$1"; shift ;;
  esac
done

# ---------- 检查目标 ----------
if [ ! -d "$TARGET" ]; then
  echo -e "${RED}错误:目录不存在:$TARGET${NC}" >&2
  exit 2
fi
TARGET=$(cd "$TARGET" && printf '%s' "$PWD")

# 检查是否在 git repo 里
if [ ! -d "$TARGET/.git" ]; then
  echo -e "${YEL}⚠️  $TARGET 不是 git 仓库${NC}"
  echo -n "要在这里 git init 吗?[y/N] "
  read -r ans
  case "$ans" in
    [yY]|[yY][eE][sS])
      cd "$TARGET" && git init -q
      echo -e "${GRN}✓ 已 git init${NC}"
      ;;
    *)
      echo "已退出(没 git init,后续钩子不会装)"
      GIT_AFTER=0
      ;;
  esac
fi
GIT_AFTER=1

echo ""
echo -e "${CYN}目标目录:${NC} $TARGET"
echo ""

# ---------- 工具函数 ----------
write_or_skip() {
  local filepath="$1" content="$2" desc="$3"
  if [ -f "$filepath" ]; then
    echo -e "${YEL}⏭  跳过 $desc(已存在:$filepath)${NC}"
    return 1
  fi
  printf '%s\n' "$content" > "$filepath"
  echo -e "${GRN}✓ 创建 $desc:$filepath${NC}"
  return 0
}

# ---------- 1. .gitignore ----------
write_or_skip "$TARGET/.gitignore" '# --- 安全护栏(safe_init.sh 生成) ---
# 敏感信息
.env
.env.local
.env.*.local
*.pem
*.key
*.crt
*.p12
credentials/
config/local.json

# Python
__pycache__/
*.py[cod]
*.egg-info/
venv/
.venv/
.pytest_cache/
.mypy_cache/
.ipynb_checkpoints/

# Node
node_modules/
.next/
dist/
build/

# 输出 / 临时
output/
tmp/
*.log
*.tmp

# 系统
.DS_Store
Thumbs.db
.idea/
.vscode/

# 数据/模型
*.parquet
*.h5
*.pkl
*.onnx
' ".gitignore"

# ---------- 2. .env.example ----------
write_or_skip "$TARGET/.env.example" '# .env.example — 列项目需要的环境变量,**不放任何值**
# 复制为 .env 后填入真实值,.env 已在 .gitignore 里,不会入库

# 示例(按项目实际需要改):
# OPENAI_API_KEY=
# DATABASE_URL=
# GITHUB_TOKEN=
' ".env.example"

# ---------- 3. .gitleaks.toml ----------
write_or_skip "$TARGET/.gitleaks.toml" 'title = "safe_init.sh 默认配置"
[extend]
useDefault = true
' ".gitleaks.toml"

# ---------- 4. SECURITY.md ----------
write_or_skip "$TARGET/SECURITY.md" '# 安全策略

## 支持的版本

| 版本 | 支持状态 |
|------|----------|
| 最新 release | ✅ 积极维护 |
| 上一 release | ⚠️ 仅修严重漏洞 |
| 更早版本 | ❌ 不再支持 |

## 报告漏洞

**请不要在 GitHub Issues 公开报告安全漏洞。**

通过以下方式私下报告:
- 邮箱:把 <your-security-email> 替换为你的真实邮箱(用 <> 包住避免被守卫误报)
- 或用 GitHub Security Advisories:本仓库 → Security → Advisories → New draft

报告内容请包含:
1. 漏洞描述与影响范围
2. 复现步骤
3. 潜在修复建议
4. 你的联系方式(可选)

我们会在 48 小时内确认收到,90 天内公开致谢(经你同意)。
' "SECURITY.md"

# ---------- 5. pre-commit 钩子 ----------
if [ -d "$TARGET/.git" ] && [ -x "$INSTALLER" ]; then
  echo ""
  if "$INSTALLER" status "$TARGET" 2>&1 | grep -q "已装守卫钩子"; then
    echo -e "${YEL}⏭  跳过 pre-commit 钩子(已装)${NC}"
  else
    "$INSTALLER" install "$TARGET"
  fi
else
  echo ""
  echo -e "${YEL}⏭  跳过 pre-commit 钩子(没 .git/ 或安装器不存在)${NC}"
fi

# ---------- 6. 最后跑一次扫描 ----------
echo ""
echo -e "${CYN}==================== 初始扫描 ====================${NC}"
if [ -x "$GUARD" ]; then
  "$GUARD" "$TARGET"
  GUARD_RC=$?
  echo ""
  if [ "$GUARD_RC" = 0 ]; then
    echo -e "${GRN}✅ 护栏装完,初始扫描干净${NC}"
  elif [ "$GUARD_RC" = 1 ]; then
    echo -e "${RED}⚠️  护栏装完,但初始扫描发现 🔴 必死级命中 — 立即处理再 commit${NC}"
  else
    echo -e "${YEL}⚠️  护栏装完,初始扫描有 🟡 要改级命中 — 建议处理${NC}"
  fi
else
  echo -e "${YEL}守卫脚本不存在:$GUARD,跳过初始扫描${NC}"
fi

# ---------- 总结 ----------
echo ""
echo -e "${CYN}==================== 总结 ====================${NC}"
echo -e "已就位护栏:"
[ -f "$TARGET/.gitignore" ]      && echo "  ✓ .gitignore"
[ -f "$TARGET/.env.example" ]    && echo "  ✓ .env.example"
[ -f "$TARGET/.gitleaks.toml" ]  && echo "  ✓ .gitleaks.toml"
[ -f "$TARGET/SECURITY.md" ]     && echo "  ✓ SECURITY.md"
[ -f "$TARGET/.git/hooks/pre-commit" ] && echo "  ✓ pre-commit 钩子"
echo ""
echo -e "下一步:"
echo "  1. 编辑 .env.example 列出项目真实需要的环境变量"
echo "  2. 复制 .env.example 为 .env 并填值(.env 不会被 git 跟踪)"
echo "  3. 编辑 SECURITY.md 替换 <your-security-email>"
echo "  4. 第一次 git commit,守卫会自动跑一次扫描"
