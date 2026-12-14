import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

/// Shared one-line widget header: week title + date/semester subtitle + right badge.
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

    implicitHeight: Math.round((compact ? 25 : 31) * scale)

    RowLayout {
        anchors.fill: parent
        spacing: Math.round(6 * root.scale)

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: root.title
                font.family: "Inter"
                font.pixelSize: Math.round((root.compact ? 12.5 : 14) * root.scale)
                font.weight: Font.Bold
                color: root.primaryColor
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            PlasmaComponents.Label {
                Layout.fillWidth: true
                visible: root.subtitle.length > 0
                text: root.subtitle
                font.family: "Inter"
                font.pixelSize: Math.round((root.compact ? 8.5 : 9.5) * root.scale)
                font.weight: Font.Medium
                color: Qt.rgba(root.secondaryColor.r, root.secondaryColor.g, root.secondaryColor.b, 0.85)
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        Rectangle {
            visible: root.badge.length > 0
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: badgeLabel.implicitWidth + Math.round(14 * root.scale)
            Layout.minimumWidth: badgeLabel.implicitWidth + Math.round(10 * root.scale)
            Layout.maximumWidth: badgeLabel.implicitWidth + Math.round(20 * root.scale)
            implicitWidth: badgeLabel.implicitWidth + Math.round(14 * root.scale)
            height: Math.round(18 * root.scale)
            radius: Math.round(10 * root.scale)
            color: root.darkTheme ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.05)

            PlasmaComponents.Label {
                id: badgeLabel
                anchors.centerIn: parent
                text: root.badge
                font.family: "Inter"
                font.pixelSize: Math.round((root.compact ? 8.5 : 9.5) * root.scale)
                font.weight: Font.DemiBold
                color: root.secondaryColor
            }
        }
    }
}
