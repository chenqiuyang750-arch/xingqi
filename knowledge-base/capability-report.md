# 🔴 红队攻击能力清单
> 自动生成于 $(date '+%Y-%m-%d %H:%M')

## 已克隆知识源

| 1N3_Sn1per | 6.9M | 321 文件 |
| aquasecurity_kube-bench | 6.6M | 404 文件 |
| aquasecurity_kube-hunter | 1.9M | 169 文件 |
| aquasecurity_trivy | 157M | 3510 文件 |
| arainho_awesome-api-security | 296K | 31 文件 |
| bannedbook_fanqiang | 174M | 1903 文件 |
| BishopFox_sliver | 513M | 16203 文件 |
| BloodHoundAD_BloodHound | 242M | 673 文件 |
| byt3bl33d3r_CrackMapExec | 5.2M | 226 文件 |
| carlospolop_PEASS-ng | 55M | 1582 文件 |
| d3mondev_puredns | 2.0M | 160 文件 |
| daffainfo_AllAboutBugBounty | 556K | 81 文件 |
| dirkjanm_krbrelayx | 464K | 50 文件 |
| dolevf_graphql-cop | 524K | 55 文件 |
| ffuf_ffuf | 1.7M | 171 文件 |
| fortra_impacket | 12M | 392 文件 |
| frida_frida | 568K | 60 文件 |
| GentilKiwi_mimikatz | 18M | 392 文件 |
| GhostPack_Seatbelt | 1.9M | 201 文件 |
| GhostPack_SharpUp | 388K | 57 文件 |
| googleprojectzero_0days-in-the-wild | 39M | 127 文件 |
| HackTricks-wiki_hacktricks | 308M | 2027 文件 |
| hahwul_dalfox | 14M | 443 文件 |
| HavocFramework_Havoc | 17M | 743 文件 |
| kubernetes_kubernetes | 419M | 31323 文件 |
| lanmaster53_recon-ng | 672K | 75 文件 |
| laramies_theHarvester | 4.4M | 171 文件 |
| lc_gau | 384K | 54 文件 |
| ly4k_Certipy | 1.3M | 96 文件 |
| michenriksen_aquatone | 1.5M | 63 文件 |
| NationalSecurityAgency_ghidra | 452M | 20463 文件 |
| nccgroup_PMapper | 1.8M | 120 文件 |
| nccgroup_ScoutSuite | 14M | 1506 文件 |
| nicholasaleks_graphql-threat-matrix | 804K | 58 文件 |
| nomi-sec_PoC-in-GitHub | 62M | 9343 文件 |
| offensive-security_exploitdb | 196K | 30 文件 |
| OWASP_Amass | 2.6M | 254 文件 |
| Pennyw0rth_NetExec | 6.7M | 319 文件 |
| projectdiscovery_httpx | 4.7M | 160 文件 |
| projectdiscovery_katana | 2.6M | 217 文件 |
| projectdiscovery_naabu | 3.3M | 187 文件 |
| projectdiscovery_nuclei | 34M | 1302 文件 |
| projectdiscovery_nuclei-templates | 98M | 13919 文件 |
| projectdiscovery_subfinder | 3.3M | 145 文件 |
| prowler-cloud_prowler | 487M | 12199 文件 |
| radareorg_radare2 | 97M | 4957 文件 |
| RhinoSecurityLabs_pacu | 27M | 248 文件 |
| rizinorg_cutter | 12M | 896 文件 |
| s0md3v_Arjun | 748K | 58 文件 |
| s0md3v_XSStrike | 556K | 68 文件 |
| sherlock-project_sherlock | 2.6M | 84 文件 |
| sqlmapproject_sqlmap | 25M | 860 文件 |
| sullo_nikto | 3.0M | 109 文件 |
| swisskyrepo_InternalAllTheThings | 4.8M | 212 文件 |
| swisskyrepo_PayloadsAllTheThings | 22M | 480 文件 |
| the-tcpdump-group_tcpdump | 24M | 1969 文件 |
| tomnomnom_gf | 328K | 59 文件 |
| tomnomnom_waybackurls | 220K | 34 文件 |
| trickest_cve | 794M | 164999 文件 |
| wpscanteam_wpscan | 148M | 5345 文件 |

## 攻击能力覆盖

| 领域 | 状态 | 知识源 |
|------|------|--------|
| SQL 注入 | ✅ | PayloadsAllTheThings + sqlmap |
| XSS | ✅ | PayloadsAllTheThings + HackTricks |
| SSRF | ✅ | PayloadsAllTheThings + HackTricks |
| SSTI | ✅ | PayloadsAllTheThings |
| XXE | ✅ | PayloadsAllTheThings |
| 反序列化 | ✅ | PayloadsAllTheThings |
| JWT 攻击 | ✅ | PayloadsAllTheThings |
| 文件上传 | ✅ | PayloadsAllTheThings |
| 命令注入 | ✅ | PayloadsAllTheThings |
| LFI/RFI | ✅ | PayloadsAllTheThings |
| CORS/CSRF | ✅ | PayloadsAllTheThings |
| API 安全 | ✅ | HackTricks + PayloadsAllTheThings |
| GraphQL | ✅ | PayloadsAllTheThings |
| 目录遍历 | ✅ | PayloadsAllTheThings |
| Kerberos | ✅ | HackTricks + InternalAllTheThings |
| AD CS | ✅ | HackTricks + Certipy |
| 横向移动 | ✅ | InternalAllTheThings |
| 提权(Linux) | ✅ | PEASS-ng + HackTricks |
| 提权(Windows) | ✅ | PEASS-ng + HackTricks |
| Cloud(AWS) | ✅ | HackTricks + PayloadsAllTheThings |
| Cloud(GCP) | ✅ | HackTricks |
| Cloud(Azure) | ✅ | HackTricks |
| Docker/K8s | ✅ | HackTricks |
| CVE 扫描 | ✅ | Nuclei Templates (2025-2026) |
| 内网渗透 | ✅ | InternalAllTheThings |
| 免杀/OPSEC | ✅ | HackTricks |
| WAF 绕过 | ✅ | PayloadsAllTheThings |
| 认证绕过 | ✅ | PayloadsAllTheThings |
| OAuth/SAML | ✅ | PayloadsAllTheThings |
| WebSocket | ✅ | PayloadsAllTheThings |
