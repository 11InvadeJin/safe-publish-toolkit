# safe-publish-toolkit

发布到 GitHub 前的**安全护栏三件套** — 纯 bash,macOS 自带 bash 3.2 兼容,零依赖。

## 它解决什么

每次 `git push` 都担心泄漏 API key / 邮箱 / 私有 IP?这个工具集把"发布前安全检查"做成**可复用、可自动化、可拦截**的三件套。

## 三个工具(按使用顺序)

| 工具 | 用途 | 何时跑 |
|------|------|--------|
| `bin/safe_init.sh <dir>` | 给新项目一键配全套护栏(.gitignore + .env.example + .gitleaks.toml + SECURITY.md + pre-commit 钩子) | 开新项目时跑一次 |
| `bin/install-pre-commit-guard.sh install <dir>` | 给已存在的 git repo 装/卸 pre-commit 钩子 | 每个项目装一次 |
| `bin/clean_for_publish.sh <dir>` | 扫 5 类敏感信息(API key / 凭证前缀 / 个人路径 / 邮箱手机 / 私有 IP) | 发布前最后一道闸 |

## 安装

```bash
git clone https://github.com/11InvadeJin/safe-publish-toolkit.git
cd safe-publish-toolkit
chmod +x bin/*.sh
sudo cp bin/*.sh /usr/local/bin/   # 或 cp ~/bin/
```

## 5 类扫描规则(覆盖 80% 常见泄漏)

| 级别 | 类别 | 例子 |
|------|------|------|
| 🔴 必死 | 通用密钥 | 任何形如 `<NAME>=<value>` 的赋值,且 NAME 含"key/token/secret/通行码"等 |
| 🔴 必死 | 高置信凭证前缀 | `sk-...`, `gho_...`, `ghp_...`, `AKIA...`, `AIza...` |
| 🟡 要改 | 个人绝对路径 | `<your-home>/...`, `<linux-home>/...`, `C:\Users\<your-name>\...` |
| 🟡 要改 | 邮箱 + 手机 | `<your-email>@<provider>`, `1xxxxxxxxxx`(占位符会被抓) |
| 🟡 要改 | 私有 IP | `192.168.x.x`, `10.x.x.x`, `172.16-31.x.x` |

## 退出码(可接 CI)

| 码 | 含义 |
|---|---|
| 0 | 干净,可以推 |
| 1 | 🔴 必死级命中 — 阻断 commit / push |
| 2 | 🟡 要改级命中 — 警告,不阻断 |
| 3 | 用法错误 |

## 可选:加 gitleaks / trufflehog 双重扫描

```bash
brew install gitleaks trufflehog
./bin/clean_for_publish.sh -g -t <项目目录>
```

## 为什么不直接 push 还要扫描?

`.gitignore` 排除的是 **git 跟踪**,而 `clean_for_publish.sh` 扫的是 **文件系统**。
即使你 `git add` 没加 `.env`,本地文件还在,被有意/无意扫描会暴露。
这个工具是最后一道**人工 + 自动** 双保险。

## 兼容

- macOS 自带 bash 3.2 ✅
- Linux bash 4+ ✅
- Windows WSL ✅(Windows 原生 cmd 不支持,需 WSL 或 Git Bash)

## License

MIT
