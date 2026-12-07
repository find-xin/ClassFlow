# ClassFlow Plasma 6 小组件

CachyOS/KDE Plasma 没有 macOS WidgetKit，ClassFlow 用 **Plasma 6 Applet** 提供桌面/面板小组件。

## 安装

安装新的 ClassFlow 包后，小组件会随包安装到：

```
/usr/share/plasma/plasmoids/org.classflow.ClassFlow/
```

不需要单独下载。

## 添加到桌面（KDE 中叫「小部件」）

1. 右键桌面空白处。
2. 选择「添加小部件」（Enter Edit Mode / Add Widgets）。
3. 搜索 `ClassFlow`。
4. 将「ClassFlow 课表」拖到桌面。
5. 可拖动边缘调整大小，布局会自适应。

## 添加到面板

在「添加小部件」中把「ClassFlow 课表」拖到顶部或底部面板，会显示紧凑表示：App 图标 + 下一项/进行中的剩余分钟数。

## 数据来源

小部件每 15 秒执行一次，展开面板时也会立即刷新：

```
classflow --widget-data
```

输出包含当前周、日期、进行中课程、下一项、稍后/已结束事项和当天全天事项。它只读取本地数据库，不需要登录，也不会上传数据。

## 打开主程序

点击小组件卡片或底部「打开 ClassFlow」按钮会启动/打开 ClassFlow。

## 排查

```bash
# 检查包内小组件是否存在
ls /usr/share/plasma/plasmoids/org.classflow.ClassFlow

# 检查数据命令
classflow --widget-data

# 检查 KPackage 结构
kpackagetool6 -t Plasma/Applet -s org.classflow.ClassFlow
```

如果 `kpackagetool6 -s` 找不到，确认使用的是 Plasma 6，并重新安装 ClassFlow 包。
