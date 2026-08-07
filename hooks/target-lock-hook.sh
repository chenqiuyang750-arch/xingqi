#!/usr/bin/env bash
# 目标锁定钩子 v2 - 增强版目标提取和验证
# 每次 Bash/工具调用前验证目标，防止跑错目标和串频道

set -euo pipefail

TARGET_DIR="/home/kali/pentest-ecc/targets"
HOOK_LOG="/tmp/ecc-target-lock.log"
CALL_COUNTER_FILE="/home/kali/pentest-ecc/targets/.call_counter"
DB_FILE="/home/kali/.claude/claude_code_x.db"

mkdir -p "$(dirname "$HOOK_LOG")" "$(dirname "$CALL_COUNTER_FILE")"

# ====== 获取当前终端的专属目标文件 ======
get_terminal_id() {
    if [ -n "${ECC_TERMINAL_ID:-}" ]; then
        printf "%s" "$ECC_TERMINAL_ID"
        return
    fi
    local tty_output
    tty_output=$(tty 2>/dev/null || true)
    if [ -z "$tty_output" ] || [[ "$tty_output" == "not a tty"* ]]; then
        tty_output="tty-$$"
    fi
    local term_id="term-${PPID}-${tty_output//\//_}"
    printf "%s" "$term_id"
}

get_my_target_file() {
    local term_id=$(get_terminal_id)
    echo "$TARGET_DIR/active_target.${term_id}"
}

get_my_session_file() {
    local term_id=$(get_terminal_id)
    echo "$TARGET_DIR/active_session.${term_id}"
}

# 初始化计数器
if [ ! -f "$CALL_COUNTER_FILE" ]; then
    echo "0" > "$CALL_COUNTER_FILE"
fi

log() {
    echo "[$(date '+%H:%M:%S')][TARGET-LOCK] $*" >> "$HOOK_LOG"
}

