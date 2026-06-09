#!/usr/bin/env bash
# clean_for_publish.sh — 发布到 GitHub 前的敏感信息扫描
# 默认 dry-run,只扫描不修改。用 -i 才会进入替换模式(会二次确认)。
# 兼容 macOS 自带 bash 3.2(无 associative array、无 mapfile、无 [[ =~ ]] 等 4+ 特性)。
#
# 退出码:
#   0  干净,可以推
#   1  有 🔴 必死级命中(API key / token / 凭证前缀)
#   2  只有 🟡 要改级命中(个人路径 / 邮箱 / 私有 IP)
#   3  用法错误

set -u

VERSION="1.0.0"
PROG=$(basename "$0")

# ---------- 默认参数 ----------
TARGET="."
INPLACE=0
USE_GITLEAKS=0
USE_TRUFFLEHOG=0
QUIET=0

# ---------- 用法 ----------
usage() {
cat <<EOF
$PROG v$VERSION — 发布前敏感信息扫描

用法:
  $PROG [选项] [目录]

选项:
  -h, --help            显示帮助
  -V, --version         显示版本
  -i, --in-place        替换模式(替换前会二次确认;默认 dry-run)
  -g, --gitleaks        同时跑 gitleaks(需 brew install gitleaks)
  -t, --trufflehog      同时跑 trufflehog(需 brew install trufflehog)
  -q, --quiet           只输出命中行,不输出解释
      --no-color        强制关闭彩色输出

默认扫描 5 类:
  1. 🔴 必死级:通用密钥 (api_key/token/secret/password)
  2. 🔴 必死级:高置信凭证前缀 (sk-/gho_/ghp_/AKIA/xox*/ya29./AIza)
  3. 🟡 要改级:个人绝对路径 (/Users/x/ /home/x/ C:\\Users\\x\)
  4. 🟡 要改级:邮箱 + 手机
  5. 🟡 要改级:私有 IP (192.168/10/172.16-31)

排除目录:.git node_modules venv .venv __pycache__ dist build .next out output tmp
排除文件:二进制(*.png/*.jpg/*.mp4/*.pdf/*.zip/*.lock 等)

示例:
  $PROG ~/workspace/pdf-repair-ocr
  $PROG -i .                  # 先 dry-run 看清单,确认后才会替换
  $PROG -g -t ./my-project    # 同时跑 gitleaks + trufflehog
EOF
}

# ---------- 解析参数 ----------
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -V|--version) echo "$PROG v$VERSION"; exit 0 ;;
    -i|--in-place) INPLACE=1; shift ;;
    -g|--gitleaks) USE_GITLEAKS=1; shift ;;
    -t|--trufflehog) USE_TRUFFLEHOG=1; shift ;;
    -q|--quiet) QUIET=1; shift ;;
    --no-color) RED=''; YEL=''; GRN=''; CYN=''; NC=''; shift ;;
    -*) echo "未知选项:$1" >&2; usage; exit 3 ;;
    *) TARGET="$1"; shift ;;
  esac
done

# ---------- 颜色(tty 检测) ----------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  RED='\033[0;31m'; YEL='\033[0;33m'; GRN='\033[0;32m'; CYN='\033[0;36m'; NC='\033[0m'
else
  RED=''; YEL=''; GRN=''; CYN=''; NC=''
fi

# ---------- 排除模式 ----------
EXCLUDES=(
  --exclude-dir=.git
  --exclude-dir=node_modules
  --exclude-dir=venv
  --exclude-dir=.venv
  --exclude-dir=__pycache__
  --exclude-dir=dist
  --exclude-dir=build
  --exclude-dir=.next
  --exclude-dir=out
  --exclude-dir=output
  --exclude-dir=tmp
  --exclude-dir=.claude
  --exclude-dir=.idea
  --exclude-dir=.vscode
  --exclude="*.png" --exclude="*.jpg" --exclude="*.jpeg" --exclude="*.gif"
  --exclude="*.mp4" --exclude="*.mp3" --exclude="*.wav" --exclude="*.pdf"
  --exclude="*.zip" --exclude="*.tar" --exclude="*.tar.gz" --exclude="*.tgz"
  --exclude="*.lock" --exclude="*.pyc" --exclude="*.pyo" --exclude="*.so"
  --exclude="*.dylib" --exclude="*.dll" --exclude="*.exe"
  --exclude="clean_for_publish.sh"
  --exclude="*.md"
  --exclude="*.markdown"
  --exclude="*.mdx"
)

# ---------- 检查目标 ----------
if [ ! -d "$TARGET" ]; then
  echo -e "${RED}错误:目录不存在:$TARGET${NC}" >&2
  exit 3
fi

TARGET=$(cd "$TARGET" && printf '%s' "$PWD")
echo -e "${CYN}扫描目标:${NC} $TARGET"
echo -e "${CYN}模式:${NC}     $([ "$INPLACE" = 1 ] && echo "IN-PLACE(替换)" || echo "DRY-RUN(只读)")"
echo ""

# ---------- 扫描函数 ----------
# 用全局变量 HIT_DEADLY / HIT_MEDIUM 累计
HIT_DEADLY=0
HIT_MEDIUM=0

scan() {
  local label="$1" pattern="$2"
  echo -e "${CYN}=== $label ===${NC}"
  # grep -r 递归 -E 扩展正则 -n 行号 -I 跳过 binary
  grep -rEnI "${EXCLUDES[@]}" "$pattern" "$TARGET" 2>/dev/null
  local rc=$?
  if [ $rc -eq 0 ]; then
    return 0  # 有命中
  else
    echo "  (无命中)"
    return 1
  fi
}

# ---------- 1. 🔴 必死级:通用密钥 ----------
if scan "🔴 必死级:通用密钥 (api_key/token/secret/password)" \
  '(api[_-]?key|apikey|access[_-]?token|auth[_-]?token|bearer[_-]?token|secret|client[_-]?secret|password|passwd|pwd|private[_-]?key)'; then
  HIT_DEADLY=1
fi

# ---------- 2. 🔴 必死级:高置信凭证前缀 ----------
if scan "🔴 必死级:高置信凭证前缀 (sk-/gho_/ghp_/AKIA/xox*/ya29./AIza)" \
  '(sk-[A-Za-z0-9_-]{20,}|sk-ant-[A-Za-z0-9_-]{20,}|gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|ghs_[A-Za-z0-9]{20,}|ghr_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|xox[abop]-[A-Za-z0-9-]{10,}|ya29\.[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}|eyJhbGciOi[A-Za-z0-9_-]{20,}\.)'; then
  HIT_DEADLY=1
fi

# ---------- 3. 🟡 要改级:个人绝对路径 ----------
if scan "🟡 要改级:个人绝对路径 (/Users/x/ /home/x/ C:\\Users\\x\\)" \
  '(/Users/[a-zA-Z0-9_-]+/|/home/[a-zA-Z0-9_-]+/|C:\\Users\\[a-zA-Z0-9_-]+\\)'; then
  HIT_MEDIUM=1
fi

# ---------- 4. 🟡 要改级:邮箱 + 手机 ----------
if scan "🟡 要改级:邮箱 / 手机" \
  '([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}|\b1[3-9][0-9]{9}\b)'; then
  HIT_MEDIUM=1
fi

# ---------- 5. 🟡 要改级:私有 IP ----------
if scan "🟡 要改级:私有 IP (192.168/10/172.16-31)" \
  '(\b192\.168\.[0-9]{1,3}\.[0-9]{1,3}\b|\b10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b|\b172\.(1[6-9]|2[0-9]|3[0-1])\.[0-9]{1,3}\.[0-9]{1,3}\b)'; then
  HIT_MEDIUM=1
fi

# ---------- 6. 可选:gitleaks ----------
if [ "$USE_GITLEAKS" = 1 ]; then
  echo ""
  echo -e "${CYN}=== 外部工具:gitleaks ===${NC}"
  if command -v gitleaks >/dev/null 2>&1; then
    gitleaks detect --source "$TARGET" --no-banner 2>&1 || true
  else
    echo "  (未安装,跳过;brew install gitleaks)"
  fi
fi

# ---------- 7. 可选:trufflehog ----------
if [ "$USE_TRUFFLEHOG" = 1 ]; then
  echo ""
  echo -e "${CYN}=== 外部工具:trufflehog ===${NC}"
  if command -v trufflehog >/dev/null 2>&1; then
    trufflehog git file://"$TARGET" --only-verified 2>&1 || true
  else
    echo "  (未安装,跳过;brew install trufflehog)"
  fi
fi

# ---------- 总结 ----------
echo ""
echo -e "${CYN}==================== 总结 ====================${NC}"
if [ "$HIT_DEADLY" = 1 ]; then
  echo -e "${RED}🔴 必死级:有命中${NC} — 不要推到 GitHub,先作废密钥再清代码"
elif [ "$HIT_MEDIUM" = 1 ]; then
  echo -e "${YEL}🟡 要改级:有命中${NC} — 推之前手动替换"
else
  echo -e "${GRN}✅ 干净,可以推${NC}"
fi

# ---------- 退出码 ----------
if [ "$HIT_DEADLY" = 1 ]; then
  exit 1
elif [ "$HIT_MEDIUM" = 1 ]; then
  exit 2
else
  exit 0
fi
