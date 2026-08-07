---
name: end-session
description: 结束当前渗透测试会话
usage: /end-session
---

# /end-session

结束当前会话，清除目标锁定和上下文。

## 功能
1. 清除活跃目标
2. 保存会话日志
3. 清除敏感缓存
4. 解除目标锁定

## 注意
结束会话后需要重新运行 `/start-session` 才能执行扫描。
