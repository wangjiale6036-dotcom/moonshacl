# 如何判断跨引擎差异

在源码运行 `npm run build` 后，或直接进入已解压的发行包，执行

```sh
node cli.mjs audit examples/portability/shapes.ttl examples/portability/data.ttl --strict
node cli.mjs validate examples/portability/shapes.ttl examples/portability/data.ttl --strict
```

第一条在 `portability` 中给出 `dot-all`、`numeric-precision` 和 `infinite-bound` 三个提示。每条包括引擎版本、文档、节点、谓词和处理建议。第二条检查相同输入，Core 报告为符合。库调用为 `shapes.portability(data)`。单独检查规则时传空图。提示独立于未执行扩展的 `diagnostics`，不改变验证结果或严格模式退出码。

这是保守的语法检查。有排序约束时，会标记图中超过 15 位的整数和十进制数，可包含末尾零或与实际路径无关的数值。不存在提示也不能推断所有引擎的行为相同。检查只针对下表列出的已观察边界。

## 原始输入和独立复核

固定版本为 rdf-validate-shacl 0.6.5 与 pySHACL 0.30.1。原 142 个输入逐一保留，每例至少要有一套外部引擎与 MoonSHACL 的投影报告一致。另一套引擎的差异必须与预定的结构化报告吻合，加载错误须匹配确切异常类和消息片段。每个边界另给一个同判定样例和一个反判定样例。新增的 16 个输入必须在两个引擎上全部匹配，不接受已知差异。调整仅用于解释特定案例，工具不会自动改写用户数据。

| 原例与产生差异的引擎 | 复验原理 | 对照与反例 |
|---|---|---|
| 大整数 · RDF/JS | [数值比较](https://www.w3.org/TR/sparql11-query/#OperatorMapping)中 9007199254740993 大于 9007199254740992，转换为 binary64 后二者可能相等 | 精确减去相同的下界后比较 1 和 0，再检查等于下界时拒绝 |
| 高精度十进制 · RDF/JS | 两个十进制数仅末位不同，直接转浮点会丢失差值 | 用 BigInt 等比例放大并平移，测试 1.0 和 0.0 对开区间的结果 |
| 正无穷 · RDF/JS | [XSD double](https://www.w3.org/TR/2004/REC-xmlschema-2-20041028/#double) 的 INF 大于有限值 1 | 有限数 2 和 1 用于确认比较方向。原始 INF 仍单独核对，不以有限数替代 |
| 语言范围 · RDF/JS | [langMatches](https://www.w3.org/TR/sparql11-query/#func-langMatches) 忽略大小写 | 对小写 en 检查 en、en-us，再加入 fr |
| 隐式类目标 · RDF/JS | [隐式目标](https://www.w3.org/TR/2017/REC-shacl-20170720/#ImplicitClassTarget)还要求是节点形状或属性形状的 SHACL 实例 | 先去掉独立的类声明，再显式声明 NodeShape 并保留类声明 |
| 跨行正则 · pySHACL | [XPath 正则的 s 标记](https://www.w3.org/TR/2010/REC-xpath-functions-20101214/#flags)允许点号跨行 | 覆盖空白与非空白字符，再改动末尾字符 |
| 布尔词法 · pySHACL | [uniqueLang](https://www.w3.org/TR/2017/REC-shacl-20170720/#UniqueLangConstraintComponent) 的固定用例 uniqueLang-002 要求区分 RDF 字面量 `"1"^^xsd:boolean` 和 `true` | 在独立副本上分别显式设为 false 和 true |
| 无计数的同级形状 · pySHACL 加载异常 | [同级形状定义](https://www.w3.org/TR/2017/REC-shacl-20170720/#QualifiedValueShapeConstraintComponent)按属性路径收集同级值形状。原始输入有一条规则未声明计数 | 本例在同级规则显式写出最小值零，仍需排除同时匹配两类的值。移除第二类后应通过 |

## 可重跑的证据

安装验收依赖后执行 `npm run test:oracle`，查看 `audit/2026-10-10/oracle.json`。原始结果在 `cases` 与 `comparisonCounts`，新增的判定依据、触发位置、对照结果在 `portability.coverage`。发行页提供同名 JSON 附件。

[原始用例](../scripts/oracle.mjs) · [附加对照](../scripts/portability-cases.mjs) · [报告同构比较](../scripts/pyshacl-oracle.py) · [MoonBit 风险提示](../src/portability.mbt)