# 从 URL 或字符串中提取域名/IP
extract_host() {
    local input="$1"
    local host=""

    # 移除协议前缀（支持所有常见协议）
    host="${input#https://}"
    host="${host#http://}"
    host="${host#ftp://}"
    host="${host#ssh://}"
    host="${host#rdp://}"
    host="${host#smb://}"
    host="${host#telnet://}"
    host="${host#mysql://}"
    host="${host#postgresql://}"
    host="${host#mongodb://}"
    host="${host#redis://}"
    host="${host#ws://}"
    host="${host#wss://}"
    host="${host#ldap://}"
    host="${host#ldaps://}"
    host="${host#smtp://}"
    host="${host#pop3://}"
    host="${host#imap://}"
    host="${host#dns://}"
    host="${host#nfs://}"
    host="${host#git://}"
    host="${host#svn://}"
    host="${host#tcp://}"
    host="${host#udp://}"

    # 提取到第一个 / ? # : 之前
    host="${host%%/*}"
    host="${host%%\?*}"
    host="${host%%#*}"
    host="${host%%:*}"

    # 移除尾部空白和特殊字符
    host="${host%%[[:space:]]*}"

    # 验证：只输出看起来像域名或 IP 的结果
    # 必须包含点（域名）或是 IP 格式，或是原始输入有协议前缀
    if [[ "$host" == *"."* ]] || \
       [[ "$host" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$ ]] || \
       [[ "$input" =~ ^[a-zA-Z][a-zA-Z0-9+.-]*:// ]]; then
        echo "$host"
    fi
}

# 提取命令中的所有目标（域名/IP）
extract_targets_from_cmd() {
    local cmd="$1"
    local -a found_targets=()
    local -a tokens=()
    local token host

    # 先查找 -u --url -d --domain -h -a 等参数后面的值
    local url_flag_next=false
    local domain_flag_next=false
    local host_flag_next=false

    # 使用 set -- 强制 word splitting，解决 local 变量不拆分的问题
    # 保存当前 IFS 并设置空格分割
    local saved_ifs="$IFS"
    IFS=$' \t\n'
    # 使用 set -- 让 shell 做 word splitting
    eval "set -- $cmd"
    IFS="$saved_ifs"
    tokens=("$@")

    for token in "${tokens[@]}"; do
        # 标志位处理
        if $url_flag_next; then
            host=$(extract_host "$token")
            if [ -n "$host" ]; then
                found_targets+=("$host")
            fi
            url_flag_next=false
            continue
        fi
        if $domain_flag_next; then
            host=$(extract_host "$token")
            if [ -n "$host" ]; then
                found_targets+=("$host")
            fi
            domain_flag_next=false
            continue
        fi
        if $host_flag_next; then
            host=$(extract_host "$token")
            # 移除 CIDR 后缀（如 wrong.com/32 -> wrong.com）
            host="${host%%/*}"
            if [ -n "$host" ]; then
                found_targets+=("$host")
            fi
            host_flag_next=false
            continue
        fi

        # 检查是否是标志参数
        case "$token" in
            -u|--url)      url_flag_next=true ;;
            -d|--domain)   domain_flag_next=true ;;
            -h|--host)     host_flag_next=true ;;
            --host-name)   host_flag_next=true ;;
            -s|--server)   host_flag_next=true ;;
            -t|--target)   host_flag_next=true ;;
            --ip)          host_flag_next=true ;;
            --addr)        host_flag_next=true ;;
            --address)     host_flag_next=true ;;
        esac

        # 直接匹配裸 IP
        if [[ "$token" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$ ]]; then
            found_targets+=("$token")
            continue
        fi

        # 直接匹配裸域名（必须包含至少一个点，排除 admin/passwd 等单级词）
        # 先移除 CIDR 后缀（如 wrong.com/32 -> wrong.com）
        local domain_check="${token%%/*}"
        if [[ "$domain_check" != "$token" ]] && [[ "$domain_check" == *"."* ]]; then
            # 有 CIDR 后缀，用去掉后缀的版本检查
            if [[ "$domain_check" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?\.[a-zA-Z]{2,}$ ]]; then
                found_targets+=("$domain_check")
                continue
            fi
        fi
        if [[ "$token" == *"."* ]] && \
           [[ "$token" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?\.[a-zA-Z]{2,}$ ]] && \
           [[ "$token" != *"/"* ]] && [[ "$token" != *"?"* ]] && [[ "$token" != *"#"* ]]; then
            # 排除 IP 格式的误匹配
            if ! [[ "$token" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+ ]]; then
                # 排除文件扩展名（如 common.txt, wordlist.txt, pass.txt 等）
                if ! [[ "$token" =~ \.(txt|list|lst|dic|dict|conf|cfg|ini|log|dat|csv|json|xml|yaml|yml|md|html|php|asp|jsp|bak|zip|tar|gz)$ ]]; then
                    # 排除常见的非域名 token（单词列表、参数值等）
                    local lower_token="${token,,}"
                    if [[ "$lower_token" != "common" ]] && \
                       [[ "$lower_token" != "admin" ]] && \
                       [[ "$lower_token" != "password" ]] && \
                       [[ ! "$lower_token" =~ ^(wordlist|passwd|pass|user|users|default|index|test|help|version|config|error|login|logout|root)$ ]]; then
                        found_targets+=("$token")
                        continue
                    fi
                fi
            fi
        fi

        # 匹配 URL 格式 (https://domain.com/path 或 ssh://domain 等)
        if [[ "$token" =~ ^[a-zA-Z][a-zA-Z0-9+.-]*:// ]]; then
            host=$(extract_host "$token")
            if [ -n "$host" ]; then
                found_targets+=("$host")
            fi
            continue
        fi
    done

    echo "${found_targets[@]}"
}

# ============================================================
# 全工具覆盖列表 - 300+ 安全工具
# 分为两类：
#   1. is_remote_scan_tool  - 需要远程目标验证（拦截跑错目标）
#   2. is_local_tool        - 本地分析工具（始终放行，不检查目标）
# ============================================================

# 本地分析工具 - 不操作远程目标，始终放行
is_local_tool() {
    local cmd="$1"
    local tools=(

        # ========== 逆向工程/二进制分析 ==========
        "ghidra" "ida" "radare2" "r2" "objdump" "readelf"
        "strings" "strace" "ltrace" "gdb" "peda" "pwndbg"
        "pwntools" "ropgadget" "ropper" "one_gadget" "angr"
        "binwalk" "foremost" "xxd" "hexdump" "hexedit"
        "dnSpy" "x64dbg" "ollydbg" "immunity" "windbg"

        # ========== 密码破解（本地文件操作） ==========
        "john" "johnny" "hashcat" "ophcrack" "rcrack"
        "chntpw" "samdump2" "creddump" "mimikatz"
        "secretsdump" "cachedump" "lsadump"
        "hash-identifier" "hashid" "hash-analyzer"
        "cewl" "crunch" "kwprocessor"

        # ========== 代码审计/静态分析 ==========
        "semgrep" "codeql" "sonarqube" "bandit"
        "brakeman" "progpilot" "rips" "fortify"
        "flawfinder" "cppcheck" "splint" "clang-tidy"
        "gosec" "nancy" "safety" "pip-audit"
        "exploitdb" "searchsploit"

        # ========== 容器镜像扫描（本地） ==========
        "trivy" "grype" "clair" "dockle" "hadolint"
        "dockerscan" "kubescape"

        # ========== 密钥/凭证扫描（本地仓库） ==========
        "gitleaks" "trufflehog" "git-secrets" "githound"
        "git-secret" "repo-supervisor" "detect-secrets"

        # ========== 提权辅助（本地枚举） ==========
        "linpeas" "winpeas" "peas" "privilege-escalation"
        "linux-exploit-suggester" "windows-exploit-suggester"
        "unix-privesc-check" "linenum" "suid3num"

        # ========== 域分析（BloodHound 本地分析） ==========
        "bloodhound" "sharphound" "powerview"
        "bloodhound-python" "bloodyad"

        # ========== 取证分析 ==========
        "volatility" "volatility3" "bulk_extractor"
        "scalpel" "sleuthkit" "dcfldd" "guymager"
        "autopsy" "foremost" "binwalk"

        # ========== 日志查看/系统工具 ==========
        "journalctl" "dmesg" "syslog" "logwatch"
        "lsof" "ps" "top" "htop" "iotop" "iftop"
        "df" "du" "free" "vmstat" "iostat" "sar"
        "systemctl" "service" "initctl"

        # ========== 网络诊断（非扫描类） ==========
        "ping" "traceroute" "mtr" "tracepath"
        "dig" "nslookup" "host" "whois"
        "tcpdump" "tshark" "wireshark" "tcpflow"
        "iptables" "nftables" "ufw" "firewalld"
        "ip" "ifconfig" "route" "netstat" "ss"
        "arp" "arping" "macchanger"

        # ========== 文件操作/编码 ==========
        "base64" "base32" "hexdump" "xxd" "md5sum"
        "sha1sum" "sha256sum" "sha512sum" "shasum"
        "openssl" "gpg" "age" "sops"
        "zip" "unzip" "tar" "gzip" "gunzip" "bzip2"
        "7z" "7za" "rar" "unrar"
        "sed" "awk" "grep" "egrep" "fgrep" "rg" "ripgrep"
        "jq" "yq" "python3" "python" "perl" "ruby"

        # ========== 编辑器/查看器 ==========
        "vim" "vi" "nano" "emacs" "code" "less" "more"
        "cat" "head" "tail" "nl" "od"

        # ========== 版本控制 ==========
        "git" "svn" "hg" "cvs"

        # ========== 编译/构建 ==========
        "gcc" "g++" "clang" "make" "cmake" "meson"
        "rustc" "cargo" "go" "javac" "node" "npm"
    )

    for tool in "${tools[@]}"; do
        if echo "$cmd" | grep -iqw "$tool"; then
            return 0
        fi
    done
    return 1
}

# 远程扫描/攻击工具 - 需要目标验证，防止跑错目标
is_remote_scan_tool() {
    local cmd="$1"
    local tools=(

        # ========== 端口扫描 ==========
        "nmap" "masscan" "rustscan" "naabu" "zmap" "zgrab" "scanline"
        "portscan" "port-scanner" "autoport"
        "strobe" "scanrand" "p0f" "sipscan" "mascan"
        "sx" "unicornscan"

        # ========== Web 扫描/目录爆破 ==========
        "gobuster" "ffuf" "dirb" "dirsearch" "feroxbuster" "wfuzz"
        "dirbuster" "webroot" "webfuzz" "webscarab" "wfetch"
        "httpx" "httprobe" "meg" "unfurl" "gau" "waybackurls"
        "katana" "hakrawler" "crawler" "spider" "crawl"
        "robotschecker" "sitemapchecker" "urlscan"
        "httpx" "httprobe" "httpx-toolkit"
        "aquatone" "gowitness" "eyewitness" "httpscreenshot"
        "photorecon" "webtech" "wappalyzer"

        # ========== 漏洞扫描 ==========
        "nikto" "nuclei" "openvas" "nessus" "w3af" "skipfish"
        "arachni" "acunetix" "netsparker" "appscan" "qualys"
        "burpsuite" "burp" "zap" "owasp-zap" "vega" "grendel-scan"
        "wascan" "wpscan" "joomscan" "droopescan" "drupalscan"
        "magentoscan" "vulscan" "vulners" "cvechecker"
        "commix" "jaeles"
        "sn1per" "legion" "autosploit" "vuls"
        "nikto" "wapiti" "appspider" "armitage"

        # ========== SQL 注入 ==========
        "sqlmap" "sqliv" "jsql" "sqlsus" "sqlninja" "sqlbrute"
        "bsqlbf" "sqlpowerinjector" "havij" "sqldict"
        "sqlping" "sqlget" "sqldumper" "sqlpat"
        "no-sqlmap" "mongobooster"

        # ========== 爆破/认证测试 ==========
        "hydra" "medusa" "crowbar" "ncrack" "thc-hydra"
        "patator" "bruteforce" "brute" "bruteforce-crack"
        "keimpx" "smbexec" "psexec" "winexe"
        "changeme" "default-creds" "brutespray"

        # ========== 子域名/DNS 枚举 ==========
        "subfinder" "amass" "dnsenum" "fierce" "dnsrecon"
        "dnsdumpster" "dnsmap" "dnsbrute" "dnsdict6"
        "dnstracer" "dnswalk" "dnszone" "nsmap"
        "subbrute" "subdomain-brute" "subover" "tko-subs"
        "findomain" "chaos" "shuffledns" "puredns"
        "massdns" "dnsx" "altdns" "dnscan"
        "dnsgen" "domained" "domain-analyzer"

        # ========== 目录遍历/文件包含 ==========
        "dotdotpwn" "lfi" "rfi" "lfirfi" "fimap"
        "kadimus" "lfi-scanner" "lfi-fuzz"
        "lfi-exploiter" "lfi-labs"

        # ========== XSS ==========
        "dalfox" "xsser" "xsscanner" "xsspy" "xsss"
        "beef" "beef-framework" "xsshell" "xsstrike"
        "xss-sniper" "brutexss" "xsscrapy"
        "xss-freak" "ezxss" "xssmap"

        # ========== 参数发现 ==========
        "arjun" "paramspider" "x8" "parameth" "param"
        "param-miner" "param-finder" "param-scanner"
        "paramspider" "paramspider3"

        # ========== WAF 检测 ==========
        "wafw00f" "wafdetect" "wafbypass" "waf-bypass"
        "waf-tester" "wafninja"

        # ========== CMS 检测 ==========
        "whatweb" "wpscan" "joomscan" "droopescan" "cmseek"
        "cmsmap" "cms-explorer" "plecost" "wpforce"
        "wpscanner" "joomlascan" "drupalscan" "magentoscan"
        "cms-fingerprint" "cms-detector" "t3scanner"

        # ========== SMB/NetBIOS 枚举 ==========
        "enum4linux" "smbmap" "smbclient" "smbget" "smbexec"
        "nbtscan" "netbios" "nmblookup" "rpcclient"
        "samrdump" "smbdump" "smbscan"
        "netexec" "crackmapexec" "cme" "smbclient"

        # ========== 网络基础设施 ==========
        "snmpcheck" "snmpwalk" "snmpbulk" "onesixtyone"
        "braa" "snmp-fuzzer" "snmpenum"
        "ike-scan" "ikecrack" "cisco-auditing-tool"
        "cisco-scanner" "cisco-torch"
        "snmpset" "snmpget" "snmpstatus"

        # ========== 无线网络 ==========
        "aircrack-ng" "airmon-ng" "airodump-ng" "aireplay-ng"
        "airgeddon" "kismet" "wifite" "reaver" "bully"
        "cowpatty" "asleap" "eapmd5pass" "wpscracker"
        "mdk3" "mdk4" "hcxdumptool" "hcxpcapngtool"
        "wash" "pixiewps" "wifiphisher"

        # ========== Web 应用测试 ==========
        "wfetch" "webscarab" "httpforge"
        "postman" "insomnia" "httpie" "curl" "wget"
        "s_client" "sslscan" "sslyze" "testssl"
        "http" "https" "websocat"

        # ========== 中间人攻击 ==========
        "ettercap" "bettercap" "mitmproxy" "mitmf"
        "responder" "inveigh" "smbrelay" "ntlmrelayx"
        "mitmrelay" "evilgrade" "dnschef"

        # ========== 漏洞利用框架 ==========
        "metasploit" "msfconsole" "msfvenom" "msf"
        "exploit" "cve"
        "routerpwn" "routersploit" "cisco-exploit"
        "framework" "metasploit-framework"

        # ========== 远程利用 ==========
        "rdesktop" "xfreerdp" "remmina" "ssh" "telnet"
        "socat" "proxychains" "sshuttle" "chisel" "frp" "ngrok"
        "putty" "plink" "winscp" "pscp"

        # ========== Cloud 工具 ==========
        "s3scanner" "s3brute" "cloudenum" "cloudlist"
        "awscli" "azcli" "gcloud" "pacu" "scoutsuite"
        "s3-inspector" "cloudsploit" "cartography"
        "cloudmapper" "prowler" "steampipe"

        # ========== 容器/K8s ==========
        "kube-hunter" "kube-bench" "kubectl"
        "kubescape" "kubeaudit" "popeye"

        # ========== 被动信息收集 ==========
        "theHarvester" "recon-ng" "sherlock" "holehe"
        "social-analyzer" "twint" "snscrape"
        "shodan" "censys" "zoomeye" "fofa"
        "maltego" "spiderfoot" "osintgram"
        "creepy" "geolocation" "instagram-scraper"

        # ========== 其他远程工具 ==========
        "jwt_tool" "jwt-cracker" "jwt-forgery"
        "xxe" "xxeinjector" "xxe-scanner"
        "ssti" "tplmap" "sstimap"
        "cors" "cors-scanner" "cors-misconfig"
        "csrf" "csrfpocmaker"
        "graphql" "graphql-scanner" "inql" "graphw00f"
        "webshell" "weevely" "p0wny" "b374k"
        "powercat" "nishang" "empire" "starkiller"
        "gopher" "smb" "wmi" "winrm"
        "ldapsearch" "ldapdomaindump" "ldap"
        "ftp" "sftp" "tftp" "lftp"
        "redis-cli" "mysql" "psql" "mssql-cli"
        "mongosh" "mongo" "cqlsh"
        "smtp" "smtp-user-enum" "swaks"
        "pop3" "imap" "mail"
    )

    for tool in "${tools[@]}"; do
        if echo "$cmd" | grep -iqw "$tool"; then
            return 0
        fi
    done
    return 1
}

# 兼容旧函数名
is_scan_tool() {
    is_remote_scan_tool "$1"
}

# 识别需要审批门禁的高风险动作。只拦截明确危险的执行/导出语义，避免影响普通侦察。
detect_approval_action() {
    local cmd_lc="${1,,}"

    if [[ "$cmd_lc" =~ sqlmap ]] && [[ "$cmd_lc" =~ (--dump|--dump-all|--os-shell|--os-pwn|--file-read|--file-write) ]]; then
        echo "data_export"; return 0
    fi
    if [[ "$cmd_lc" =~ (mysqldump|pg_dump|mongoexport|mongodump|redis-dump|cqlsh) ]]; then
        echo "data_export"; return 0
    fi
    if [[ "$cmd_lc" =~ (select[[:space:]].*from|copy[[:space:]].*to|outfile|into[[:space:]]+dumpfile) ]] && [[ "$cmd_lc" =~ (mysql|psql|sqlcmd|sqlite3|mongo|mongosh) ]]; then
        echo "data_export"; return 0
    fi

    if [[ "$cmd_lc" =~ (--os-shell|--os-pwn|meterpreter|reverse_tcp|bind_tcp|/dev/tcp|bash[[:space:]]+-i|nc[[:space:]].*-e|ncat[[:space:]].*-e|socat[[:space:]].*exec|msfconsole) ]]; then
        echo "shell_access"; return 0
    fi

    if [[ "$cmd_lc" =~ (--file-write|--upload|--priv-esc|privilege[._-]?escalation|exploit/multi|exploit/windows|exploit/linux) ]]; then
        echo "high_risk_exploit"; return 0
    fi
    if [[ "$cmd_lc" =~ (rm[[:space:]]+-rf|mkfs\.|dd[[:space:]].*of=|chmod[[:space:]]+777|chown[[:space:]]+-r) ]] && ! [[ "$cmd_lc" =~ (/tmp|evidence|reports) ]]; then
        echo "high_risk_exploit"; return 0
    fi

    return 1
}

approval_is_approved() {
    local project_id="$1"
    local action_type="$2"
    [ -n "$project_id" ] || return 1
    [ -n "$action_type" ] || return 1
    [ -f "$DB_FILE" ] || return 1

    python3 - "$DB_FILE" "$project_id" "$action_type" <<'PY' 2>/dev/null
import sqlite3, sys
path, project, action = sys.argv[1:4]
try:
    conn = sqlite3.connect(path)
    row = conn.execute(
        "SELECT 1 FROM approvals WHERE project_id=? AND action_type=? AND status='approved' LIMIT 1",
        (project, action),
    ).fetchone()
    sys.exit(0 if row else 1)
except Exception:
    sys.exit(1)
PY
}

get_active_session_id() {
    local session_file
    session_file=$(get_my_session_file)
    if [ -f "$session_file" ]; then
        cat "$session_file" 2>/dev/null || true
    elif [ -n "${PENTEST_SESSION_ID:-}" ]; then
        printf "%s" "$PENTEST_SESSION_ID"
    else
        printf ""
    fi
}

# 验证命令目标
validate_command_target() {
    local cmd="$1"

    local my_target_file=$(get_my_target_file)

    # 本地工具始终放行（逆向工程、密码破解、代码审计等）
    if is_local_tool "$cmd"; then
        log "通过: 本地工具，跳过目标验证"
        return 0
    fi

    # 如果没有活跃目标，阻止所有远程扫描
    if [ ! -f "$my_target_file" ]; then
        if is_remote_scan_tool "$cmd"; then
            log "阻止: 没有设置活跃目标，远程扫描工具被拦截"
            echo -e "\033[31m[ECC] 错误: 没有设置活跃目标！\033[0m" >&2
            echo -e "\033[33m[ECC] 请先运行: start_session <target>\033[0m" >&2
            echo -e "\033[33m[ECC] 或: export PENTEST_TARGET=<target>\033[0m" >&2
            return 1
        fi
        return 0
    fi

    local active_target=$(cat "$my_target_file")

    local approval_action=""
    approval_action=$(detect_approval_action "$cmd" || true)
    if [ -n "$approval_action" ]; then
        local project_id
        project_id=$(get_active_session_id)
        if ! approval_is_approved "$project_id" "$approval_action"; then
            log "阻止: 高风险动作未审批 action=$approval_action project=$project_id"
            echo -e "\033[31m[ECC] 阻止: 高风险动作未审批，不能执行。\033[0m" >&2
            echo -e "\033[33m[ECC] 动作类型: $approval_action\033[0m" >&2
            echo -e "\033[33m[ECC] 请先在 8899 红队项目中批准对应审批门禁；批准后会生成执行任务和审计记录。\033[0m" >&2
            return 1
        fi
        log "通过: 高风险动作已审批 action=$approval_action project=$project_id"
    fi

    # 如果是远程扫描工具，验证目标
    if is_remote_scan_tool "$cmd"; then
        # 检查是否使用了环境变量（推荐方式）
        if echo "$cmd" | grep -q '\$PENTEST_TARGET'; then
            log "通过: 命令使用 \$PENTEST_TARGET 变量"
            return 0
        fi

        # 提取命令中的目标
        local -a cmd_targets
        IFS=' ' read -r -a cmd_targets <<< "$(extract_targets_from_cmd "$cmd")"

        # 检查命令中是否包含目标
        if [ ${#cmd_targets[@]} -eq 0 ]; then
            # 从 stdin 或文件读取目标的情况，允许
            log "警告: 扫描命令未直接包含目标（可能从文件/管道读取）"
            return 0
        fi

        # 验证每个目标
        for cmd_target in "${cmd_targets[@]}"; do
            # 标准化：移除尾部 .
            cmd_target="${cmd_target%.}"
            active_target_clean="${active_target%.}"

            # 精确匹配
            if [ "$cmd_target" = "$active_target_clean" ]; then
                continue
            fi

            # 子域名匹配：cmd_target 是 active_target 的子域名
            if [[ "$cmd_target" == *".$active_target_clean" ]]; then
                continue
            fi

            # 反向匹配：active_target 是 cmd_target 的子域名
            if [[ "$active_target_clean" == *".$cmd_target" ]]; then
                continue
            fi

            # 如果是 IP，检查是否在 CIDR 范围内（简化版）
            if [[ "$cmd_target" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && \
               [[ "$active_target_clean" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$ ]]; then
                # 简单前缀匹配
                local cmd_prefix="${cmd_target%.*}"
                local active_prefix="${active_target_clean%.*}"
                if [ "$cmd_prefix" = "$active_prefix" ]; then
                    continue
                fi
            fi

            # 目标不匹配，阻止
            log "阻止: 目标不匹配! 命令目标='$cmd_target' 活跃目标='$active_target'"
            echo -e "\033[31m[ECC] 错误: 目标不匹配！操作已阻止，防止跑错目标\033[0m" >&2
            echo -e "\033[31m[ECC]   命令目标: $cmd_target\033[0m" >&2
            echo -e "\033[31m[ECC]   活跃目标: $active_target\033[0m" >&2
            echo -e "\033[33m[ECC] 提示: 使用 \$PENTEST_TARGET 变量代替硬编码目标\033[0m" >&2
            return 1
        done

        log "通过: 目标验证成功 (活跃=$active_target)"
    fi

    # 更新调用计数器
    local count=0
    [ -f "$CALL_COUNTER_FILE" ] && count=$(cat "$CALL_COUNTER_FILE")
    count=$((count + 1))
    echo "$count" > "$CALL_COUNTER_FILE"

    # 每 5 次调用强制验证
    if [ $((count % 5)) -eq 0 ]; then
        log "安全检查点: 已执行 $count 次工具调用，目标仍为 $active_target"
    fi

    return 0
}

# 主逻辑
main() {
    local cmd="$*"

    if [ -z "$cmd" ]; then
        return 0
    fi

    # Global Claude hooks should be nearly free during normal coding/chatting.
    # ECC enforcement is armed only after start_session/one-click sets a target.
    if [ -z "${PENTEST_TARGET:-}" ] && [ -z "${ECC_TERMINAL_ID:-}" ] && [ ! -f "$(get_my_target_file)" ]; then
        return 0
    fi

    validate_command_target "$cmd"
    return $?
}

# 如果直接执行（作为钩子）
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
