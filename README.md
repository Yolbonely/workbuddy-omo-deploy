# WorkBuddy + opencode + OMO 部署包

在「**只有 WorkBuddy 桌面端、没有其它模型供应商**」的 Windows 机器上，通过
`workbuddy-to-dsh` 本地桥，让 opencode + OMO 直接消耗 WorkBuddy 的模型额度。

## 一、工作原理

```
opencode（含 OMO 插件）
   │  OpenAI 兼容协议 (127.0.0.1:8790/v1)
   ▼
workbuddy-to-dsh 桥（本地，用固定令牌鉴权）
   │  运行时从 WorkBuddy 桌面端现取登录凭据（AtRest 解密，不落盘密钥）
   ▼
copilot.tencent.com/v2/chat/completions（WorkBuddy 上游，本质是 OpenAI 接口）
```

- **桥只监听 `127.0.0.1`**，不对外暴露。
- **固定令牌**（`wkb-local-bridge-2026-v1`）让 opencode 配置可跨机器移植——它只是本地端口防误用令牌，不是上游凭据。

## 二、前置条件（缺一不可）

1. **WorkBuddy 桌面端已安装并已登录**（登录文件在 `%LOCALAPPDATA%\CodeBuddyExtension\Data\Public\auth\`）
   - 个人版、企业版账号均可（见下方「企业版支持」）

## 二点五、离线包内容（版本已锁定）

本包已内置以下离线安装物，目标机器**无需联网**即可部署（Node.js 缺失时会自动静默安装）：

| 目录/文件 | 内容 | 版本 | 大小 |
|---|---|---|---|
| `nodejs/node-v24.20.0-x64.msi` | Node.js 官方安装包 | 24.20.0 | 32 MB |
| `bin/opencode.exe` | opencode 自包含二进制 | 1.18.23 | 171 MB |
| `omo-cache/` | OMO 插件缓存（含平台二进制） | 5.1.51 | 240 MB |
| `workbuddy-to-dsh/` | 桥完整源码（零依赖） | 最新 | 15 MB |
| `setup.ps1` / `.env` / `start-bridge.cmd` | 部署脚本与配置 | — | — |

## 二点六、企业版 WorkBuddy 支持

桥（workbuddy-to-dsh）**支持企业版账号**，机制如下：

- 桥从登录 token 的 JWT 里读 `enterprise_id`，识别企业/组织账号；
- 上游请求自动带 `X-Enterprise-Id` 头；
- 企业账号走企业配额接口（`/v2/billing/meter/get-enterprise-user-usage`），额度显示为**无限**（`unlimited: true`），企业接口失败时回退个人套餐。

**前提**：企业账号需通过**标准 WorkBuddy 桌面端**登录（SSO/OneID 登录后，登录文件仍是 `workbuddy-desktop.info`，桥照常解密）。若企业版用的是**独立的专用客户端**（登录文件路径不同），需在桥 `.env` 里用 `WORKBUDDY_AUTH_FILE` / `WORKBUDDY_AUTH_DIR` 指向正确文件。

> 注意：桥对接的是**桌面端登录态**，不是 WorkBuddy Enterprise 的云 API（Managed Agents / `workbuddyenterprise.tencentcloudapi.com`）。如果你要的是通过企业 API Key（`pt_`/`ck_`）调用云上 Agent，那是另一套接口，与本桥无关。

## 二点五、已验证的版本组合（重要，勿随意升级）

以下版本组合在 **opencode 桌面 UI 版（Windows）+ CLI** 上均已实测通过。**升级前先备份**，因为 OMO 插件与 opencode 桌面版存在历史兼容性问题（桌面版 1.14.35 起曾因运行时从 Bun 换成 Node.js sidecar 导致 Bun 系插件加载失败）。

| 组件 | 已验证版本 |
|---|---|
| opencode | **1.18.23** |
| OMO（oh-my-opencode） | **5.1.51** |
| workbuddy-to-dsh | 最新（桥，对版本不敏感） |

> 桌面版会**自动更新**，升级后若 OMO 的 agent 列表消失，多半是 OMO 插件与新版桌面版不兼容，请回退 opencode 版本或改用 OMO 官方推荐的 OmO Native（独立 `omo` 命令）。

**桌面版验收清单**（装完必须逐项确认）：
1. 打开桌面版 OpenCode，进入目标目录
2. agent 列表能看到 OMO 的 `orchestrator` / `oracle` / `librarian` 等 agent
3. 模型选择器能选到 `workbuddy/glm-5.3` 等模型

## 三、一键部署（离线）

```powershell
cd C:\WorkSpace\workbuddy-omo-deploy
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

脚本会依次：检查前置（Node + WorkBuddy 登录）→ 安装 opencode（优先用随包 `bin/opencode.exe`）→ 部署 OMO 缓存 → 复制桥源码 → 写 `.env`（固定令牌）→ 合并 provider + 注册插件 → 启动桥 → 验证。

> 全程离线，不依赖 git clone / npm 下载。目标机器唯一需要联网的是：**首次 WorkBuddy 桌面端登录**（你自己操作）。

## 四、日常使用

**1. 启动桥**（opencode 调用前必须先启动，桥需常驻）：

```cmd
C:\WorkSpace\workbuddy-omo-deploy\start-bridge.cmd
```

**2. 用 opencode 调用 WorkBuddy 模型**：

```powershell
opencode run -m workbuddy/glm-5.3 "你好"
opencode run -m workbuddy/deepseek-v4.1-flash "写一个排序函数"
```

可用模型（WorkBuddy 账号实际可见模型可能更多，`/v1/models` 可查）：
- `workbuddy/deepseek-v4.1-flash`（最便宜，倍率 0.11）
- `workbuddy/deepseek-v4-pro`
- `workbuddy/glm-5.3`

## 五、开机自启（可选）

把 `start-bridge.cmd` 加入任务计划程序，登录时运行：

```powershell
schtasks /create /tn "WorkBuddyBridge" /tr "C:\WorkSpace\workbuddy-omo-deploy\start-bridge.cmd" /sc onlogon /rl limited
```

## 六、本包包含的文件

| 文件 | 作用 |
|---|---|
| `setup.ps1` | 一键部署脚本 |
| `.env` | 桥配置（固定令牌 + 全量模型目录） |
| `start-bridge.cmd` | 手动/自启启动桥 |
| `README.md` | 本说明 |

## 七、重要边界与风险

1. **非官方路径**：依赖 WorkBuddy 未公开的上游协议与登录格式，上游随时可能改协议/收紧风控（历史上已发生过 AtRest 加密）。把它当「可能需要更新的互操作实现」，不要当生产依赖。
2. **只驱动你自己的账号**：消耗的是本机已登录账号的额度。不要做多账号池化、代调用、转售——最易触发上游风控。
3. **桌面登录态复用只支持 Windows**。
4. 若桥失效，退回方案：直接用 WorkBuddy 官方客户端；或申请官方 API。

## 八、故障排查

| 现象 | 排查 |
|---|---|
| opencode 报 401 | 桥没启动，或令牌不匹配。运行 `start-bridge.cmd`，确认 `.env` 的 `WORKBUDDY_LOCAL_TOKEN` 与 opencode 配置里 `apiKey` 一致。 |
| 桥启动后 /v1/models 报错 | 运行 `node %USERPROFILE%\workbuddy-to-dsh\tools\doctor.mjs` 看自检，重点看「凭据解密」是否通过（WorkBuddy 是否已登录、是否退登）。 |
| 模型列表为空 | WorkBuddy 账号额度耗尽，或登录态失效。重新登录 WorkBuddy 桌面端。 |
