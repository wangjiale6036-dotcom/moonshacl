# MoonSHACL

**MoonBit 原生 SHACL 2017 Core 图契约与事务校验库 · v0.7.1**

[![CI](https://github.com/wangjiale6036-dotcom/moonshacl/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/wangjiale6036-dotcom/moonshacl/actions/workflows/ci.yml)　[本期增量](https://github.com/wangjiale6036-dotcom/moonshacl/compare/v0.7.0...v0.7.1) · [复验步骤和测试证据](docs/ACCEPTANCE.zh-CN.md)

[项目申报书](PROPOSAL.zh-CN.md) · [验收步骤与源码对照](docs/ACCEPTANCE.zh-CN.md) · [发行包](https://github.com/wangjiale6036-dotcom/moonshacl/releases/tag/v0.7.1) · [Mooncakes](https://mooncakes.io/docs/wangjiale6036-dotcom/moonshacl@0.7.1) · [CI 记录](https://github.com/wangjiale6036-dotcom/moonshacl/actions/workflows/ci.yml)

Alice 和 Bob 就职于同一家公司。删除公司名称，会同时破坏两个人的 `employer → name` 关系。MoonSHACL 在提交前拦住这次删除，指出受影响的两个人，并复用无关的 Carol 的结果。替换名称时，可以先预览候选图，确认后再原子提交。

**v0.7.1 支持保存和恢复未完成的修复。** 工作台默认禁止空图和校验目标退出。可以把规则、数据及有序步骤保存到本机，或下载后跨设备恢复。恢复只做预检。[操作与边界](docs/WORKBENCH.zh-CN.md) · [跨引擎审查](docs/PORTABILITY.zh-CN.md) · [预检性能复测](docs/ACCEPTANCE.zh-CN.md)

**目录修复案例。** 载入缺少两个访问地址的目录，先补一个，再补另一个。引擎逐项比较报告，只有最终检查通过才会替换原图。沿用 29 个 Core 组件、两轮 Session 优化与逐目标依赖解释。[五项改进和边界](docs/WORKBENCH.zh-CN.md) · [原始问题](https://github.com/wangjiale6036-dotcom/moonshacl/issues/1)

## 两分钟试用

下载 [CLI 与浏览器演示包](https://github.com/wangjiale6036-dotcom/moonshacl/releases/download/v0.7.1/moonshacl-0.7.1-cli.tar.gz)，解压后在其中的 `moonshacl-0.7.1-cli` 目录使用 Node.js 24。离线检查无需安装 MoonBit、npm 依赖或 Python。

```sh
node examples/review.mjs
node scripts/serve-demo.mjs
```

第一条命令通过时返回 `passed: 5`。第二条命令启动本地站点。打开终端给出的地址，尝试删除、只预检替换、提交、导出，再切换到真实目录。演示由浏览器 Worker 执行本地 MoonBit 生成模块。[操作步骤](docs/DEMO.zh-CN.md)

## 从源码构建

建议使用编译器和 Core `1.0.0-rc2+ca74ebe6d`，另验证 `1.0.0-rc1+3c0520448`。Node.js 使用 24，Native 需要 C 工具链。脚本优先使用显式 `MOON_HOME`，之后依次查找 `.tools/moon-rc2`、`.tools/moon-rc1` 和 PATH。

```sh
node scripts/moon.mjs version --all
node scripts/moon.mjs update
npm run build
node examples/review.mjs
npm run demo:build
npm run demo:serve
```

## CLI

```sh
node cli.mjs audit examples/portability/shapes.ttl examples/portability/data.ttl --strict
node cli.mjs validate examples/people-shapes.ttl examples/people-data.ttl
node cli.mjs preview examples/people-shapes.ttl examples/people-data.ttl --steps examples/repair-steps.json --guarded --strict
node cli.mjs preview examples/people-shapes.ttl examples/people-data.ttl examples/add-shared-name.ttl examples/remove-shared-name.ttl
node cli.mjs update examples/people-shapes.ttl examples/people-data.ttl examples/add-shared-name.ttl examples/remove-shared-name.ttl
node cli.mjs validate examples/imports/root.ttl examples/imports/data.ttl --resources examples/imports/resources.json
node cli.mjs validate examples/people-shapes.ttl examples/people-data.ttl --rdf
```

`audit` 返回跨引擎提示及触发位置。`--guarded` 同时开启保留校验目标和禁止空图。可选 `--steps` 接受有序 JSON 补丁，`--protect-targets`、`--nonempty`、`--require-target SHAPE_IRI FOCUS_IRI` 用于业务保护。`diff` 列出问题变化，`blocked` 列出策略理由。`--rdf` 将提示与错误写到 stderr。

`preview` 返回 `candidateRdf`、`impact` 和 `report`，原图始终保留在 `graphRdf`。`update` 只在候选图符合时更新返回的图。两条命令都不改写输入文件。退出码 0 表示通过，1 表示违反或拒绝，2 表示输入、编译或执行失败。`--strict` 拒绝未执行扩展。文本增删限于 IRI 主语和 IRI 或字面量宾语，有空白节点的更新请通过库传递精确身份。

## MoonBit API

模块 [wangjiale6036-dotcom/moonshacl@0.7.1](https://mooncakes.io/docs/wangjiale6036-dotcom/moonshacl@0.7.1)，另有 turtle、xpath_regex 包。[可运行的消费示例](examples/consumer/consumer_test.mbt)。

```sh
moon add wangjiale6036-dotcom/moonshacl@0.7.1
```

```moonbit
let shapes = @turtle.parse(shapes_text, scope="shapes-") |> Result::unwrap
let data = @turtle.parse(data_text, scope="data-") |> Result::unwrap
let plan = @moonshacl.compile(shapes) |> Result::unwrap
let report = plan.validate(data) // 在可 raise 的函数内调用，或捕获 ValidationFailure
let session = @moonshacl.Session::new(plan, data)
let preview = session.explain(additions, removals) // 访问 preview.tasks 与 preview.candidate
let draft = session.guarded_draft()
draft.stage(additions, removals)
let review = draft.preview() // review.diff、review.blocked、review.can_commit
let saved = draft.checkpoint()
let recovered = session.guarded_draft()
let rechecked = recovered.restore(saved)
let decision = recovered.commit() // 以 decision.inspection.committed 为准
```

生产调用须处理解析/编译的 Err 和执行的 ValidationFailure；unwrap 仅用于短示例。additions/removals 为 Array[Triple]。Plan 可复用，validate_node 显式指定 shape/focus 并返回 Result；Report.to_json()/to_graph() 输出 JSON/RDF。失败不是 conforms=false 的别名。

默认 Core 模式对未执行扩展给出 diagnostics；strict=true 拒绝扩展。load_shapes(..., root_iri=Some(root_url)) 通过调用方资源映射合并传递引用并保留根文档身份，不自动联网。JSON resources 映射 IRI 到 Turtle，CLI --resources 映射 IRI 到文件。

混合日期时区默认采用与固定 SHACL 官方用例一致的 XSD 部分序；需要 XPath 动态上下文时使用 compile(..., implicit_timezone=Some(0)) 或 CLI --timezone-minutes 0。两种模式均测试，不能省略其语义区别，详见能力契约。

## 完整验收

需要安装 Chrome，非标准位置可设置 `CHROME_PATH`。Python 3.12 用于独立引擎对照。

```sh
node scripts/moon.mjs update
npm ci --ignore-scripts
python -m pip install -r requirements-oracle.txt
npm run acceptance
```

结果写入 `artifacts/acceptance-summary.json`。每个后端显式构建和测试，覆盖固定的 98 个 SHACL Core 用例、1,688 个适用的 XPath 2.0 正则案例、2,000 次更新提案比较和 400 轮混合编辑。另对照 128 步有序编辑与逐步全量构图。另测 [10 个 Core 业务用例](examples/core-roadmap)、[真实目录](docs/REAL-DATA.zh-CN.md)、浏览器交互和独立消费项目。双引擎对照的已知差异单列，详见[复验表](docs/ACCEPTANCE.zh-CN.md)。

`npm run benchmark` 复测 12 种负载并输出 `artifacts/benchmark-current.json`。10 月的[正式测量](docs/PERFORMANCE.zh-CN.md)和[复测](docs/PERFORMANCE-CONFIRMATION.zh-CN.md)保留原始环境，不能外推到其他版本或负载。

## 独立贡献与边界

2026 年 10 月 10 日的 Mooncakes 公开索引及相邻模块调查尚未发现同等 MoonBit SHACL 引擎，调查不穷举未公开项目或全部历史源码。pySHACL、RDF/JS、RDF4J 已有成熟方案，事务、增量、CLI、离线运行不是全球首创。本项目贡献是 MoonBit 内嵌的标准约束、精确比较、正则、读取追踪和事务预检，并复用已有 MoonTTL。详细证据见 [选题依据](docs/RESEARCH.zh-CN.md)。

不含 SHACL-SPARQL/JS/AF、SHACL 1.2、完整推理、数据库持久化或并发隔离。预检只重建涉及的索引项，提交完整构建索引。未进行跨引擎性能排名。原始代码采用 Apache-2.0；第三方规范测试、Unicode 数据和 DCAT shapes 分别保留授权，见 [THIRD_PARTY.md](THIRD_PARTY.md)。

[项目申报书](PROPOSAL.zh-CN.md) · [阶段与验收安排](docs/CORE-ROADMAP.zh-CN.md) · [发行流程](docs/RELEASING.md)
