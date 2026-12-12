# MoonSHACL v0.7.0 验收说明

[公开申报书](../PROPOSAL.zh-CN.md) · [固定版本源码](https://github.com/wangjiale6036-dotcom/moonshacl/tree/v0.7.0) · [发行下载](https://github.com/wangjiale6036-dotcom/moonshacl/releases/tag/v0.7.0) · [本期实现与回归记录](https://github.com/wangjiale6036-dotcom/moonshacl/pull/2) · [工作台操作](WORKBENCH.zh-CN.md)

## 十二月新增功能与复验

打开 [v0.7.0 CLI 包](https://github.com/wangjiale6036-dotcom/moonshacl/releases/download/v0.7.0/moonshacl-0.7.0-cli.tar.gz)，在解压后的目录用 Node.js 24 执行 `node examples/review.mjs`，应看到 `passed: 5`。运行 `node scripts/serve-demo.mjs`，按终端地址进入工作台。第一次使用可选择缺少两个地址的真实目录，随后导入自己的 Turtle 规则和数据。

| 验收操作 | 可观察的结果 | 对应实现及测试 |
|---|---|---|
| 使用未支持的规则分别输出 JSON、RDF，开启严格模式 | 未执行提示保留一次，RDF 输出可独立解析，严格模式退出 2 | [编译器](../src/compile.mbt)、[CLI 检查](../scripts/cli-test.mjs) |
| 在目录中修 A 并移除 C | 4 项变为 4 项，2 项消失、2 项保留、2 项新增 | [MoonBit 差异算法](../src/diff.mbt)、[结构与重复项](../src/diff_wbtest.mbt) |
| 撤销后分步补齐 A、B | 第一次提交被拒绝，草稿仍可编辑。两项补齐后保存 31 条，重读通过 | [草稿](../src/draft.mbt)、[128 步与全量构图对照](../src/draft_wbtest.mbt) |
| 导入自选文件，输入错误补丁，随后提交合法替换 | 失败保留原图和已有草稿，导出保存图、步骤和 JSON 报告可核对 | [工作台](../demo/workbench.js)、[实际浏览器操作](../scripts/browser-test.mjs) |
| 删除标题与数据集类型，启用保护 | Core 通过，策略给出 target-lost，拒绝提交。默认关闭保护时保留标准行为 | [JSON 回归](../scripts/bridge-test.mjs)、[独立调用](../examples/consumer/consumer_test.mbt) |

![同为四项问题时的工作台对照](evidence/v0.7.0-workbench.png)

## 2026-12-12 干净源码结果

从[功能提交 3d986ec](https://github.com/wangjiale6036-dotcom/moonshacl/commit/3d986ec3b32c03fc686b0a0ab90e6175a7334035) 分别克隆两个 Windows 工作目录，安装锁定依赖，核对公开接口、依赖版本及配置摘要。该提交的 [GitHub Actions 五项任务](https://github.com/wangjiale6036-dotcom/moonshacl/actions/runs/48935041895)全部通过，覆盖 Linux 和 Windows 固定 rc1、rc2，以及 Linux 默认工具链。[任务记录](evidence/v0.7.0-ci.json)

| 本地完整记录 | JS | Wasm-GC | Native | 真实目录 | Chrome | 解包与安装 |
|---|---:|---:|---:|---:|---:|---:|
| [rc1](evidence/v0.7.0-rc1.json) | 1771/1771 | 1771/1771 | 1771/1771 | 41/41 | 14/14 | [9/9](evidence/v0.7.0-rc1-install.json) |
| [rc2](evidence/v0.7.0-rc2.json) | 1771/1771 | 1771/1771 | 1771/1771 | 41/41 | 14/14 | [9/9](evidence/v0.7.0-rc2-install.json) |

每组包含 98 个固定 Core 用例。两次运行均通过 101 项 JSON 接口、42 项 CLI、12 类演示分发及 10 个 Core 业务案例。两套外部引擎的 284 次对照有 276 次一致、7 个已记录差异和 1 个已记录的引擎错误，意外失败为零。差异解释及完整原始结果在发行附件 `oracle.json` 中。

[本轮 12 种负载](evidence/v0.7.0-benchmark.json)每项预热 5 次、采样 25 次，计时前后的语义核对全部通过。哈希全量重建耗时中位数除以缓存预检中位数为 0.881–3.327。5,000 人全部受影响时普通预检比全量重建约慢 13.5%。这些数字只适用于本机该轮 Session 测量，不代表工作台点击耗时或跨引擎排名。

## 复验原申报内容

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

完成上面的 moon update 后，完整验收再使用 Python 3.12、已安装的 Chrome 和锁定的 npm 依赖。非标准安装路径通过 `CHROME_PATH` 指定浏览器可执行文件。下面第三条命令会重跑以上构建和测试，无需手动逐条执行。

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
