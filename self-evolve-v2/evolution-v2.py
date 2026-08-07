#!/usr/bin/env python3
"""🧬 自进化引擎 v2.1 — 实时观察→提炼→评分→注入"""

import os, sys, json, re, time, sqlite3, hashlib
from datetime import datetime
from pathlib import Path
from collections import defaultdict

HOME = Path.home()
BASE = Path("/home/kali/pentest-ecc")
V2_DIR = BASE / "self-evolve-v2"
SESSIONS = BASE / "sessions"
MEM_DIR = BASE / "memory"

os.makedirs(V2_DIR / "learned", exist_ok=True)
os.makedirs(V2_DIR / "patterns", exist_ok=True)

# ========== 问题→信号映射（精简版） ==========
PROBLEM_SIGNALS = {
    "auth_bypass": ["unauthenticated","no auth","未认证","绕过认证","bypass auth","no authentication","without login","anonymous access","public endpoint"],
    "sqli": ["sql injection","sqli","select.*from","union.*select","database error","mysql","postgres","oracle","sql syntax","注入"],
    "idor": ["idor","insecure direct object","user_id.*enum","遍历","horizontal privilege","unauthorized access to"],
    "rce": ["remote code","command injection","rce","webshell","code execution","os command","exec(","system(","eval("],
    "pii_leak": ["pii","personal data","email.*phone","隐私","个人信息","data leak","extract.*record","批量.*数据"],
    "config_exposure": [".git","config","phpinfo",".env","composer","firebase","api_key","dockerfile","backup.*file"],
    "waf_bypass": ["waf","cloudflare","403.*blocked","cdn","防火墙","拦截","rate limit","access denied"],
    "ad_attack": ["active directory","kerberos","domain controller","域","ldap","smb","ad ","bloodhound","impacket"],
    "api_exploit": ["graphql","swagger","openapi","rest api","api endpoint","api.*version","接口","ajax"],
}

PROBLEM_TOOLS = {
    "auth_bypass": ["curl","burp","ffuf"],
    "sqli": ["sqlmap","ffuf"],
    "idor": ["ffuf","burp"],
    "rce": ["nuclei","metasploit","searchsploit"],
    "pii_leak": ["curl","jq","python3"],
    "config_exposure": ["nuclei","dirsearch","curl"],
    "waf_bypass": ["wafw00f","curl","ffuf"],
    "ad_attack": ["bloodhound","impacket","netexec"],
    "api_exploit": ["ffuf","burp","curl"],
}

PROBLEM_PATTERNS = {
    "auth_bypass": [
        "未认证 AJAX API → POST 遍历参数 → 批量提取 PII",
        "前端 JS token → 测试无认证标注的端点 → 逐页提取"
    ],
    "sqli": [
        "sqlmap --batch --random-agent --delay=1 --level=3 --risk=2",
        "联合查询/报错注入/盲注三种交替, WAF下用 --tamper"
    ],
    "idor": [
        "GET /api/users/{id} 无owner校验 → 遍历ID → PII 批量泄露",
        "响应含 email/phone 且无权限控制 → IDOR 确认"
    ],
    "rce": [
        "phpinfo→版本号→searchsploit→已有exploit",
        "文件上传无校验 → webshell → RCE"
    ],
    "pii_leak": [
        "无认证API → 分页遍历 → jq 清洗 → 结构化输出",
        "公开存储桶 → 列对象 → backup/db/credentials 关键词搜索"
    ],
    "config_exposure": [
        ".git泄露→git-dumper→源码→config.json→凭据",
        "composer.json→installed.json→依赖链→已知CVE"
    ],
    "waf_bypass": [
        "Cloudflare→源站IP(censys/shodan/证书透明)→直连",
        "X-Forwarded-For:127.0.0.1 / 路径大小写 / HTTP方法变换"
    ],
    "ad_attack": [
        "Kerberoasting: GetUserSPNs.py → hashcat -m 13100",
        "AS-REP: GetNPUsers.py → john → 密码喷洒"
    ],
    "api_exploit": [
        "Swagger泄露→全端点列表→逐端点测试认证",
        "GraphQL introspection→完整schema→敏感查询"
    ],
}

# ========== 数据库 ==========
DB_PATH = V2_DIR / "evolution-v2.db"

