# 在本地修复一份目录

[实现记录](https://github.com/wangjiale6036-dotcom/moonshacl/pull/2) · [申报书](../PROPOSAL.zh-CN.md) · [验收](ACCEPTANCE.zh-CN.md)

## 浏览器操作

使用 Node.js 24，在解压的 CLI 包目录执行 `node scripts/serve-demo.mjs`，在本机打开终端所列网址。首页进入「导入本地文件 · 打开草稿工作台」。也可以打开同一地址下的 `workbench.html`。

1. 点击「试用缺少两个地址的真实目录」。页面从 [Kaunas 目录投影](REAL-DATA.zh-CN.md) 的本地副本去掉两个分发地址。原图有 29 条陈述、4 项结果。每个缺失同时影响分发及关联数据集。
2. 点击「修 A 并移除 C」和「加入草稿并预检」。前后都是 4 项，2 项消失、2 项保留、2 项新增。预检阶段导出已保存图仍为 29 条。撤销这一步。
3. 填入地址 A，加入草稿。此时还有 2 项问题，试提交会被拒绝，第一步仍留在草稿。填入地址 B，再加入草稿。预检通过后提交，保存图恢复到 31 条。导出为 .nt，使用同一份规则重新导入可通过。
4. 自带数据可通过两个文件选择器或文本框导入。规则和数据在各自的文档中解析。使用绝对 IRI 或声明 @base，每个增删框独立声明所需前缀。错误输入不会替换上一份有效会话。
5. 导入 `examples/people-shapes.ttl` 和 `examples/people-data.ttl`。把 `<https://example.org/alice> a <https://example.org/Person> .` 填入删除框。预检后勾选保留校验目标，查看 Core 通过但业务拒绝的理由。丢弃草稿后导出图仍有 11 条陈述。

工作台使用严格模式。单份输入上限 2 MiB，最多暂存 128 步、补丁文本合计 2 MiB，单次计算限 30 秒。文件内容只在本地 Web Worker 处理。刷新页面即丢失会话。前端保存原始文档和有序补丁，每次请求由 MoonBit 重建 Session 和 Draft。导出的步骤文件仅含编辑内容，重放时须配合同一原图和保护选项。保存图只在提交成功时更换。跨文档重新解析可能重命名空白节点。

## MoonBit API 与约束

- `before.diff(after)` 对焦点、来源、路径、约束、严重度、值、消息和嵌套结果做结构匹配。忽略结果、消息和子结果的枚举次序，保留多重性和路径顺序。含空白节点且身份不确定的行分列在 `uncertain_before`、`uncertain_after`。只在数据和规则共用身份时使用 `same_scope=true`。结果消失可能由目标退出引起，应结合任务记录判断。
- `session.draft(protect_targets=true, nonempty=true)` 创建基于当前版本的内存草稿。两个选项默认关闭。可另传 `required_targets=[(shape,focus)]` 指定目标对，连初始就缺失的目标也会检查。
- `draft.stage(additions, removals)` 拷贝输入，同一步先删后加。`undo()` 返回是否撤销成功，`discard()` 关闭草稿。预检和提交将各步合成一个有序补丁，按最终候选图验证。中间步骤允许暂时不合规。
- `draft.preview()` 和 `draft.commit()` 返回 Review。仅当 Core 通过且策略允许时提交。成功关闭草稿。拒绝、资源错误或规则图引用变化均保留原图和缓存。同一个 Session 上的另一笔成功提交会使旧草稿失效，调用方需重新建草稿。仅适用于单进程顺序操作，不提供跨进程并发隔离或持久化。
- 原来的 `Session::apply` 等接口仍采用默认 SHACL 语义。业务保护属于当前草稿。需要强制保护的应用应统一从受保护的入口提交，不能让不受保护的调用绕过自己的业务要求。

## CLI 和 JSON

```sh
node cli.mjs preview examples/people-shapes.ttl examples/people-data.ttl --steps examples/repair-steps.json --protect-targets --nonempty --strict
node cli.mjs update examples/people-shapes.ttl examples/people-data.ttl --steps examples/repair-steps.json --require-target https://example.org/PersonShape https://example.org/alice
node cli.mjs validate examples/unsupported-shapes.ttl examples/people-data.ttl --rdf
```

前两条分别预检和提交同一份两步补丁。CLI 不覆盖输入文件。第三条在 stdout 输出标准 RDF，在 stderr 给出一条未执行扩展提示。追加 `--strict` 后退出码为 2，stdout 为空。普通数据违反、保护拒绝均返回 1。通过返回 0。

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
