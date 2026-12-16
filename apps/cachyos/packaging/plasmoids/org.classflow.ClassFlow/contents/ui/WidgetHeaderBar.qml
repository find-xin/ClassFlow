import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

/// Shared one-line widget header, mirroring macOS Build 52
/// `WidgetWakeUpHeaderBar`: week/weekday title + inline date range/semester +
/// compact trailing status badge.
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string badge: ""
    property bool compact: false
    property real scale: 1.0
    property bool darkTheme: false
    property color primaryColor: Kirigami.Theme.textColor
    property color secondaryColor: Qt.rgba(primaryColor.r, primaryColor.g, primaryColor.b, 0.62)

    implicitHeight: Math.round((compact ? 19 : 22) * scale)

    RowLayout {
        anchors.fill: parent
        spacing: Math.round(5 * root.scale)

        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Math.round(5 * root.scale)

            PlasmaComponents.Label {
                Layout.fillWidth: subtitleLabel.visible ? false : true
                Layout.alignment: Qt.AlignVCenter
                text: root.title
                font.family: "Inter"
                font.pixelSize: Math.round((root.compact ? 11.5 : 12.5) * root.scale)
                font.weight: Font.Bold
                color: root.primaryColor
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            PlasmaComponents.Label {
                id: subtitleLabel
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                visible: root.subtitle.length > 0
                text: root.subtitle
                font.family: "Inter"
                font.pixelSize: Math.round((root.compact ? 7.5 : 8.5) * root.scale)
                font.weight: Font.Medium
                color: Qt.rgba(root.secondaryColor.r, root.secondaryColor.g, root.secondaryColor.b, 0.85)
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        Rectangle {
            visible: root.badge.length > 0
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: badgeLabel.implicitWidth + Math.round(11 * root.scale)
            Layout.maximumWidth: badgeLabel.implicitWidth + Math.round(18 * root.scale)
            implicitWidth: badgeLabel.implicitWidth + Math.round(11 * root.scale)
            height: Math.round((root.compact ? 14 : 15) * root.scale)
            radius: height / 2
            color: root.darkTheme ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.05)

            PlasmaComponents.Label {
                id: badgeLabel
                anchors.centerIn: parent
                text: root.badge
                font.family: "Inter"
                font.pixelSize: Math.round((root.compact ? 8 : 8.5) * root.scale)
                font.weight: Font.DemiBold
                color: root.secondaryColor
            }
        }
    }
}
