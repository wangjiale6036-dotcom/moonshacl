# MoonSHACL v0.6.0 验收说明

[公开申报书](../PROPOSAL.zh-CN.md) · [固定版本源码](https://github.com/wangjiale6036-dotcom/moonshacl/tree/v0.6.0) · [GitHub Actions](https://github.com/wangjiale6036-dotcom/moonshacl/actions/workflows/ci.yml) · [发行下载](https://github.com/wangjiale6036-dotcom/moonshacl/releases/tag/v0.6.0)

## 2026 年 12 月 12 日的干净源码实测

**[发布源码 134dbb3 的 CI 共 5 项，全部通过](https://github.com/wangjiale6036-dotcom/moonshacl/actions/runs/48926849623)**。Windows 和 Linux 各验证 rc1 与 rc2，另在 Linux 直接用默认工具链运行三后端。公开包 [Mooncakes 0.6.0](https://mooncakes.io/docs/wangjiale6036-dotcom/moonshacl@0.6.0) 已用两个独立消费者从 registry 安装，rc1、rc2 各在三个后端通过。两次下载的 SHA-256 均匹配索引。[安装原始记录](evidence/v0.6.0-registry.json) · [CI 分步记录](evidence/v0.6.0-ci.json)

Mooncakes 采用 [134dbb3](https://github.com/wangjiale6036-dotcom/moonshacl/commit/134dbb3e3ca5e8e816e22d8598b8e5104bb301e8) 发布。GitHub 发行快照随后补入安装结果与文档链接，库、CLI、演示、用例、测试脚本及构建配置保持一致。

从[实现提交 eab3f12](https://github.com/wangjiale6036-dotcom/moonshacl/commit/eab3f128c8e2d39198343f2a06d3a3f7b69d336e)分别克隆两份 Windows 工作区，安装依赖，重新生成接口并检查差异。以下两份记录包含源提交、编译器与 Core、模块配置哈希、三个后端、对照结果、浏览器和数据流程。每个后端的 98 个固定 Core 用例包含在测试中，不重复计数。

| Windows 干净克隆 | JS | Wasm-GC | Native | 实际 Chrome 操作 | 真实目录 |
|---|---:|---:|---:|---:|---:|
| [rc1 完整结果](evidence/v0.6.0-rc1.json) | 1761/1761 | 1761/1761 | 1761/1761 | 9/9 | 41/41 |
| [rc2 完整结果](evidence/v0.6.0-rc2.json) | 1761/1761 | 1761/1761 | 1761/1761 | 9/9 | 41/41 |

该提交的[首轮 CI](https://github.com/wangjiale6036-dotcom/moonshacl/actions/runs/48926523890)通过 Linux 双版本与默认工具链，但 Windows 安装器缺少 unzip 命令。后续 Windows 工作流使用[固定摘要的官方 ZIP 和 .NET 解压](../scripts/install-windows-ci.ps1)。每次 CI 的平台状态以对应提交的任务记录为准。

同一 rc2 克隆下完成 [12 个场景实测](evidence/v0.6.0-benchmark.json)，每项预热 5 次、采样 25 次，所有场景计时前后均通过语义核对。哈希全量重建耗时除以缓存预检耗时的中位数比值为 0.94–3.51。100 人全部受影响时预检为 1.888 ms，全量为 1.768 ms，预检约慢 6.8%。这些结果只描述本机该次运行。

## 先检查三个可运行场景

解压发行页上的 `moonshacl-0.6.0-cli.tar.gz`，在解压后的项目目录使用 Node.js 24。演示和自检均在本地运行。

```sh
node examples/review.mjs
node scripts/serve-demo.mjs
```

第一条命令会实际执行校验、回滚、只预检、原子替换及图导出读回。第二条启动浏览器演示。打开终端显示的地址，完成下面的核对。

| 申报内容 | 操作与可观察结果 | 源码和测试 |
|---|---|---|
| 共享对象、两轮 Session 优化 | 删除共享名称会产生两个 MinCount 结果，Alice 和 Bob 重验，Carol 复用。切换已保存图会看到原名称 | [候选图与缓存](../src/session.mbt)、[第一轮](../src/session_optimization_wbtest.mbt)、[第二轮](../src/session_round2_wbtest.mbt) |
| 新增的预检解释 | 只预检替换时，候选图含新名称，导出仍是旧名称。提交相同输入后导出与候选图一致 | [决策与净变化](../src/impact.mbt)、[边界用例](../src/impact_wbtest.mbt) |
| 真实目录 | 打开空气质量目录，查看来源和许可。删除 accessURL 会报告分发和关联数据集两个问题，修复可导出读回 | [冻结数据](../examples/real-catalogue/)、[41 项复验](../scripts/real-data.mjs) |
| 浏览器交互 | 真实 Web Worker、引号和中文输入、重置、390 像素窄屏、下载与重读 | [浏览器自动化](../scripts/browser-test.mjs)、[演示说明](DEMO.zh-CN.md) |
| 完整 SHACL 2017 Core | 29 个组件、四类显式 target、隐式类 target 和七种路径。严格模式拒绝未执行的扩展 | [组件矩阵](CORE-MATRIX.md)、[固定用例](../src/conformance/)、[业务案例](../examples/core-roadmap/) |
| API 及失败边界 | 外部调用方不能直接修改内部索引和缓存。规则引用改变要求显式重新装载，解析或执行失败不出具符合报告 | [独立调用项目](../examples/consumer/)、[隔离检查](../scripts/consumer-test.mjs)、[能力契约](PROFILE.md) |

## 从干净源码复验

使用同一版本的编译器与 Core，推荐 rc2。凭据、工作区覆盖和本机编译缓存均不属于源码。固定编译器与默认安装通道的测试任务见 [ci.yml](../.github/workflows/ci.yml)。

| moonc 与 Core | moon 与 moonrun | 平台 | 后端 |
|---|---|---|---|
| 1.0.0-rc2+ca74ebe6d | 0.1.20261207 | Windows、Linux | JS、Wasm-GC、Native |
| 1.0.0-rc1+3c0520448 | 0.1.20261126 | Windows、Linux | JS、Wasm-GC、Native |

可使用 [MoonBit 官方安装器](https://www.moonbitlang.com/download)安装匹配版本。若已并存多套工具链，设置 `MOON_HOME` 为对应安装目录。直接运行 `moon` 命令还需要将其 `bin` 放在 PATH 首位。Native 需要可用的 C 编译器。以下是纯 MoonBit 库和三后端检查，以 Node.js 24 运行 JS 后端。

```sh
moon version --all
moon update
moon fmt --check
moon check --target all --deny-warn
moon build --target js --deny-warn
moon test --target js --deny-warn
moon build --target wasm-gc --deny-warn
moon test --target wasm-gc --deny-warn
moon build --target native --deny-warn
moon test --target native --deny-warn
```

完整验收再使用 Python 3.12、已安装的 Chrome 和锁定的 npm 依赖。非标准安装路径通过 `CHROME_PATH` 指定浏览器可执行文件。下面第三条命令会重跑以上构建和测试，无需手动逐条执行。

```sh
npm ci --ignore-scripts
python -m pip install -r requirements-oracle.txt
npm run acceptance
```

验收核对编译器与 Core、解析到的四个 Mooncakes 依赖版本和模块配置摘要。任一步失败均以非零状态退出。查看 `artifacts/acceptance-summary.json`、`artifacts/evidence/` 和各后端日志。日志目录 `audit/2026-10-10` 沿用旧名称，实际时间以生成记录为准。只复验库、CLI 和独立引擎时可运行 `npm test`，无需本地浏览器。

正式发布后，使用独立工作目录关闭 workspace 覆盖，从 Mooncakes 安装指定版本并核实模块来源。

```sh
node scripts/consumer-test.mjs --registry
```

## 复现实例

在已解压的离线包或已执行 `npm run build` 的源码目录运行。

```sh
node cli.mjs preview examples/people-shapes.ttl examples/people-data.ttl examples/add-shared-name.ttl examples/remove-shared-name.ttl
node cli.mjs update examples/people-shapes.ttl examples/people-data.ttl examples/empty.ttl examples/remove-shared-name.ttl
node cli.mjs audit examples/unsupported-shapes.ttl --strict
```

1. 第一条返回 0，`status=previewed`、`committed=false`、`report.conforms=true`。核对 `candidateRdf` 与 `graphRdf` 的差别。
2. 第二条返回 1，提案被拒，`graphTriples=11`。两个 `rechecked` 任务的 `changedReads` 都指向 Acme 的 name 查询。此处的读取记录解释缓存失效，实际违反由 `report.results` 表示。
3. 第三条返回 2，严格模式发现未执行扩展，输出问题列表，不能用符合性报告替代执行错误。

## 证据适用范围

固定 98 个 Core 用例按后端分别运行，没有排除项。1,688 个正则案例属于适用的 XPath 2.0 子集。两套独立引擎的对照保留 7 个已知差异和 1 个外部引擎错误。通过固定测试不等于标准认证。应用规则通过的目录投影仍有 20 项官方 base 问题，原始切片有 26 项，具体原因见[数据说明](REAL-DATA.zh-CN.md)。

`npm run benchmark` 生成 12 场景的当前样本，写入 `artifacts/benchmark-current.json`。10 月的[两轮优化数据](PERFORMANCE.zh-CN.md)按原始源码和环境存档。缓存命中数仅表示工作量，不能作为加速倍数。历史兼容问题与修复日期见[rc1 记录](RC1-COMPATIBILITY.zh-CN.md)。
