---
description: 触发自进化：扫描所有会话提取新技术，按问题类型推荐最佳攻击方案
---

Run the evolution engine to extract new techniques from all completed sessions:

```bash
python3 /home/kali/pentest-ecc/self-evolve-v2/evolution-v2.py
```

After the script runs, read and analyze these files:
1. `/home/kali/pentest-ecc/memory/memory-context.txt` — full battle memory with problem-type → technique mapping
2. `/home/kali/pentest-ecc/self-evolve-v2/injectable-techniques.md` — latest extracted techniques summary

Then, based on the current target you're pentesting, tell me specifically:
- Which problem types are most relevant to this target
- The top 2-3 verified techniques for each relevant problem type
- Any new technique discovered since our last session
