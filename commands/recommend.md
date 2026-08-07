---
description: 根据当前渗透目标智能推荐最有效的攻击技术
---

First, identify which target we are currently pentesting by checking:
- The active target file if it exists
- The current session directory name
- Any target mentioned in the conversation

Then, read both files for technique knowledge:
1. `/home/kali/pentest-ecc/memory/memory-context.txt` — contains verified attack techniques sorted by problem type
2. `/home/kali/pentest-ecc/self-evolve-v2/injectable-techniques.md` — latest extracted techniques

Based on the target characteristics (web app, API, AD environment, etc.), recommend:
1. The top 3 most relevant problem types for this target
2. For each problem type, the best verified technique and tool chain
3. Quick-start command examples that I can immediately use

Focus on actionable, copy-paste ready commands that have been proven to work in similar targets.
