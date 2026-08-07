---
description: 从刚刚完成的渗透会话中学习并沉淀新技术到记忆库
---

The user wants to learn from a completed session. Do the following:

1. Ask which session/target to learn from (if not specified)
2. Read the session's `reports/final-report.md` and `reports/tool-runs.md`
3. Extract the TOP 3-5 most valuable techniques that actually worked
4. For each technique, identify:
   - The problem it solved (SQLi, IDOR, auth bypass, etc.)
   - The exact tool and command/approach used
   - Why it worked (what made it successful)
5. Save these as new entries to the evolution database:
   ```bash
   python3 -c "
   import sys; sys.path.insert(0, '/home/kali/pentest-ecc/self-evolve-v2')
   from importlib import import_module
   ev = import_module('evolution-v2')
   db = ev.EvolutionDB()
   # Add each technique
   db.score('problem_type', 'technique description')
   "
   ```
6. Finally, run `python3 /home/kali/pentest-ecc/self-evolve-v2/evolution-v2.py inject` to update the memory context
