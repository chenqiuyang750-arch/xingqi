---
name: run-scan
description: 对当前目标执行扫描
usage: /run-scan <type>
---

# /run-scan

使用当前绑定的目标执行扫描。

## 类型
- `recon` - 侦察（子域名 + 端口扫描）
- `web` - Web 扫描（目录爆破 + 漏洞扫描）
- `full` - 完整渗透
- `quick` - 快速扫描（前 1000 端口）

## 示例
```
/run-scan recon
/run-scan web
/run-scan full
/run-scan quick
```

## 安全
所有命令自动使用 `$PENTEST_TARGET`，防止跑错目标。
