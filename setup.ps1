# ============================================================================
#  setup.ps1 — WorkBuddy + opencode + OMO 离线一键部署脚本
# ============================================================================
#  用途：在「只有 WorkBuddy 桌面端、没有其它模型供应商」的 Windows 机器上，
#        从本打包目录离线安装 opencode + OMO 插件 + workbuddy-to-dsh 桥，
#        让 opencode/OMO 通过本地桥直接消耗 WorkBuddy 的模型额度。
#
#  前置条件：
#    1. WorkBuddy 桌面端已安装且已登录
#    2. Node.js >= 18（桥运行时需要；本脚本用 node 做 JSON 合并与桥启动）
#    —— opencode / OMO / 桥 均已随本包离线提供，无需联网、无需 npm 下载。
# ============================================================================

$ErrorActionPreference = "Continue"

# ── 参数 ──────────────────────────────────────────────────────────────────
$FixedToken = "wkb-local-bridge-2026-v1"     # 固定本地令牌（与 .env、opencode 配置一致）
$BridgePort = 8790
$ThisDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$BinDir     = Join-Path $ThisDir "bin"
$OmoCache   = Join-Path $ThisDir "omo-cache"
$BridgeSrc  = Join-Path $ThisDir "workbuddy-to-dsh"
$BridgeDst  = Join-Path $env:USERPROFILE "workbuddy-to-dsh"

# 已验证版本
$OC_TARGET = "1.18.23"
$OMO_TARGET = "5.1.51"

