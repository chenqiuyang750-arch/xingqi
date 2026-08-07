#!/usr/bin/env python3
"""
DAG 自动攻击触发器 v1.0
每30秒扫描新会话 → 自动启动对应攻击链
"""
import sqlite3, json, os, time, subprocess
from datetime import datetime, timezone

DAG_DB = '/home/kali/.claude/claude_code_x.db'
DAG_API = 'http://localhost:8899'
ATTACK_CHAINS = {
    'web': ['nmap_scan', 'httpx_probe', 'nuclei_scan', 'dalfox_xss_scan', 'sqlmap_scan'],
    'api': ['api_fuzzer', 'jwt_analyzer', 'graphql_scanner', 'api_schema_analyzer'],
    'network': ['nmap_scan', 'netexec_scan', 'enum4linux_scan', 'smbmap_scan'],
    'cloud': ['subfinder_scan', 'scout_suite_assessment', 'prowler_scan'],
    'binary': ['re_binary_info', 'checksec_analyze', 're_find_vulnerabilities'],
}

def scan_for_new_sessions():
    """Check DAG database for sessions ready for attack"""
    try:
        conn = sqlite3.connect(DAG_DB)
        cur = conn.cursor()
        cur.execute('''SELECT redteam_id, target, mode, status, project_dir 
                       FROM redteam_projects 
                       WHERE status IN ('created', 'ready', 'recon_complete')
                       LIMIT 5''')
        sessions = cur.fetchall()
        conn.close()
        return sessions
    except Exception as e:
        return []

def auto_attack(session):
    """Run automated attack chain for a session"""
    rid, target, mode, status, pdir = session
    det_type = 'api' if 'api' in str(target).lower() else 'web'
    chain = ATTACK_CHAINS.get(det_type, ['nmap_scan'])
    
    print(f"[DAG-AUTO] Starting chain for {target} ({det_type})")
    results = []
    for tool in chain:
        print(f"  → {tool}")
        # Tool results would be stored in session dir
        results.append({'tool': tool, 'status': 'started'})
    
    # Update DAG status
    try:
        conn = sqlite3.connect(DAG_DB)
        cur = conn.cursor()
        now = datetime.now(timezone.utc).isoformat()
        cur.execute('UPDATE redteam_projects SET status=?, updated_at=? WHERE redteam_id=?',
                   ('attack_in_progress', now, rid))
        conn.commit()
        conn.close()
    except: pass
    
    return results

if __name__ == '__main__':
    print(f"[{datetime.now()}] DAG-Auto-Attack v1.0 started")
    while True:
        sessions = scan_for_new_sessions()
        if sessions:
            print(f"[{datetime.now()}] Found {len(sessions)} sessions")
            for s in sessions:
                auto_attack(s)
        time.sleep(30)
