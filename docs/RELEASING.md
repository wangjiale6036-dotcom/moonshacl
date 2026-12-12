# 维护与发行

维护者分别使用编译器与 Core `1.0.0-rc1+3c0520448` 或 `1.0.0-rc2+ca74ebe6d`，Node.js 24、Chrome、Python 3.12 和 C 工具链。Linux 与 Windows 各测两版。默认安装器另在 Linux 直接执行三个后端的构建和测试。

```sh
node scripts/moon.mjs update
npm ci --ignore-scripts
python -m pip install -r requirements-oracle.txt
npm run acceptance
```

审查并提交全部发行输入，确认 `package.json` 与 `moon.mod` 版本相同，再构建：

```sh
node scripts/package-release.mjs
node scripts/release-smoke.mjs
node scripts/moon.mjs package
```

`package-release` 要求干净工作区，源码 zip 来自 HEAD，CLI tar.gz 包含可直接启动的浏览器演示、离线自检、编译结果、示例、支持边界和完整第三方许可；不需要安装 npm 依赖或 MoonBit 编译器即可运行 CLI。`manifest.json` 记录源提交、大小和 SHA-256，`SHA256SUMS` 供下载核对。

发布前检查 CI、源包清单、许可和支持范围。先从干净检出运行完整测试，检查依赖图和 `moon.mod` 格式，避免依赖本机对安装缓存的临时修改。使用维护者自己的 Mooncakes/GitHub 登录发布，凭据不进入版本库。发布成功后执行 `node scripts/consumer-test.mjs --registry`，验证 registry 中的公开包；本地 workspace 消费成功不能代替这一步。

GitHub tag 对应已验证提交，附件使用本次构建的 manifest/checksums；发行后不重写标签或替换为不同代码。后续修复提升版本并保留旧版本与回归用例。

问题反馈通过 [GitHub Issues](https://github.com/wangjiale6036-dotcom/moonshacl/issues)。请提供最小 shapes/data、预期行为、实际报告和版本，避免上传私人数据。项目不承诺响应时限或尚未验证的兼容能力。