# ── 辅助函数 ──────────────────────────────────────────────────────────────
function Step($msg) { Write-Host "`n[==] $msg" -ForegroundColor Cyan }
function Ok($msg)   { Write-Host "  [OK] $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "  [!!] $msg" -ForegroundColor Yellow }
function Err($msg)  { Write-Host "  [XX] $msg" -ForegroundColor Red }
function Test-Command($name) { return [bool](Get-Command $name -ErrorAction SilentlyContinue) }

# ════════════════════════════════════════════════════════════════════════
# 1. 前置检查
# ════════════════════════════════════════════════════════════════════════
Step "1/7 前置检查"

if (-not (Test-Command "node")) {
    Warn "未找到 Node.js，尝试用随包 MSI 静默安装 ..."
    $msi = Get-ChildItem (Join-Path $ThisDir "nodejs") -Filter "*.msi" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($msi) {
        Start-Process msiexec -ArgumentList "/i `"$($msi.FullName)`" /qn" -Wait
        # 刷新当前会话 PATH
        $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
        if (Test-Command "node") {
            Ok "Node.js 已安装：$(node --version)"
        } else {
            Err "Node.js 安装后仍不可用，请重新开一个终端后重跑本脚本。"
            exit 1
        }
    } else {
        Err "随包无 Node.js MSI，请手动安装：https://nodejs.org/"
        exit 1
    }
} else {
    Ok "Node.js $(node --version)"
}

$authFile = Join-Path $env:LOCALAPPDATA "CodeBuddyExtension\Data\Public\auth\workbuddy-desktop.info"
if (-not (Test-Path $authFile)) {
    Err "未找到 WorkBuddy 登录文件：$authFile"
    Err "请先安装 WorkBuddy 桌面端并登录，再重跑本脚本。"
    exit 1
}
Ok "WorkBuddy 登录文件存在"

# ════════════════════════════════════════════════════════════════════════
# 2. 安装 opencode（优先用随包离线二进制）
# ════════════════════════════════════════════════════════════════════════
Step "2/7 安装 opencode"

if (Test-Command "opencode") {
    $cur = (opencode --version 2>&1)
    Ok "opencode 已可用：$cur"
    if ($cur -notmatch "^$OC_TARGET") {
        Warn "当前 opencode $cur，已验证版本是 $OC_TARGET，建议对齐（用随包 bin/opencode.exe 覆盖）。"
    }
} elseif (Test-Path (Join-Path $BinDir "opencode.exe")) {
    Warn "未找到 opencode 命令，使用随包离线二进制 bin/opencode.exe ..."
    $userBin = Join-Path $env:USERPROFILE "bin"
    New-Item -ItemType Directory -Path $userBin -Force | Out-Null
    Copy-Item (Join-Path $BinDir "opencode.exe") (Join-Path $userBin "opencode.exe") -Force
    # 加入用户 PATH
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($userPath -notmatch [regex]::Escape($userBin)) {
        [Environment]::SetEnvironmentVariable("Path", "$userPath;$userBin", "User")
        Ok "opencode.exe 已复制到 $userBin 并加入用户 PATH（需新开终端生效）"
    } else {
        Ok "opencode.exe 已复制到 $userBin（已在 PATH 中）"
    }
} else {
    Warn "随包无 bin/opencode.exe，尝试 npm 安装 ..."
    npm install -g opencode-ai@$OC_TARGET
}

# ════════════════════════════════════════════════════════════════════════
# 3. 部署 OMO 插件缓存（离线）
# ════════════════════════════════════════════════════════════════════════
Step "3/7 部署 OMO 插件缓存（离线）"

$dstCache = Join-Path $env:USERPROFILE ".cache\opencode\packages"
if (Test-Path $OmoCache) {
    New-Item -ItemType Directory -Path $dstCache -Force | Out-Null
    robocopy $OmoCache $dstCache /E /NFL /NDL /NJH /NJS /NP | Out-Null
    # 验证缓存里有目标版本
    $pkgJson = Join-Path $dstCache "oh-my-opencode@latest\node_modules\oh-my-opencode\package.json"
    if (Test-Path $pkgJson) {
        $v = (Get-Content $pkgJson -Raw | ConvertFrom-Json).version
        Ok "OMO 插件缓存已部署，版本 $v"
        if ($v -ne $OMO_TARGET) { Warn "缓存版本 $v 与已验证 $OMO_TARGET 不一致。" }
    } else {
        Ok "OMO 缓存已复制"
    }
} else {
    Warn "随包无 omo-cache 目录，OMO 插件将需联网从 npm 解析。"
}

# ════════════════════════════════════════════════════════════════════════
# 4. 部署 workbuddy-to-dsh 桥（离线）
# ════════════════════════════════════════════════════════════════════════
Step "4/7 部署 workbuddy-to-dsh 桥"

if (Test-Path $BridgeDst) {
    Ok "桥已存在：$BridgeDst"
} elseif (Test-Path $BridgeSrc) {
    robocopy $BridgeSrc $BridgeDst /E /NFL /NDL /NJH /NJS /NP | Out-Null
    Ok "桥已从随包复制到 $BridgeDst"
} else {
    Warn "随包无桥源码，尝试 git clone ..."
    git clone --depth 1 "https://github.com/Ianzhyh/workbuddy-to-dsh.git" $BridgeDst 2>&1 | Out-Null
    if (-not (Test-Path $BridgeDst)) { Err "克隆失败，请检查网络。"; exit 1 }
    Ok "桥已克隆"
}

# 写 .env（固定令牌）
$envSrc = Join-Path $ThisDir ".env"
if (Test-Path $envSrc) {
    Copy-Item $envSrc (Join-Path $BridgeDst ".env") -Force
} else {
    Set-Content -Path (Join-Path $BridgeDst ".env") -Value "WORKBUDDY_LOCAL_TOKEN=$FixedToken`nWORKBUDDY_MODELS_DEFAULT=all" -Encoding UTF8
}
Ok "桥 .env 已写入（固定令牌）"

# ════════════════════════════════════════════════════════════════════════
# 5. 合并 workbuddy provider + OMO 插件注册 到 opencode 全局配置
# ════════════════════════════════════════════════════════════════════════
Step "5/7 配置 opencode（provider + 插件注册）"

$opencodeCfg = Join-Path $env:USERPROFILE ".config\opencode\opencode.json"
New-Item -ItemType Directory -Path (Split-Path $opencodeCfg) -Force | Out-Null

$providerJson = @"
{
  "workbuddy": {
    "npm": "@ai-sdk/openai-compatible",
    "options": {
      "baseURL": "http://127.0.0.1:$BridgePort/v1",
      "apiKey": "$FixedToken"
    },
    "models": {
      "deepseek-v4.1-flash": { "name": "DeepSeek-V4.1-Flash" },
      "deepseek-v4-pro": { "name": "DeepSeek-V4-Pro" },
      "glm-5.3": { "name": "GLM-5.3" }
    }
  }
}
"@

$mergeScript = @"
const fs = require('fs');
const path = '$($opencodeCfg.Replace('\','\\'))';
const providerBlock = $providerJson;
const bak = path + '.bak-workbuddy';
let cfg = {};
if (fs.existsSync(path)) {
  fs.copyFileSync(path, bak);
  cfg = JSON.parse(fs.readFileSync(path, 'utf8'));
} else {
  cfg = {};
}
if (!cfg.provider) cfg.provider = {};
Object.assign(cfg.provider, providerBlock);
if (!cfg.plugin) cfg.plugin = [];
if (!cfg.plugin.includes('oh-my-opencode')) cfg.plugin.push('oh-my-opencode');
fs.writeFileSync(path, JSON.stringify(cfg, null, 2) + '\n', 'utf8');
console.log('merged into ' + path);
"@
$tmpJs = Join-Path $env:TEMP "merge-opencode-workbuddy.js"
Set-Content -Path $tmpJs -Value $mergeScript -Encoding UTF8
node $tmpJs
Remove-Item $tmpJs -Force
Ok "workbuddy provider + OMO 插件注册已合并（备份 .bak-workbuddy）"

# ════════════════════════════════════════════════════════════════════════
# 6. 启动桥
# ════════════════════════════════════════════════════════════════════════
Step "6/7 启动桥"

$bridgeOk = $false
try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$BridgePort/v1/models" -Headers @{ "Authorization" = "Bearer $FixedToken" } -UseBasicParsing -TimeoutSec 5
    if ($r.StatusCode -eq 200) { $bridgeOk = $true }
} catch {}
if ($bridgeOk) {
    Ok "桥已在运行且令牌匹配"
} else {
    Warn "重启桥..."
    Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match "bridge\\launch\.mjs|bridge/launch\.mjs" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 2
    Start-Process -FilePath "node" -ArgumentList "bridge\launch.mjs" -WorkingDirectory $BridgeDst -WindowStyle Hidden
    Start-Sleep -Seconds 8
    Ok "桥已重启"
}

# ════════════════════════════════════════════════════════════════════════
# 7. 验证
# ════════════════════════════════════════════════════════════════════════
Step "7/7 验证"

try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$BridgePort/v1/models" -Headers @{ "Authorization" = "Bearer $FixedToken" } -UseBasicParsing -TimeoutSec 15
    if ($r.StatusCode -eq 200) { Ok "桥 API 正常（models 返回 200）" }
} catch { Err "桥 API 调用失败：$($_.Exception.Message)" }

Write-Host ""
Write-Host "  部署完成。" -ForegroundColor Green
Write-Host "    1. 桥通过 start-bridge.cmd 启动（或开机自启）"
Write-Host "    2. opencode 里选模型：workbuddy/glm-5.3 等"
Write-Host "    3. 桌面版验收：agent 列表有 OMO 的 orchestrator/oracle/librarian；能选 workbuddy 模型"
Write-Host ""
Write-Host "  注意：桥必须保持运行，opencode 才能调用 WorkBuddy 模型。" -ForegroundColor Yellow
