# D10M 工具（iOS 未签名 IPA）

把安卓版 `D10MPro（单机版）V3.7-offline.2` 的蓝牙调试能力搬到 iPhone 上。
没有 Mac、iPhone 已能装未签名 IPA（TrollStore / 越狱）的情况，用 GitHub Actions 的 macOS 机器出包。

## 功能

- 扫描并连接设备（服务 `FFE0`，写入 `FFE1`，第二通道 `FFE2`，与安卓版一致）
- 自动握手：设备发 `C3` → 回 `C3`；发 `DE` → 回 `DE`；收到 `0x64` 电量帧 → 解析电量 + MAC，回 `DD010C`
- 常用指令一键发送（指令表由 APK 反编译得到）
- 任意十六进制自定义发送，按 MTU 自动分包（默认 20 字节一包，30ms 间隔）
- 收发日志逐条记录（TX/RX/系统），可一键复制导出

## 出 IPA

1. 建仓库（已完成）
2. 推上去自动触发 `build-ipa`
3. Actions → 最新运行 → Artifacts → 下载 `D10MTool-unsigned-ipa`，解压得到 `D10MTool.ipa`

产物是**未签名**的，`CODE_SIGNING_ALLOWED=NO`。

## 安装

- TrollStore 直接安装这个 ipa（由它自己签名）
- 需要 iOS 16.x 及以下，iOS 17/18 装不了
- 首次打开要授予蓝牙权限

## 已知限制

- 只做「连接 + 收发 + 日志」，还没复刻射频扫描、存码列表、OTA 升级页面
- 握手逻辑来自反编译，未上真机验证；若连上后没有回包，把 RX 原始帧发我
- 未设置 App 图标