class EvolutionDB:
    def __init__(self):
        self.conn = sqlite3.connect(str(DB_PATH))
        self._init()

    def _init(self):
        self.conn.executescript("""
            CREATE TABLE IF NOT EXISTS observations (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                session_id TEXT, problem_type TEXT, tool TEXT,
                command TEXT, success INTEGER DEFAULT 1,
                context TEXT, extracted_at TEXT
            );
            CREATE TABLE IF NOT EXISTS technique_scores (
                problem_type TEXT, technique_hash TEXT,
                technique TEXT, success_count INTEGER DEFAULT 0,
                try_count INTEGER DEFAULT 0,
                avg_effectiveness REAL DEFAULT 0.0,
                last_used TEXT,
                UNIQUE(problem_type, technique_hash)
            );
            CREATE TABLE IF NOT EXISTS scanned_sessions (
                session_id TEXT PRIMARY KEY,
                scanned_at TEXT
            );
            CREATE INDEX IF NOT EXISTS idx_score_ptype ON technique_scores(problem_type);
            CREATE INDEX IF NOT EXISTS idx_score_eff ON technique_scores(avg_effectiveness DESC);
        """)
        self.conn.commit()

    def is_scanned(self, sid):
        return bool(self.conn.execute("SELECT 1 FROM scanned_sessions WHERE session_id=?", (sid,)).fetchone())

    def mark_scanned(self, sid):
        self.conn.execute("INSERT OR REPLACE INTO scanned_sessions VALUES (?,?)", (sid, datetime.now().isoformat()))
        self.conn.commit()

    def add_observation(self, sid, ptype, tool, cmd, ctx=""):
        self.conn.execute(
            "INSERT INTO observations (session_id,problem_type,tool,command,success,context,extracted_at) VALUES (?,?,?,?,1,?,?)",
            (sid, ptype, tool, cmd[:300], ctx[:200], datetime.now().isoformat())
        )
        self.conn.commit()

    def score(self, ptype, technique):
        th = hashlib.md5(technique.encode()).hexdigest()[:12]
        row = self.conn.execute(
            "SELECT success_count, try_count FROM technique_scores WHERE technique_hash=? AND problem_type=?",
            (th, ptype)
        ).fetchone()
        if row:
            sc, tc = row
            self.conn.execute(
                "UPDATE technique_scores SET success_count=?, try_count=?, avg_effectiveness=?, last_used=? WHERE technique_hash=? AND problem_type=?",
                (sc+1, tc+1, (sc+1)/(tc+1)*100, datetime.now().isoformat(), th, ptype)
            )
        else:
            self.conn.execute(
                "INSERT INTO technique_scores (problem_type,technique_hash,technique,success_count,try_count,avg_effectiveness,last_used) VALUES (?,?,?,1,1,100.0,?)",
                (ptype, th, technique[:300], datetime.now().isoformat())
            )
        self.conn.commit()

    def top_techniques(self, limit=15):
        return self.conn.execute(
            "SELECT problem_type, technique, avg_effectiveness, success_count FROM technique_scores WHERE success_count>0 ORDER BY avg_effectiveness DESC, success_count DESC LIMIT ?",
            (limit,)
        ).fetchall()

    def stats(self):
        o = self.conn.execute("SELECT COUNT(*) FROM observations").fetchone()[0]
        t = self.conn.execute("SELECT COUNT(*) FROM technique_scores WHERE success_count>0").fetchone()[0]
        return o, t

# ========== 质量过滤器 ==========
def is_quality_technique(text):
    """过滤掉模糊的通用描述，只保留具体可操作的技术"""
    # 必须包含工具名或具体参数
    has_tool = any(t in text.lower() for t in [
        "sqlmap","nuclei","ffuf","hydra","curl","nmap","burp","nikto","wafw00f",
        "rustscan","bloodhound","impacket","metasploit","searchsploit","john","hashcat",
        "katana","subfinder","amass","dirsearch","gobuster","jq","python"
    ])
    # 不能是纯元数据
    is_meta = bool(re.search(r'tool-runs|completed\s+\d+\s+|Local Kali|HexStrike\s+completed', text, re.I))
    # 必须有一定长度
    long_enough = len(text.strip()) > 15

    return has_tool and not is_meta and long_enough

def detect_problem(text):
    """检测文本中涉及的问题类型"""
    scores = defaultdict(int)
    tl = text.lower()
    for ptype, signals in PROBLEM_SIGNALS.items():
        for s in signals:
            if s in tl:
                scores[ptype] += 1
    return max(scores, key=scores.get) if scores else "general"

