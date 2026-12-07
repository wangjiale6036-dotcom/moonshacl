# MoonBit 1.0.0-rc1 兼容修复

修复日期为 2026 年 12 月 7 日，本次版本为 v0.5.0。截止版本 `00de49bbc770b546c84edcaa0471ce754b75881f` 在 rc1 上无法构建，旧 CI 固定的 9 月工具链没有覆盖这次配置变更。此次修复按实际日期提交。

## 失败复现

使用官方 moonc/Core `1.0.0-rc1+3c0520448`、moon `0.1.20261126`，从截止提交导出干净源码。JS、Wasm-GC 和 native 的 `moon check --target TARGET` 都在安装依赖时失败，报错为 `moon.mod.json ... is no longer supported. Run moon fmt to migrate to moon.mod.`。

旧依赖链为 MoonSHACL → MoonTTL 0.3.0 → quickcheck_statemachine 0.0.1 → quickcheck 0.14.0。最后一个模块仍使用 JSON 配置，因此尚未进入项目代码编译。旧 CI 的通过记录适用于当时固定的工具链。

## 版本与修改

| 项目 | 当前固定版本 |
|---|---|
| 编译器与 Core | 1.0.0-rc1+3c0520448 |
| moon / moonrun | 0.1.20261126 |
| thy1016/moonttl | 0.4.1 |
| moonbitlang/async | 0.22.4 |
| moonbitlang/quickcheck | 0.15.1 |
| moonbit-community/quickcheck_statemachine | 0.0.1 |

MoonTTL 0.4.1 的正式清单声明了新版 async 和 quickcheck，使完整依赖图选择支持 rc1 的配置。依赖使用 Mooncakes 正式发行归档。源码通过 rc1 的 `moon fix` 和 `moon fmt` 更新 derive 标记及 Int32 类型拼写，接口文件由同一工具链生成。

`scripts/runtime.mjs` 优先使用显式 `MOON_HOME`，其次查找本地 `.tools/moon-rc1`，最后使用 PATH。无效的 `MOON_HOME` 直接报错。测试开始时核对精确编译器版本，安装后核对四个传递依赖版本及各自的 `moon.mod`，每个后端分别运行 build 和 test。GitHub CI 的编译器与 Core 也固定到相同 rc1。

Windows 和 Linux 的 rc1 CI 已完整通过，均执行三个后端的显式 build 与 test，以及演示、真实目录和发行检查。[双平台 CI](https://github.com/wangjiale6036-dotcom/moonshacl/actions/runs/47734983179)

## 复验

先按[官方安装说明](https://www.moonbitlang.com/download)安装固定版本。Linux/macOS 可使用官方安装器的版本参数。

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- 1.0.0-rc1+3c0520448
```

Windows 使用官方 PowerShell 安装器读取的版本环境变量。

```powershell
$env:MOONBIT_INSTALL_VERSION = '1.0.0-rc1+3c0520448'
Invoke-RestMethod https://cli.moonbitlang.com/install/powershell.ps1 | Invoke-Expression
```

在干净检出中运行以下命令。Node 固定 24，native 另需本机 C 编译器。Python 仅用于独立测试引擎。

```sh
node scripts/moon.mjs version --all
node scripts/moon.mjs update
npm ci --ignore-scripts
python -m pip install -r requirements-oracle.txt
npm test
npm run test:roadmap
npm run demo:build
npm run test:demo
npm run test:real-data
node scripts/benchmark.mjs --smoke
```

本地 rc1 完整测试已通过，三个后端各 1,756 项测试及 98 个固定 Core 用例通过，JSON 38 项、CLI 18 项、独立消费三后端通过。双引擎对照保留 7 个已记录差异和 1 个已记录异常。输出中的旧目录名 `audit/2026-10-10` 属于历史命名，实际执行日期记录在 `verification.json`。

干净克隆另通过 10 个业务案例、12 类演示分发检查、41 项真实目录检查、基准快速检查和 6 项发行隔离安装检查。Chrome 158 实际执行七组交互检查通过。四个正式依赖归档的 SHA-256 与官方索引匹配，安装后的模块清单与归档原字节一致。[机器验收记录](evidence/rc1-verification.json)

v0.5.0 已发布到 Mooncakes，独立消费者从公开包库安装后在三个后端测试通过，下载归档与官方索引校验和匹配。[公开包](https://mooncakes.io/docs/wangjiale6036-dotcom/moonshacl@0.5.0) · [安装验收](evidence/rc1-registry-consumer.json)

性能原始记录继续标注 10 月所用工具链和源码，rc1 快速检查验证构建及语义。完整性能数字仍以各自存档为准。

本次源码与依赖修复晚于十一月截止日。验收是否接受补交由组委会确认。
