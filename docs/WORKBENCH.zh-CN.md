# 在本地修复一份目录

[本期增量](https://github.com/wangjiale6036-dotcom/moonshacl/compare/v0.7.0...v0.7.1) · [申报书](../PROPOSAL.zh-CN.md) · [验收](ACCEPTANCE.zh-CN.md)

## 浏览器操作

使用 Node.js 24，在解压的 CLI 包目录执行 `node scripts/serve-demo.mjs`，在本机打开终端所列网址。首页进入「导入本地文件 · 打开草稿工作台」。也可以打开同一地址下的 `workbench.html`。

1. 点击「试用缺少两个地址的真实目录」。页面从 [Kaunas 目录投影](REAL-DATA.zh-CN.md) 的本地副本去掉两个分发地址。原图有 29 条陈述、4 项结果。每个缺失同时影响分发及关联数据集。
2. 点击「修 A 并移除 C」和「加入草稿并预检」。前后都是 4 项，2 项消失、2 项保留、2 项新增。预检阶段导出已保存图仍为 29 条。撤销这一步。
3. 填入地址 A，加入草稿。此时还有 2 项问题，试提交会被拒绝，第一步仍留在草稿。填入地址 B，再加入草稿。预检通过后提交，保存图恢复到 31 条。导出为 .nt，使用同一份规则重新导入可通过。
4. 自带数据可通过两个文件选择器或文本框导入。规则和数据在各自的文档中解析。使用绝对 IRI 或声明 @base，每个增删框独立声明所需前缀。错误输入不会替换上一份有效会话。
5. 导入 `examples/people-shapes.ttl` 和 `examples/people-data.ttl`。把 `<https://example.org/alice> a <https://example.org/Person> .` 填入删除框。默认启用保留校验目标和禁止空图。查看 Core 通过但业务拒绝的理由。若关闭保护后提案将失去目标或清空图，还须单独核对本次风险。更改步骤会清除确认，成功提交后重新开启两项保护。丢弃草稿后导出图仍有 11 条陈述。

工作台使用严格模式。单份输入上限 2 MiB，最多暂存 128 步、补丁文本合计 2 MiB，单次计算限 30 秒。校验在本地 Web Worker 中执行。未保存的修改会在刷新后丢失。前端保存原始文档和有序补丁，每次请求由 MoonBit 重建 Session 和 Draft。导出的步骤文件仅含编辑内容，重放时须配合同一原图和保护选项。保存图只在提交成功时更换。跨文档重新解析可能重命名空白节点。

## 中断后继续编辑

1. 加入地址 A，再将地址 B 填入输入框，暂不加入第二步。点击「保存到本机」。刷新后点「恢复副本」。第一步恢复为已预检步骤，地址 B 仍留在输入框。加入后再提交。
2. 选择「下载完整草稿」可保留同一状态。换设备后点「从文件恢复」。文件包含当前规则、原图、步骤、未加入的编辑框文本、保护策略和 SHA-256。仅导出步骤不包含原图。完整文件最多 16 MiB，单份规则、原图、全部已暂存补丁、未暂存输入各限 2 MiB。
3. 工作台先检查格式、大小与摘要，再重新编译并预检。损坏文件不会替换当前会话。恢复不提交，也不覆盖本机副本。副本保留原保护选项，关闭项会提示。尚有编辑时请先保存，随后清空输入并丢弃或提交当前步骤，才可换用其他副本。

本机副本使用 IndexedDB，每个浏览器站点一个保存位置。跨标签页写入和删除会检查版本。端口变化、清除浏览器数据及隐私模式可能使本地副本不可用。下载的文件和本机保存均为明文，摘要只校验传输完整性。仅打开可信来源的副本。任何保存都由用户主动触发，后续提交和丢弃都不会自动修改已保存的副本。

## MoonBit API 与约束

- `before.diff(after)` 对焦点、来源、路径、约束、严重度、值、消息和嵌套结果做结构匹配。忽略结果、消息和子结果的枚举次序，保留多重性和路径顺序。含空白节点且身份不确定的行分列在 `uncertain_before`、`uncertain_after`。只在数据和规则共用身份时使用 `same_scope=true`。结果消失可能由目标退出引起，应结合任务记录判断。
- `session.guarded_draft()` 同时开启两项保护。为兼容已有调用，`session.draft()` 仍按原默认值关闭两项业务保护。可另传 `required_targets=[(shape,focus)]` 指定目标对，连初始就缺失的目标也会检查。
- `draft.stage(additions, removals)` 拷贝输入，同一步先删后加。`undo()` 返回是否撤销成功，`discard()` 关闭草稿。预检和提交将各步合成一个有序补丁，按最终候选图验证。中间步骤允许暂时不合规。
- `draft.preview()` 和 `draft.commit()` 返回 Review。仅当 Core 通过且策略允许时提交。成功关闭草稿。拒绝、资源错误或规则图引用变化均保留原图和缓存。同一个 Session 上的另一笔成功提交会使旧草稿失效，调用方需重新建草稿。仅适用于单进程顺序操作。
- 原来的 `Session::apply` 等接口仍采用默认 SHACL 语义。业务保护属于当前草稿。需要强制保护的应用应统一从受保护的入口提交，不能让不受保护的调用绕过自己的业务要求。

### 保存原生草稿

```moonbit
let original = session.guarded_draft()
original.stage(additions, removals)
let text = original.checkpoint()
let draft = reopened_session.guarded_draft()
let review = draft.restore(text)
```

由调用方把 `text` 保存在可信位置。重新载入相同规则与原图，编译出相同时区设置的计划，建立新会话 `reopened_session`。恢复要求空草稿且原图、规则、三元组次序、空白节点标签、时区及保护配置一致。恢复先隔离预检，返回 Review。尚未合规的草稿仍可继续编辑，提交另行调用。格式错误、旧会话失效和执行失败均不安装步骤。该格式面向低层 Graph API，沿用其 RDF 合法性前提。库不负责文件系统写入或跨进程锁。浏览器保存的是 Turtle 文本及输入框，和库的结构化三元组格式各自独立。

## CLI 和 JSON

```sh
node cli.mjs preview examples/people-shapes.ttl examples/people-data.ttl --steps examples/repair-steps.json --guarded --strict
node cli.mjs update examples/people-shapes.ttl examples/people-data.ttl --steps examples/repair-steps.json --require-target https://example.org/PersonShape https://example.org/alice
node cli.mjs validate examples/unsupported-shapes.ttl examples/people-data.ttl --rdf
```

`--guarded` 等价于同时使用 `--protect-targets --nonempty`。前两条分别预检和提交同一份两步补丁。CLI 不覆盖输入文件。第三条在 stdout 输出标准 RDF，在 stderr 给出一条未执行扩展提示。追加 `--strict` 后退出码为 2，stdout 为空。普通数据违反、保护拒绝均返回 1。通过返回 0。

JSON 请求的 `operation` 取 `preview` 或 `update`，并提供 `shapes` 和 `data`。保留原来的两份字符串 `additions`、`removals`，或改传 `steps` 数组，每项包含这两个字段。可追加如下策略。

```json
{
  "policy": {
    "protectTargets": true,
    "nonempty": true,
    "requiredTargets": [{"shape":"https://example.org/PersonShape","focus":"https://example.org/alice"}]
  }
}
```

`report.conforms` 表示 Core 结果，`blocked` 列出保护拒绝原因，`canCommit` 表示是否允许提交，`committed` 表示是否已提交。始终从 `graphRdf` 读取保存图，`candidateRdf` 供对照。文本补丁仅支持 IRI 主语和 IRI 或字面量宾语。精确空白节点更新使用 MoonBit Graph API。