# ========== 核心扫描 ==========
def scan_sessions():
    db = EvolutionDB()
    found = 0

    for sd in sorted(SESSIONS.glob("rt-*")):
        if not sd.is_dir(): continue
        sid = sd.name
        if db.is_scanned(sid): continue

        # 读 tool-runs.md — 提取命令
        tr = sd / "reports" / "tool-runs.md"
        if tr.exists():
            text = tr.read_text(errors='ignore')
            for line in text.split('\n'):
                # 找成功的工具调用
                if not re.search(r'completed|success|SUCCESS', line, re.I): continue
                # 提取命令
                cmd_m = re.search(r'Command\s*\(?(\w+)\)?\s*:\s*\n?\s*(.+)', line, re.I)
                if not cmd_m:
                    cmd_m = re.search(r'(\S+(?:\.py)?)\s+((?:--?\S+\s*)+)', line)
                if cmd_m:
                    tool = cmd_m.group(1).strip()
                    args = cmd_m.group(2).strip() if cmd_m.lastindex >= 2 else ""
                    full = f"{tool} {args}".strip()
                else:
                    # 直接从行提取
                    line_clean = re.sub(r'^\s*\|.*?\|\s*', '', line)
                    line_clean = re.sub(r'\s{2,}', ' ', line_clean).strip()
                    if not line_clean or len(line_clean) < 20: continue
                    full = line_clean

                if not is_quality_technique(full): continue
                ptype = detect_problem(full)
                tool_name = full.split()[0] if full else "unknown"
                db.add_observation(sid, ptype, tool_name, full, full[:100])
                db.score(ptype, full)
                found += 1

        # 读 final-report.md — 提取关键发现
        fr = sd / "reports" / "final-report.md"
        if fr.exists():
            text = fr.read_text(errors='ignore')
            # 找 CRITICAL/HIGH 段落
            for block in re.split(r'(?=###?\s)', text):
                if not re.search(r'CRITICAL|HIGH|关键', block, re.I): continue
                # 提取里面提到的工具
                tools_in_block = set()
                for t in PROBLEM_SIGNALS:
                    for sig in PROBLEM_SIGNALS[t][:3]:
                        if sig in block.lower():
                            tools_in_block.add(t)
                if not tools_in_block: continue
                ptype = list(tools_in_block)[0]
                # 找具体描述
                desc = re.sub(r'\n+', ' ', block[:300]).strip()
                if len(desc) < 30: continue
                tool = PROBLEM_TOOLS.get(ptype, ["n/a"])[0]
                db.add_observation(sid, ptype, tool, desc, desc[:100])
                db.score(ptype, desc)
                found += 1

        db.mark_scanned(sid)

    return found

# ========== 注入记忆 ==========
def inject_memory():
    db = EvolutionDB()
    top = db.top_techniques(20)
    if not top: return

    by_type = defaultdict(list)
    for row in top:
        by_type[row[0]].append(row)

    block = f"\n### 🎯 按问题类型 — AI 提炼的实战技术 ({datetime.now():%m-%d %H:%M})\n\n"

    for ptype in sorted(by_type):
        techniques = by_type[ptype]
        tools = PROBLEM_TOOLS.get(ptype, ["n/a"])[:3]
        patterns = PROBLEM_PATTERNS.get(ptype, [])[:2]

        block += f"**{ptype.upper()}** | 工具: {' → '.join(tools)}\n"
        for t in techniques[:2]:
            eff = t[2]
            block += f"- ✅ `{t[1][:100]}` (效{eff:.0f}%)\n"
        for p in patterns[:1]:
            block += f"- 📐 {p}\n"
        block += "\n"

    ctx_file = MEM_DIR / "memory-context.txt"
    if ctx_file.exists():
        content = ctx_file.read_text()
        if "### 🎯 按问题类型" in content:
            content = re.sub(r'### 🎯 按问题类型.*?(?=<!-- MEMORY-INJECT:END|$)', block, content, flags=re.DOTALL)
        else:
            content = content.replace('<!-- MEMORY-INJECT:END -->', block + '\n<!-- MEMORY-INJECT:END -->')
        ctx_file.write_text(content)

    # 同时生成 Claude 可读摘要
    summary = f"# 🧬 进化摘要 ({datetime.now():%m-%d %H:%M})\n\n"
    for ptype in sorted(by_type):
        techniques = by_type[ptype]
        summary += f"## {ptype}\n"
        for t in techniques[:3]:
            summary += f"- ✅ `{t[1][:120]}`\n"
        summary += "\n"
    (V2_DIR / "injectable-techniques.md").write_text(summary)

# ========== 主入口 ==========
def main(mode="once"):
    if mode == "scan":
        found = scan_sessions()
        print(f"扫描: {found} 条")
    elif mode == "inject":
        inject_memory()
        print("注入: 完成")
    else:
        found = scan_sessions()
        inject_memory()
        o, t = EvolutionDB().stats()
        print(f"进化: {found}新 | 总计{o}观察 | {t}技术")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "once")
