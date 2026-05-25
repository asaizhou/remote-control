# Remote Control

Flutter + Node.js 实现的远程桌面控制 MVP。画面通过 WebRTC MediaStream 传输，鼠标键盘控制通过 RTCDataChannel 传输，Node.js 服务端只负责 WebSocket 信令和房间管理。

这个版本优先保证“能跑、能演示、边界清楚”：同一个 Flutter macOS App 可以作为 Host 被控端，也可以作为 Controller 控制端。

## 预览

![Remote Control preview](docs/preview.png)

## 架构

```txt
Client A                         Server                         Client B
Flutter App                      Node.js                        Flutter App
Controller  ── WebSocket 信令 ──▶ /ws ◀── WebSocket 信令 ──  Host
     │                                                            │
     └──────────── WebRTC Video + RTCDataChannel ────────────────┘
                 画面走 MediaStream，控制走 DataChannel
```

演示路径：

1. 启动服务端。
2. 启动两个客户端实例。
3. B 点击“上线等待控制”，记下 6 位设备码。
4. A 输入 B 的设备码，点击“连接并控制”。
5. A 看到 B 的屏幕画面，并通过鼠标/键盘事件控制 B。

## 快速开始

前置环境：

- macOS
- Flutter 3.44+
- Node.js 24+
- pnpm 10+

```bash
pnpm install
pnpm dev:server
```

另开两个终端启动两个客户端：

```bash
cd apps/client
flutter run -d macos
```

macOS 首次运行需要授权：

- 屏幕录制：用于 Host 采集桌面画面
- 辅助功能：用于 Host 注入鼠标键盘事件

## 项目结构

```txt
remote-control/
├── apps/
│   ├── client/                 # Flutter 统一客户端，既能 Host 也能 Controller
│   │   ├── lib/
│   │   │   ├── app/            # App 入口、主题、全局壳
│   │   │   ├── core/           # 角色、阶段、设备码等通用模型
│   │   │   ├── features/
│   │   │   │   ├── pairing/    # 设备码、上线、连接远端
│   │   │   │   └── session/    # 会话页、远程画面、输入采集
│   │   │   └── services/
│   │   │       ├── capture/    # 屏幕采集抽象，当前用 flutter_webrtc
│   │   │       ├── input/      # 输入注入抽象，当前用 macOS CGEvent
│   │   │       ├── rtc/        # PeerConnection、MediaStream、DataChannel
│   │   │       └── signaling/  # WebSocket 信令客户端
│   │   └── macos/Runner/       # macOS 原生桥接
│   └── server/                 # Node.js TypeScript 服务端
│       ├── src/
│       │   ├── http.ts         # health check
│       │   ├── websocket.ts    # WebSocket 生命周期和信令路由
│       │   ├── protocol/       # zod 消息协议校验
│       │   ├── rooms/          # 房间、peer、断线清理
│       │   └── observability/  # logger，后续扩展 metrics/tracing
│       └── test/
└── docs/
    ├── TASK.md
    ├── PLAN.md
    └── 2026-05-25-remote-control-vibecoding-session.txt
```

## 核心设计

- **统一客户端**：控制端和受控端是同一个 App，用角色状态决定当前行为，避免两套客户端分叉。
- **服务端只做信令**：`apps/server` 不转发画面和控制数据，只做房间、SDP、ICE、心跳和离线通知。
- **媒体和控制分离**：屏幕画面走 WebRTC MediaStream；鼠标移动、点击、滚轮、键盘走 RTCDataChannel。
- **轻量抽象预留扩展**：`capture`、`input`、`rtc`、`signaling` 是独立服务层，UI 不直接碰平台 API。
- **失败可观察**：客户端展示 signaling/WebRTC 阶段，服务端有 health check 和结构化日志。

## 扩展思路

这不是一次性脚本，代码边界按后续演进留好了位置：

| 方向 | 当前实现 | 后续扩展位置 |
| --- | --- | --- |
| 跨平台输入 | macOS `CGEvent` | `apps/client/lib/services/input/` 增加 Windows `SendInput`、Linux `uinput/XTest` |
| 屏幕采集 | `flutter_webrtc` desktop capture | `apps/client/lib/services/capture/` 增加窗口选择、多屏选择、分辨率策略 |
| NAT 穿透 | Google public STUN | `apps/client/lib/services/rtc/` 支持 TURN credential 下发 |
| 会话安全 | 6 位临时房间码 | `apps/server/src/protocol/` 增加 PIN、token、授权确认 |
| 多人/审计 | 两端一房间 | `apps/server/src/rooms/` 扩展 observer、audit、session event |
| 可观测性 | pino 日志 + health check | `apps/server/src/observability/` 增加 metrics、tracing、连接阶段耗时 |

## 验证命令

```bash
pnpm --filter @remote-control/server lint
pnpm --filter @remote-control/server test
cd apps/client && flutter analyze
cd apps/client && flutter test
```

## 已知限制

- 当前优先支持 macOS。
- TURN 尚未内置，复杂 NAT 下需要补 coturn 或云 TURN。
- 角色切换采用断开后反向重建连接，MVP 更稳定；后续可升级为 perfect negotiation。
