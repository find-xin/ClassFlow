# ClassFlow 小米手环 10 / AstroBox 快应用

基于 Xiaomi Vela OS 与 QuickApp（UX）架构的小米手环 10 腕上课程表，参考 AstroBox / 星盒课程表交互与 ClassFlow macOS 中性暗色信息层级。

## 功能

- **大字号极简界面**：212×520 固定画布适配药丸屏；顶栏显示当前教学周与时间；Hero 卡显示当前/下一项课程或日程（进行中剩余分钟、N 分钟后、明天/周X）；下方最多 2 条大号后续卡片（100px 高，20px 时间、18.5px 标题、12px 地点/节次）。
- **真实作息投影**：内嵌学期开始日期、节次时间、课程周次矩阵与重复日程规则；支持单次异常（`cancel` 停课/删除、`room_change` 换教室、`reschedule` 调课、`makeup` 补课），调课/补课按目标日期与节次投影并标记。
- **手机实时推送**：通过 `@system.interconnect` 握手接收 ClassFlow Android 端经小米 Wearable SDK 推送的完整课表（含异常），持久化到 `classflow_schedule_v1`，应答 `band_schedule_ack`；手机端修改课表后自动防抖推送。
- **震动与到点提醒**：应用运行期间每 30 秒检查今天课程/日程，开课前 10 分钟与开始时触发短震 3 次 + 横幅提示（`@system.vibrator` / `@system.prompt`）；仅前台打开快应用时有效，Vela 公开快应用 API 无后台常驻通知能力。
- **小部件/右滑卡片 `[BLOCKED]`**：`src/widgets/schedule/schedule.ux` 保留极简课表卡片源码与 manifest `router.widgets` 注册；在小米手环 10 上实测旧式 JS 卡片、带 `minCardPlatformVersion`/`sizes`/`deviceTypeList`/`targetManufacturers` 的 JS 卡片，以及 `type: "lite"` 轻卡（含完整 `schedule.js`/`.template.json`/`.css.json`）三种声明均不会出现在手环「小部件」列表，推断该入口不接受第三方侧载快应用卡片，需小米平台侧支持/白名单。
- **离线兜底**：`src/common/schedule-data.js` 由 `scripts/generate_band_schedule.py` 在构建时生成；不把个人课表提交到公开仓库。

## 目录结构

```text
apps/band-xiaomi/
├── package.json
├── README.md
└── src/
    ├── manifest.json              # Vela QuickApp 元数据（watch + widgets）
    ├── app.ux                     # 应用生命周期
    ├── common/{icon.png,schedule-data.js}
    ├── pages/index/index.ux       # 主界面 + interconnect + 震动提醒
    └── widgets/schedule/schedule.ux  # 右滑卡片/小部件课表视图（手环 10 入口 [BLOCKED]）
```

## 构建与安装

1. 安装依赖：`npm install --registry=https://registry.npmmirror.com`。
2. 生成课表快照（可选）：`python3 ../../scripts/generate_band_schedule.py --out src/common/schedule-data.js`。
3. **包名与签名必须和安卓 APK 一致**：正式为 `org.classflow`，隔离预览为 `org.classflow.preview`；把同一份 `sign/private.pem`、`sign/certificate.pem` 放入项目后执行 `npm run release`。
4. 在手机 AstroBox 连接手环，从「安装快应用」选择 `.rpk` 安装。
5. 退出 AstroBox 释放蓝牙，让小米运动健康保持手环连接；在 ClassFlow「偏好设置 → 通用 → 小米手环」可手动推送（课表变更后也会自动推送；首次需要授予蓝牙权限）。
