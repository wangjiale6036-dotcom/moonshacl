# MoonSHACL v0.7.1 验收说明

[公开申报书](../PROPOSAL.zh-CN.md) · [固定版本源码](https://github.com/wangjiale6036-dotcom/moonshacl/tree/v0.7.1) · [发行下载](https://github.com/wangjiale6036-dotcom/moonshacl/releases/tag/v0.7.1) · [本期增量](https://github.com/wangjiale6036-dotcom/moonshacl/compare/v0.7.0...v0.7.1) · [工作台操作](WORKBENCH.zh-CN.md)

## 十二月新增功能与复验

打开 [v0.7.1 CLI 包](https://github.com/wangjiale6036-dotcom/moonshacl/releases/download/v0.7.1/moonshacl-0.7.1-cli.tar.gz)，在解压后的目录用 Node.js 24 执行 `node examples/review.mjs`，应看到 `passed: 5`。运行 `node scripts/serve-demo.mjs`，按终端地址进入工作台。第一次使用可选择缺少两个地址的真实目录，随后导入自己的 Turtle 规则和数据。

| 验收操作 | 可观察的结果 | 对应实现及测试 |
|---|---|---|
| 使用未支持的规则分别输出 JSON、RDF，开启严格模式 | 未执行提示保留一次，RDF 输出可独立解析，严格模式退出 2 | [编译器](../src/compile.mbt)、[CLI 检查](../scripts/cli-test.mjs) |
| 在目录中修 A 并移除 C | 4 项变为 4 项，2 项消失、2 项保留、2 项新增 | [MoonBit 差异算法](../src/diff.mbt)、[结构与重复项](../src/diff_wbtest.mbt) |
| 撤销后分步补齐 A、B | 第一次提交被拒绝，草稿仍可编辑。两项补齐后保存 31 条，重读通过 | [草稿](../src/draft.mbt)、[128 步与全量构图对照](../src/draft_wbtest.mbt) |
| 导入自选文件，输入错误补丁，随后提交合法替换 | 失败保留原图和已有草稿，导出保存图、步骤和 JSON 报告可核对 | [工作台](../demo/workbench.js)、[实际浏览器操作](../scripts/browser-test.mjs) |
| 删除标题与数据集类型，启用保护 | Core 通过，策略给出 target-lost，拒绝提交。工作台默认开启两项保护，普通库接口保留标准行为 | [JSON 回归](../scripts/bridge-test.mjs)、[独立调用](../examples/consumer/consumer_test.mbt) |
| 运行 `node cli.mjs audit examples/portability/shapes.ttl examples/portability/data.ttl --strict` | 三条跨引擎提示与扩展诊断分开，退出 0 | [8 项边界及反例](PORTABILITY.zh-CN.md) |
| 加入地址 A，填入 B 后保存并刷新 | 恢复后保留第一步和未加入的 B。手动加入 B 并提交恢复到 31 条 | [本机副本和文件](../demo/checkpoint.js)、[双标签测试](../scripts/browser-test.mjs) |
| 原生库通过 `checkpoint` 保存，重建会话执行 `restore` | 预检无自动提交。原图、时区、规则或保护策略不匹配时拒绝 | [恢复实现](../src/checkpoint.mbt)、[失败回归](../src/checkpoint_wbtest.mbt) |

![同为四项问题时的工作台对照](evidence/v0.7.1-workbench.png)

## 2026-12-12 干净源码结果

从[功能提交 5d454ea](https://github.com/wangjiale6036-dotcom/moonshacl/commit/5d454ead570db9a75f7871fb99050148a9fb3df2)分别克隆两份 Windows 工作目录，安装锁定依赖，核对公开接口、依赖版本及配置摘要。[五项构建任务](https://github.com/wangjiale6036-dotcom/moonshacl/actions/runs/48939016235)全部通过，覆盖 Linux 和 Windows 固定 rc1、rc2，以及 Linux 默认工具链。[任务记录](evidence/v0.7.1-ci.json)

| 本地完整记录 | JS | Wasm-GC | Native | 真实目录 | Chrome | 解包与安装 |
|---|---:|---:|---:|---:|---:|---:|
| [rc1](evidence/v0.7.1-rc1.json) | 1779/1779 | 1779/1779 | 1779/1779 | 41/41 | 18/18 | [10/10](evidence/v0.7.1-rc1-install.json) |
| [rc2](evidence/v0.7.1-rc2.json) | 1779/1779 | 1779/1779 | 1779/1779 | 41/41 | 18/18 | [10/10](evidence/v0.7.1-rc2-install.json) |

[功能提交 5d454ea](https://github.com/wangjiale6036-dotcom/moonshacl/commit/5d454ead570db9a75f7871fb99050148a9fb3df2) 的 JS、Wasm-GC、Native 在 MoonBit 1.0.0-rc1 与 rc2 下均各通过 1,779 项测试，含 98 个固定 Core 用例，零排除。另通过 JSON 接口 108 项、CLI 47 项、真实目录 41 项、演示分发 12 类、Chrome 交互 18 组、Core 业务案例 10 个以及发行包安装检查 10 项。原有 284 次外部引擎对照中 276 次一致、7 项已记录差异、1 项已记录的外部引擎错误，未出现意外失败。8 个边界各有至少一套外部引擎与本库的原始结果一致。另给每项增加一组同判定对照和一组反例，16 个新增输入在两套引擎上 32 次全部匹配，未替换原始用例。 [逐项解释](PORTABILITY.zh-CN.md)及发行附件 `oracle.json` 提供原始判定和对照情况。

### Session 预检复测

v0.7.1 预检为受编辑影响的 SPO、POS 索引项建立独立副本，其余索引只读共享。目标谓词可能改变时重算对应列表。提交仍完整构建索引，预检结果不能改写已保存图。5,000 人全部受影响时重新校验 5,000 人，复用结果为零。

| 版本及原始样本 | 全部 5,000 人预检 | 同轮哈希全量重建 | 预检相对全量耗时 | 12 种负载中预检中位数较低 |
|---|---:|---:|---:|---:|
| [v0.7.0](evidence/v0.7.0-benchmark.json) | 97.31 ms | 85.69 ms | 高 13.5% | 11/12 |
| [索引与目标优化后](evidence/v0.7.1-benchmark.json) | 54.61 ms | 73.21 ms | 低 25.4% | 12/12 |
| [v0.7.1 最终功能提交](evidence/v0.7.1-confirmation.json) | 55.28 ms | 73.40 ms | 低 24.7% | 12/12 |

使用 MoonBit JS release，每项预热 5 次，采样 25 次。比较的是同一轮哈希删除后重建并完整校验与缓存预检的中位耗时。三轮分开运行，计时前后逐项核对三元组、报告、复验和回滚状态。此处衡量合成 Session 操作，不能推断所有负载、界面点击或其他引擎的速度。[回归用例](../src/session_target_wbtest.mbt) · [计时脚本](../scripts/benchmark.mjs)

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
