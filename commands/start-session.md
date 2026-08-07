---
name: start-session
description: 启动新渗透测试会话并绑定目标
usage: /start-session <target>
---

# /start-session

启动一个新的渗透测试会话，绑定到指定目标。

## 用法
```
/start-session example.com
/start-session 192.168.1.1
/start-session 192.168.1.0/24
```

## 功能
1. 设置 `PENTEST_TARGET` 环境变量
2. 生成唯一会话 ID
3. 创建会话隔离目录
4. 分配终端颜色标识
5. 锁定所有工具调用到该目标

## 验证
```
get_target          # 查看当前目标
echo $PENTEST_TARGET  # 查看环境变量
```
