# PLAN

## 目标

实现一个可以演示的远程桌面控制系统：

- Flutter 统一客户端，控制端和受控端使用同一个 App。
- 画面通过 WebRTC 传输。
- 控制指令通过 RTCDataChannel 传输。
- Node.js 服务端只做 WebSocket 信令和房间管理。
- README 和代码结构能体现快速学习能力、架构设计能力、工程组织能力。

## MVP 范围

必须完成：

1. 客户端生成 6 位设备码。
2. Host 点击上线等待控制。
3. Controller 输入设备码加入房间。
4. Host 采集桌面并通过 WebRTC 推流。
5. Controller 渲染远程桌面。
6. Controller 采集鼠标、滚轮、键盘事件，通过 DataChannel 发给 Host。
7. Host 使用 macOS CGEvent 注入输入事件。
8. 信令服务支持 join、offer、answer、ice、heartbeat、peer-left、role-switch。
9. 目录和模块边界清楚，方便扩展。

暂不做：

1. 账号体系。
2. 文件传输。
3. 剪贴板同步。
4. 多人同时控制。
5. 内置 TURN。
6. 企业级安全审计。

## 架构

```txt
apps/client
  pairing feature 负责设备码和连接入口
  session feature 负责远程画面和输入采集
  signaling service 负责 WebSocket 协议
  rtc service 负责 PeerConnection/MediaStream/DataChannel
  capture service 负责屏幕采集
  input service 负责平台输入注入

apps/server
  http.ts 负责 health check
  websocket.ts 负责 WebSocket 生命周期和消息路由
  protocol/messages.ts 负责消息 schema 和类型
  rooms/room-registry.ts 负责房间状态
  observability/logger.ts 负责日志
```

## 协议

客户端到服务端：

```ts
join
offer
answer
ice-candidate
heartbeat
role-switch-request
role-switch-accepted
leave
```

服务端到客户端：

```ts
joined
peer-joined
peer-left
offer
answer
ice-candidate
heartbeat
role-switch-request
role-switch-accepted
error
```

房间规则：

- roomId 是 6 位码。
- 一个房间最多两个 peer。
- 同 peerId 重连时替换旧 socket。
- heartbeat 超时清理 peer 并通知对端。

## WebRTC 流程

Host：

1. 加入自己的 roomId。
2. 等待 Controller 加入。
3. 调用 screen capture 获取 MediaStream。
4. addTrack 到 PeerConnection。
5. 创建 `control-reliable` 和 `control-fast` 两条 DataChannel。
6. createOffer，通过信令发给 Controller。

Controller：

1. 输入 Host 的 roomId 加入房间。
2. 收到 offer 后创建 PeerConnection。
3. setRemoteDescription。
4. createAnswer，通过信令发回 Host。
5. 收到 remote track 后渲染 RTCVideoView。
6. 鼠标键盘事件通过 DataChannel 发给 Host。

## 控制协议

DataChannel 消息使用 JSON：

```json
{ "type": "mouseMove", "x": 0.5, "y": 0.5, "ts": 1780000000000 }
{ "type": "mouseDown", "x": 0.5, "y": 0.5, "button": "left" }
{ "type": "mouseUp", "x": 0.5, "y": 0.5, "button": "left" }
{ "type": "mouseScroll", "dx": 0, "dy": 3 }
{ "type": "keyDown", "keyCode": 0, "modifiers": ["command"] }
{ "type": "keyUp", "keyCode": 0, "modifiers": ["command"] }
```

坐标使用 0 到 1 的归一化值，Host 根据本机屏幕尺寸映射真实坐标。

## 工程组织策略

控制复杂度的原则：

1. UI 不直接依赖 WebSocket、PeerConnection、CGEvent。
2. 协议集中定义，避免字符串散落。
3. 服务端的房间状态和 WebSocket handler 分离。
4. 平台相关能力收在 `capture` 和 `input`。
5. 当前只抽象真实会变化的地方，不堆空目录。

## 扩展路线

第一阶段：当前 MVP。

- macOS 双实例演示。
- WebRTC 画面。
- DataChannel 控制。
- 文档完整。

第二阶段：稳定性。

- ICE 状态面板。
- 连接失败重试。
- TURN credential 下发。
- DataChannel RTT ping。
- SDP/ICE 集成测试。

第三阶段：跨平台。

- Windows input backend：SendInput。
- Linux input backend：XTest/uinput。
- 多屏和窗口选择。
- Controller 移动端适配。

第四阶段：产品化。

- 一次性 PIN 和授权确认。
- 会话录制或审计事件。
- 剪贴板同步。
- 文件传输。
- 被控端权限检查和引导。

## 风险与处理

| 风险 | 处理 |
| --- | --- |
| macOS 屏幕录制未授权 | README 明确说明，客户端状态提示 |
| 辅助功能未授权导致无法注入输入 | README 明确说明，输入层集中处理 |
| ICE 在 remote description 前到达 | RTC 层缓存 candidate |
| Flutter WebRTC 桌面 API 变化 | capture service 独立封装 |
| 角色切换复杂 | MVP 采用断开后反向重建 |

## 验收

1. `pnpm dev:server` 能启动服务端。
2. `GET /healthz` 返回 ok。
3. 两个 `flutter run -d macos` 客户端能分别显示设备码。
4. A 输入 B 的设备码后建立 WebRTC。
5. A 能看到 B 的屏幕。
6. A 能发送鼠标和键盘控制事件。
7. README 能在 1 分钟内讲清效果、架构、目录、扩展。
