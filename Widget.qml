import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

BarWidget {
  id: root
  moduleName: "io.github.jfdnet.cn-indicator"

  // fcitx5-remote: 0 closed, 1 latin/inactive, 2 active (Chinese)
  property int imeState: 1

  // shibumi 等第三方栏在 bar.visualTokens 上发布样式令牌; 有则自绘 pill 原生融入,
  // 无则走官方 WidgetButton(默认样式随宿主)。两路径共用同一交互逻辑。
  readonly property var vt: (root.bar && root.bar.visualTokens) || null
  // 绑定统一读 tk: 宿主未发布令牌时(如官方栏、离线预览) vt 为 null, 绑定仍会求值,
  // 直接解引用 root.vt 会刷 TypeError。此时 pill/皮肤不可见, 令牌取无副作用的占位值。
  readonly property var tk: root.vt || ({
    pillPaddingX: 0, pillHeight: 0, pillRadius: 0,
    pill: "transparent", fillHover: "transparent", fillActive: "transparent",
    pillBorderWidth: 0, pillBorder: "transparent",
    panelRadius: 0, panelBackground: "transparent", panelBorderWidth: 0,
    panelBorder: "transparent", tileRadius: 0,
    ink: "transparent", sumiHi: "transparent",
    fontFamily: "", captionSize: 0, labelSize: 0
  })
  readonly property var buttonAnchor: root.vt ? shibumiPill : button

  readonly property string layoutLabel: {
    if (root.imeState === 2) return "中"
    if (root.imeState === 0) return "—"
    return "EN"
  }

  readonly property string tooltip: {
    if (root.imeState === 2) return "中文 · 点击切换 · 右键菜单"
    if (root.imeState === 0) return "输入法未运行 · 右键可重启"
    return "English · 点击切换 · 右键菜单"
  }

  implicitWidth: root.vt
    ? shibumiPill.implicitWidth
    : button.implicitWidth
  implicitHeight: root.vt
    ? shibumiPill.implicitHeight
    : button.implicitHeight

  function refresh() {
    if (!queryProc.running) queryProc.running = true
  }

  function toggle() {
    Quickshell.execDetached(["fcitx5-remote", "-t"])
    refreshSoon.restart()
  }

  function handlePress(buttonCode) {
    if (buttonCode === Qt.RightButton) {
      menuCard.open = !menuCard.open
    } else {
      root.toggle()
    }
  }

  function restartFcitx5() {
    menuCard.open = false
    // 官方姿势(见 omarchy-fcitx5.service 注释): 裸 fcitx5(dbus 激活)占着总线时,
    // 直接 restart 会触发 Restart=always 循环(omarchy#15739 的竞态)。必须先停官方
    // unit、清掉游离实例, 再干净启动 unit(带 --disable notificationitem 与会话 env)。
    Quickshell.execDetached(["bash", "-c",
      "systemctl --user stop omarchy-fcitx5.service; " +
      "pkill -x fcitx5 2>/dev/null; sleep 1; " +
      "systemctl --user start omarchy-fcitx5.service"])
    refreshSoon.restart()
  }

  Component.onCompleted: refresh()

  Process {
    id: queryProc
    command: ["fcitx5-remote"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var s = parseInt(String(text || "").trim(), 10)
        root.imeState = (s === 0 || s === 1 || s === 2) ? s : 0
      }
    }
  }

  Timer {
    interval: 700
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Timer {
    id: refreshSoon
    interval: 120
    onTriggered: root.refresh()
  }

  // ── 官方栏路径 ──
  WidgetButton {
    id: button
    visible: !root.vt
    anchors.centerIn: parent
    bar: root.bar
    text: root.layoutLabel
    tooltipText: root.tooltip
    useActiveColor: false
    onPressed: function(buttonCode) { root.handlePress(buttonCode) }
  }

  // ── shibumi 栏路径: 按令牌自绘 pill ──
  Rectangle {
    id: shibumiPill
    visible: !!root.vt
    anchors.centerIn: parent
    implicitWidth: label.implicitWidth + root.tk.pillPaddingX * 2
    implicitHeight: root.tk.pillHeight
    width: implicitWidth
    height: implicitHeight
    radius: root.tk.pillRadius
    color: pillMouse.containsMouse
      ? (root.imeState === 2 ? root.tk.fillActive : root.tk.fillHover)
      : root.tk.pill
    border.width: root.tk.pillBorderWidth
    border.color: root.tk.pillBorder

    // 与 Shibumi 自带标签同一种光学居中。普通 Text 按行框居中, 行框含字体的上下伸部
    // 且随字体变化, 字面会比旁边的图标高出约 1px。这里把参考字串
    // "0123456789HIMOS" 的墨迹中心对到 pill 的垂直中心, 基线与 Text 原点都按设备
    // 像素取整, 避免分数缩放(如 1.6)下原生渲染多出一行。
    Text {
      id: label
      readonly property real dpr: Screen.devicePixelRatio
      // pill 顶边在窗口中的位置: 取整要对到实际栅格, 而不是控件自己的坐标
      readonly property real pillTop: shibumiPill.mapToItem(null, 0, 0).y
      // 参考字串墨迹中心相对基线的偏移; 64 倍无提示度量保留小字号下的精度
      readonly property real inkCenter: {
        const r = reference.tightBoundingRect
        return (r.y + r.height / 2) / 64
      }
      readonly property real inkBaseline: {
        const top = Math.floor(pillTop * dpr + 1e-7)
        const end = Math.ceil((pillTop + parent.height) * dpr - 1e-7)
        const center = (top + end) / (2 * dpr)
        return Math.round((center - inkCenter) * dpr) / dpr - pillTop
      }
      anchors.horizontalCenter: parent.horizontalCenter
      y: inkBaseline - Math.round(baselineOffset * dpr) / dpr
      text: root.layoutLabel
      color: root.imeState === 2 ? root.tk.ink : root.tk.sumiHi
      font.family: root.tk.fontFamily
      font.pixelSize: root.tk.captionSize
      renderType: Text.NativeRendering

      TextMetrics {
        id: reference
        text: "0123456789HIMOS"
        font: Qt.font({ family: label.font.family, pixelSize: label.font.pixelSize * 64,
          weight: label.font.weight, italic: label.font.italic, hintingPreference: Font.PreferNoHinting })
      }
    }

    MouseArea {
      id: pillMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onPressed: function(mouse) { root.handlePress(mouse.button) }
    }
  }

  // ── 右键菜单(两路径共用) ──
  PopupCard {
    id: menuCard
    anchorItem: root.buttonAnchor
    bar: root.bar
    contentWidth: menuCard.fittedContentWidth(Style.space(220))
    contentHeight: menuCard.fittedContentHeight(menuColumn.implicitHeight)

    // shibumi 皮: 负外扩覆盖官方卡片的底色/圆角/边框(padding 环 + 边框环)
    Rectangle {
      visible: !!root.vt
      anchors.centerIn: parent
      width: parent.width + (menuCard.padding + 3) * 2
      height: parent.height + (menuCard.padding + 3) * 2
      radius: root.tk.panelRadius
      color: root.tk.panelBackground
      border.width: root.tk.panelBorderWidth
      border.color: root.tk.panelBorder
    }

    Column {
      id: menuColumn
      width: parent.width
      spacing: Style.space(4)

      Rectangle {
        id: restartRow
        width: parent.width
        height: Style.spacing.controlHeight
        radius: root.vt ? root.vt.tileRadius : Style.space(6)
        color: restartHover.hovered
          ? (root.vt ? root.vt.fillHover
             : Style.hoverFillFor(ShellColor.popups.text, ShellColor.popups.text))
          : "transparent"

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          text: "重启 Fcitx5"
          color: root.vt ? root.vt.ink : ShellColor.popups.text
          font.family: root.vt ? root.vt.fontFamily : Style.font.family
          font.pixelSize: root.vt ? root.vt.labelSize : Style.font.body
          renderType: Text.NativeRendering
        }

        HoverHandler { id: restartHover }
        TapHandler {
          onTapped: root.restartFcitx5()
        }
      }
    }
  }
}
